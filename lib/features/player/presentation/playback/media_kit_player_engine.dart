import 'dart:async';
import 'dart:developer' as developer;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'package:iris/features/online_sources/domain/online_stream_choice.dart';
import 'package:iris/features/online_sources/domain/repositories/online_quality_preferences.dart';
import 'package:iris/features/player/presentation/playback/player_quality_choice.dart';
import 'package:iris/features/player/presentation/playback/player_stream_server_choice.dart';
import 'package:iris/entities/watch_progress/domain/watch_progress.dart';
import 'package:iris/features/player/domain/entities/player_decoding_preferences.dart';
import 'package:iris/features/player/domain/entities/player_playback_diagnostics.dart';
import 'package:iris/features/player/domain/entities/player_playback_stats.dart';
import 'package:iris/features/player/domain/entities/player_session.dart';
import 'package:iris/features/player/domain/entities/player_skip_segment.dart';
import 'package:iris/features/player/domain/entities/player_track_preferences.dart';
import 'package:iris/features/player/domain/player_media_controls.dart';
import 'package:iris/features/player/domain/entities/subtitle_preferences.dart';
import 'package:iris/features/player/domain/player_chapter_skip_segments.dart';
import 'package:iris/features/player/domain/player_timeline_parts.dart';
import 'package:iris/shared/utils/equality.dart';
import 'package:iris/features/player/domain/repositories/player_repository.dart';
import 'package:iris/features/player/presentation/cubit/player_decoding_preferences_cubit.dart';
import 'package:iris/features/player/presentation/cubit/player_subtitle_preferences_cubit.dart';
import 'package:iris/features/player/presentation/playback/player_engine.dart';
import 'package:iris/features/player/presentation/playback/player_audio_fallback_resolver.dart';
import 'package:iris/features/player/presentation/playback/player_buffer_margin.dart';
import 'package:iris/features/player/presentation/playback/player_mpv_error_classifier.dart';
import 'package:iris/features/player/presentation/playback/player_video_sized.dart';
import 'package:iris/features/player/presentation/playback/player_subtitle_preferences_mapper.dart';
import 'package:iris/features/player/presentation/playback/player_track_matcher.dart';
import 'package:iris/features/player/presentation/playback/player_track_availability.dart';
import 'package:iris/shared/logging/app_log.dart';
import 'package:iris/shared/utils/serial_queue.dart';

export 'package:iris/features/player/presentation/playback/player_mpv_error_classifier.dart'
    show PlayerEngineFailure;

part 'media_kit_audio_transport.dart';

typedef MediaKitPlayerBuilder =
    Player Function(PlayerConfiguration configuration);
typedef MediaKitVideoControllerBuilder =
    VideoController Function(
      Player player,
      VideoControllerConfiguration configuration,
    );
typedef MediaKitFirstFrameAwaiter =
    Future<void> Function(VideoController controller);

enum PlayerEnginePhase { openingSource, waitingForFirstFrame, ready, failed }

/// Startup progress of the currently opened file.
@immutable
class PlayerEngineStartupState {
  const PlayerEngineStartupState({
    required this.phase,
    required this.hasDuration,
    required this.hasVideoTrack,
    required this.firstFrameRendered,
    required this.failure,
    this.failingOver = false,
  });

  const PlayerEngineStartupState.openingSource({bool failingOver = false})
    : this(
        phase: PlayerEnginePhase.openingSource,
        hasDuration: false,
        hasVideoTrack: false,
        firstFrameRendered: false,
        failure: PlayerEngineFailure.generic,
        failingOver: failingOver,
      );

  final PlayerEnginePhase phase;
  final bool hasDuration;
  final bool hasVideoTrack;
  final bool firstFrameRendered;
  final PlayerEngineFailure failure;
  final bool failingOver;

  PlayerEngineStartupState copyWith({
    PlayerEnginePhase? phase,
    bool? hasDuration,
    bool? hasVideoTrack,
    bool? firstFrameRendered,
    PlayerEngineFailure? failure,
    bool? failingOver,
  }) {
    return PlayerEngineStartupState(
      phase: phase ?? this.phase,
      hasDuration: hasDuration ?? this.hasDuration,
      hasVideoTrack: hasVideoTrack ?? this.hasVideoTrack,
      firstFrameRendered: firstFrameRendered ?? this.firstFrameRendered,
      failure: failure ?? this.failure,
      failingOver: failingOver ?? this.failingOver,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is PlayerEngineStartupState &&
        other.phase == phase &&
        other.hasDuration == hasDuration &&
        other.hasVideoTrack == hasVideoTrack &&
        other.firstFrameRendered == firstFrameRendered &&
        other.failure == failure &&
        other.failingOver == failingOver;
  }

  @override
  int get hashCode => Object.hash(
    phase,
    hasDuration,
    hasVideoTrack,
    firstFrameRendered,
    failure,
    failingOver,
  );
}

/// [PlayerEngine] on media_kit (mpv). Owns the [Player] and its
/// [VideoController] for the whole player page; the viewport only renders
/// them. The player is recreated only when native rendering preferences
/// (libass, hardware decoding) change.
class MediaKitPlayerEngine extends ChangeNotifier implements PlayerEngine {
  MediaKitPlayerEngine({
    required PlayerRepository repository,
    required PlayerSubtitlePreferencesCubit subtitlePreferences,
    required PlayerDecodingPreferencesCubit decodingPreferences,
    OnlineQualityPreferences? onlineQuality,
    MediaKitPlayerBuilder? playerBuilder,
    MediaKitVideoControllerBuilder? videoControllerBuilder,
    MediaKitFirstFrameAwaiter? firstFrameAwaiter,
    bool Function()? allowsStartingMediaPlayback,
    this.startupTimeout = const Duration(seconds: 45),
    this.stopTimeout = const Duration(seconds: 3),
    this.errorGrace = const Duration(seconds: 2),
    this.audioFadeDuration = const Duration(milliseconds: 60),
  }) : _repository = repository,
       _onlineQuality = onlineQuality,
       _playerBuilder = playerBuilder ?? _defaultPlayerBuilder,
       _videoControllerBuilder =
           videoControllerBuilder ?? _defaultVideoControllerBuilder,
       _firstFrameAwaiter = firstFrameAwaiter ?? _defaultFirstFrameAwaiter,
       _allowsStartingMediaPlayback = allowsStartingMediaPlayback,
       _subtitlePreferences = subtitlePreferences.state,
       _decodingPreferences = decodingPreferences.state {
    _subtitlePreferencesSubscription = subtitlePreferences.stream.listen(
      (preferences) =>
          unawaited(_onRenderingPreferencesChanged(subtitles: preferences)),
    );
    _decodingPreferencesSubscription = decodingPreferences.stream.listen(
      (preferences) =>
          unawaited(_onRenderingPreferencesChanged(decoding: preferences)),
    );
  }

  final PlayerRepository _repository;

  /// Where the quality chosen for watching online is kept; null where
  /// there is no choice to offer.
  final OnlineQualityPreferences? _onlineQuality;
  final MediaKitPlayerBuilder _playerBuilder;
  final MediaKitVideoControllerBuilder _videoControllerBuilder;
  final MediaKitFirstFrameAwaiter _firstFrameAwaiter;
  final bool Function()? _allowsStartingMediaPlayback;

  /// How long the first frame may take before startup fails.
  final Duration startupTimeout;

  /// How long [stop] waits for mpv to close the stream before it disposes
  /// the player instead.
  final Duration stopTimeout;

  /// How long after an error mpv logs the file is checked: the file it
  /// ends goes within that, a hiccup it gets over stays.
  final Duration errorGrace;
  final Duration audioFadeDuration;

  final _events = StreamController<PlayerEngineEvent>.broadcast();

  SubtitlePreferences _subtitlePreferences;
  PlayerDecodingPreferences _decodingPreferences;
  Player? _player;
  _MediaKitAudioTransport? _audioTransport;
  final _userVolume = ValueNotifier<double>(100);
  VideoController? _videoController;
  bool _pictureInPictureSubtitles = false;

  PlayerSession? _session;
  Duration? _startPosition;
  PlayerTrackPreferences? _preferredTracks;
  bool _preferredTracksApplied = false;
  bool _externalSubtitleReady = false;
  int? _externalSubtitleGeneration;

  /// Last position seen after startup; reopening (decoder change) resumes
  /// from here.
  Duration? _lastKnownPosition;

  /// A seek asked for before the file could take one, done once it can.
  Duration? _pendingSeek;

  /// Where the file being opened should start; checked once it is ready.
  Duration? _openTarget;

  /// How far mpv may land from [_openTarget] before it is sent there.
  static const _openTolerance = Duration(seconds: 5);

  /// Whether [PlayerEnginePlaybackStarted] went out for the open file.
  bool _startAnnounced = false;

  /// The file has played since it was opened or its link was last renewed:
  /// a link that fails now may have expired, so it is renewed once before
  /// the failure shows.
  bool _renewsOnFailure = false;

  /// Renewals left for the opened file: a server whose every link plays a
  /// moment and dies is not asked for ever.
  int _renewalsLeft = _maxRenewals;
  static const _maxRenewals = 3;

  /// Stream URLs and server names that failed for the currently open file, so
  /// startup failover does not loop back to a broken mirror.
  final _failedUrls = <String>{};
  final _failedServers = <String>{};

  final List<StreamSubscription<Object?>> _playerSubscriptions = [];
  StreamSubscription<SubtitlePreferences>? _subtitlePreferencesSubscription;
  StreamSubscription<PlayerDecodingPreferences>?
  _decodingPreferencesSubscription;
  StreamSubscription<PlayerPlaybackStats>? _playbackStatsSubscription;
  String? _statsSessionId;

  /// Since the current file started opening, for the startup log.
  final _startupClock = Stopwatch();

  bool _recoveringAudioTrack = false;
  bool _demuxerLavfOptionsApplied = false;
  bool _hwdecTextureFallbackArmed = false;
  bool _hwdecTextureFallbackApplied = false;
  bool _hwdecOverridden = false;

  /// Hardware decoding surface init failed (for example, 10-bit 4:4:4
  /// VideoToolbox frames unsupported by iOS OpenGL ES): fall back to software
  /// decoding for this file so video does not stay blank while audio plays.
  static const _hwdecTextureInitFailedMarker =
      'Initializing texture for hardware decoding failed';

  /// Share of the video's height kept clear for on-screen controls.
  double _subtitleLift = 0;
  bool _reconfiguring = false;
  bool _recreateQueued = false;
  Completer<void>? _recreation;
  bool _closed = false;

  PlayerEngineStartupState _startupState =
      const PlayerEngineStartupState.openingSource();
  Timer? _startupTimeoutTimer;
  int _startupGeneration = 0;
  int _fileGeneration = 0;
  int _diagnosticsGeneration = 0;
  int _streamRequest = 0;
  int? _requestedQuality;
  String? _requestedServer;
  int? _pendingQualityRollback;
  bool _hasPendingQualityRollback = false;
  bool _ignoreEofTrackReset = false;
  bool _ignoreEofTracksReset = false;
  PlayerEngineFailure _lastMpvErrorFailure = PlayerEngineFailure.generic;
  Timer? _errorCheckTimer;

  /// Reads the decoder state while a file is open, whatever carries it:
  /// an online stream has no transport stats to piggyback on.
  Timer? _diagnosticsTimer;
  static const _diagnosticsInterval = Duration(seconds: 2);

  final playbackStats = ValueNotifier<PlayerPlaybackStats?>(null);
  final phase = ValueNotifier<PlayerEnginePhase>(
    PlayerEnginePhase.openingSource,
  );
  final selectedTrack = PlayerTrackNotifier<Track>(const Track());
  final availableTracks = PlayerTrackNotifier<Tracks>(const Tracks());
  final buffering = ValueNotifier<bool>(false);
  final bufferMargin = ValueNotifier<PlayerBufferMarginState>(
    PlayerBufferMarginState.insufficient,
  );
  final diagnostics = ValueNotifier<PlayerPlaybackDiagnostics?>(null);

  /// The opened file played to its end.
  final completed = ValueNotifier<bool>(false);

  /// The picture moves: the file has shown its first frame, plays and is
  /// not waiting for data. What is offered over the video counts its time
  /// only meanwhile, and is first offered once it has.
  final advancing = ValueNotifier<bool>(false);

  /// [advancing] has been true for the opened file.
  bool _hasAdvanced = false;

  /// The file has been opened before (Try Again, another quality, a fresh
  /// link, new decoding settings). The controller's first frame is then
  /// long reported, so only the position moving shows the picture does.
  bool _reopened = false;
  bool _opened = false;

  /// The position moved since the file became ready: the picture plays,
  /// whatever the first-frame report says.
  bool _movedSinceReady = false;
  Duration? _readyPosition;

  /// The qualities the playing file comes in and the chosen one; null when
  /// it has no choice (a torrent, a download).
  final quality = ValueNotifier<PlayerQualityChoice?>(null);

  /// The video servers/mirrors the playing file offers and the active one;
  /// null when there is at most one server.
  final streamServer = ValueNotifier<PlayerStreamServerChoice?>(null);

  /// Playback reached the ending, or, when its start is unknown, the point
  /// where the file counts as watched.
  final finishing = ValueNotifier<bool>(false);

  /// [PlayerEngineWatched] went out for the opened file.
  bool _watchedReported = false;

  /// The opening or recap playing now, when its end is known.
  final skipSegment = ValueNotifier<PlayerSkipSegment?>(null);

  /// The opened file cut into its chapters, or around its looked-up
  /// opening and ending; empty while neither is known.
  final timeline = ValueNotifier<List<PlayerTimelinePart>>(const []);

  /// The opening is unknown and the file has just started: a fixed jump of
  /// [skipForwardStep] is offered instead.
  final skipForwardOffered = ValueNotifier<bool>(false);

  /// A TV opening runs about 90 s; a little less never skips story.
  static const skipForwardStep = Duration(seconds: 85);

  /// Openings come within the first minutes, after a cold open at most.
  static const _skipForwardWindow = Duration(minutes: 5);

  final _playbackRate = ValueNotifier<double>(1);
  bool _fastForwardHeld = false;

  /// The fast-forward hold's speed, unless the chosen one is faster.
  static const fastForwardRate = 2.0;

  @override
  ValueListenable<double> get playbackRate => _playbackRate;

  double get _effectiveRate => _fastForwardHeld
      ? math.max(fastForwardRate, _playbackRate.value)
      : _playbackRate.value;

  List<PlayerChapter> _chapters = const [];
  List<PlayerSkipSegment> _chapterSegments = const [];
  List<PlayerSkipSegment> _lookedUpSegments = const [];
  bool _skipTimesPending = false;

  /// The file's own chapters for each kind they name, the looked-up times
  /// for the rest: chapters naming only the ending keep the opening found
  /// online.
  List<PlayerSkipSegment> get _skipSegments => [
    ..._chapterSegments,
    for (final segment in _lookedUpSegments)
      if (!_chapterSegments.any((chapter) => chapter.kind == segment.kind))
        segment,
  ];

  @override
  Stream<PlayerEngineEvent> get events => _events.stream;

  @override
  PlayerMediaPlayback? get mediaPlayback {
    final state = _player?.state;
    if (_closed || _session == null || !_isReady || state == null) return null;
    return (
      duration: state.duration,
      position: state.completed ? state.duration : position,
      playing: state.playing && !state.completed,
      buffering: state.buffering,
      rate: state.rate,
    );
  }

  @override
  bool get allowsStartingMediaPlayback =>
      _allowsStartingMediaPlayback?.call() ?? true;

  @override
  bool get wantsToPlay => _audioTransport?.wantsToPlay ?? false;

  @override
  Future<void> setPlaying(bool playing, {bool fade = true}) async {
    if (_closed || (playing && _session == null)) return;
    await _audioTransport?.setPlaying(playing, fade: fade);
  }

  Future<void> togglePlayPause() => setPlaying(!wantsToPlay);

  ValueListenable<double> get userVolume => _userVolume;

  Future<void> setUserVolume(double volume) async {
    if (_closed) return;
    _userVolume.value = volume.clamp(0.0, 100.0);
    await _audioTransport?.applyUserVolume();
  }

  /// Created by the first [open]; replaced only when rendering preferences
  /// require a new native player.
  Player get player => _player!;
  VideoController get videoController => _videoController!;
  bool get hasPlayer => _player != null;

  PlayerEngineStartupState get startupState => _startupState;

  /// Active video server/mirror for the playing online episode, if named.
  String? get activeServer => _session?.server;

  /// Whether the opened session plays from an online video server.
  bool get isOnlineSession {
    final session = _session;
    return session != null &&
        (session.server != null || session.qualities.isNotEmpty);
  }

  /// A new native player is being created for changed preferences.
  bool get reconfiguring => _reconfiguring;

  SubtitleViewConfiguration get subtitleViewConfiguration =>
      buildPlayerRenderingConfiguration(
        _subtitlePreferences,
        _decodingPreferences,
      ).subtitleViewConfiguration;

  /// Where to open the file: the current position after a player rebuild,
  /// otherwise the resume position.
  Duration? get _openPosition {
    final position = _lastKnownPosition ?? _startPosition;
    if (position == null || position <= Duration.zero) return null;
    return position;
  }

  @override
  Future<void> open(
    PlayerSession session, {
    Duration? startPosition,
    PlayerTrackPreferences? preferredTracks,
  }) {
    if (_closed) return Future<void>.value();
    final fileGeneration = ++_fileGeneration;
    _startupGeneration++;
    _session = session;
    _ignoreEofTrackReset = false;
    _ignoreEofTracksReset = false;
    selectedTrack.value = const Track();
    availableTracks.value = const Tracks();
    _failedUrls.clear();
    _failedServers.clear();
    _lastMpvErrorFailure = PlayerEngineFailure.generic;
    _requestedServer = null;
    _hasPendingQualityRollback = false;
    _pendingQualityRollback = null;
    _refreshQualityChoice();
    _refreshStreamServerChoice();
    _startPosition = startPosition;
    _preferredTracks = preferredTracks;
    _preferredTracksApplied = false;
    _lastKnownPosition = null;
    _pendingSeek = null;
    _startAnnounced = false;
    _hasAdvanced = false;
    _opened = false;
    advancing.value = false;
    _renewsOnFailure = false;
    _renewalsLeft = _maxRenewals;
    completed.value = false;
    _resetPositionOffers();
    _watchPlaybackStats(session.sessionId);
    _watchDiagnostics();
    if (_reconfiguring) return _openAfterRecreation(fileGeneration);
    // Synchronous on purpose: the viewport can render the controller as soon
    // as this returns.
    if (_player == null) _createPlayer();
    return _openPlayback();
  }

  Future<void> _openAfterRecreation(int fileGeneration) async {
    if (_closed || fileGeneration != _fileGeneration) return;
    final recreation = _recreation;
    if (recreation != null) {
      await recreation.future;
      return _openAfterRecreation(fileGeneration);
    }
    await _openPlayback();
  }

  /// Opens the current file again after a failure, on a fresh link when
  /// its backend issues links that expire.
  Future<void> retry() async {
    final session = _session;
    if (_closed || session == null) return;
    final fileGeneration = _fileGeneration;
    final streamRequest = _streamRequest;
    _failedUrls.clear();
    _failedServers.clear();
    _renewalsLeft = _maxRenewals;
    _updateStartupState(const PlayerEngineStartupState.openingSource());
    final renewed = await _renewSession(
      session,
      reason: PlayerSessionRenewalReason.refreshLink,
    );
    await _reopenAfterRenewal(session, renewed, fileGeneration, streamRequest);
  }

  Future<void> _reopenAfterRenewal(
    PlayerSession session,
    PlayerSession? renewed,
    int fileGeneration,
    int streamRequest, {
    bool failIfMissing = false,
    bool requireDifferentStream = false,
    bool failingOver = false,
    PlayerEngineFailure failureOnGiveUp = PlayerEngineFailure.generic,
  }) async {
    if (_closed ||
        fileGeneration != _fileGeneration ||
        !identical(_session, session)) {
      return;
    }
    if (streamRequest != _streamRequest) {
      final qualityMatches =
          closestQuality(session.qualities, _requestedQuality) ==
          (renewed?.quality ?? session.quality);
      final serverMatches =
          _requestedServer == null ||
          _requestedServer == (renewed?.server ?? session.server);
      if (!qualityMatches || !serverMatches) {
        return;
      }
    }
    final recreation = _recreation;
    if (recreation != null) {
      await recreation.future;
      return _reopenAfterRenewal(
        session,
        renewed,
        fileGeneration,
        streamRequest,
        failIfMissing: failIfMissing,
        requireDifferentStream: requireDifferentStream,
        failingOver: failingOver,
        failureOnGiveUp: failureOnGiveUp,
      );
    }
    final repeatedFailure =
        requireDifferentStream &&
        renewed != null &&
        (_failedUrls.contains(renewed.streamUrl) ||
            (renewed.server != null &&
                _failedServers.contains(renewed.server)));
    if ((renewed == null || repeatedFailure) && failIfMissing) {
      _fail(failureOnGiveUp);
      return;
    }
    if (renewed != null && !repeatedFailure) {
      _session = renewed;
      _refreshQualityChoice();
      _refreshStreamServerChoice();
    }
    if (failIfMissing) {
      appLog.log(
        'Reopening the file on a renewed link at $_openPosition.',
        name: 'iris.player.media',
      );
    }
    await _openPlayback(failingOver: failingOver);
  }

  /// Asks for another or fresh link; the caller decides whether it is still
  /// current.
  Future<PlayerSession?> _renewSession(
    PlayerSession session, {
    PlayerSessionRenewalReason reason = PlayerSessionRenewalReason.refreshLink,
    String? server,
  }) async {
    try {
      return await _repository.renewSession(
        session,
        reason: reason,
        server: server,
      );
    } catch (error) {
      appLog.log(
        'The stream link could not be renewed.',
        name: 'iris.player.media',
        error: error,
        level: 'WARN',
      );
      return null;
    }
  }

  /// Watches online episodes in [height] (null: the best) from now on, and
  /// reopens the playing one in it where it is. While the new link is asked
  /// for, the old one plays on; if none comes, the previous choice is restored
  /// and false is returned.
  Future<bool> chooseQuality(int? height) async {
    final preferences = _onlineQuality;
    final session = _session;
    if (_closed ||
        preferences == null ||
        session == null ||
        session.qualities.isEmpty) {
      return true;
    }
    if (!_hasPendingQualityRollback) {
      _pendingQualityRollback = preferences.watching;
      _hasPendingQualityRollback = true;
    }
    final request = ++_streamRequest;
    _requestedQuality = height;
    _requestedServer = session.server;
    final fileGeneration = _fileGeneration;
    await preferences.setWatching(height);
    if (_closed ||
        request != _streamRequest ||
        fileGeneration != _fileGeneration) {
      return true;
    }
    final currentSession = _session;
    if (currentSession == null) return true;
    _refreshQualityChoice();
    if (closestQuality(currentSession.qualities, height) ==
        currentSession.quality) {
      _hasPendingQualityRollback = false;
      _pendingQualityRollback = null;
      return true;
    }
    final renewed = await _renewSession(
      currentSession,
      reason: PlayerSessionRenewalReason.switchStream,
    );
    if (_closed ||
        request != _streamRequest ||
        fileGeneration != _fileGeneration) {
      return true;
    }
    if (renewed == null) {
      final rollback = _pendingQualityRollback;
      _hasPendingQualityRollback = false;
      _pendingQualityRollback = null;
      await preferences.setWatching(rollback);
      if (_closed ||
          request != _streamRequest ||
          fileGeneration != _fileGeneration) {
        return true;
      }
      _requestedQuality = rollback;
      _refreshQualityChoice();
      return false;
    }
    _hasPendingQualityRollback = false;
    _pendingQualityRollback = null;
    await _applyRenewedStream(renewed, fileGeneration, request);
    return true;
  }

  /// Switches the playing episode to [server] at the current position. While
  /// the switch is prepared, the current stream plays on; if it fails,
  /// playback stays on the current server and false is returned.
  Future<bool> chooseServer(String server) async {
    final session = _session;
    if (_closed ||
        session == null ||
        session.servers.length <= 1 ||
        !session.servers.contains(server)) {
      return true;
    }
    _hasPendingQualityRollback = false;
    _pendingQualityRollback = null;
    final request = ++_streamRequest;
    _requestedServer = server;
    _requestedQuality = _onlineQuality?.watching;
    final fileGeneration = _fileGeneration;
    if (session.server == server) {
      _refreshStreamServerChoice();
      return true;
    }
    streamServer.value = PlayerStreamServerChoice(
      offered: session.servers,
      selected: server,
    );
    final renewed = await _renewSession(
      session,
      reason: PlayerSessionRenewalReason.switchStream,
      server: server,
    );
    if (_closed ||
        request != _streamRequest ||
        fileGeneration != _fileGeneration) {
      return true;
    }
    if (renewed == null) {
      _requestedServer = _session?.server;
      _refreshStreamServerChoice();
      return false;
    }
    _failedServers.remove(server);
    _failedUrls.remove(renewed.streamUrl);
    _renewalsLeft = _maxRenewals;
    await _applyRenewedStream(renewed, fileGeneration, request);
    return true;
  }

  Future<void> _applyRenewedStream(
    PlayerSession renewed,
    int fileGeneration,
    int request,
  ) async {
    if (_closed ||
        request != _streamRequest ||
        fileGeneration != _fileGeneration) {
      return;
    }
    final recreation = _recreation;
    if (recreation != null) {
      await recreation.future;
      return _applyRenewedStream(renewed, fileGeneration, request);
    }
    _session = renewed;
    _refreshQualityChoice();
    _refreshStreamServerChoice();
    appLog.log(
      'Reopening the file (server=${_session?.server ?? 'default'}, '
      'quality=${_session?.quality}p) at $_openPosition.',
      name: 'iris.player.media',
    );
    await _openPlayback();
  }

  void _refreshQualityChoice() {
    if (_closed) return;
    final session = _session;
    final offered = session?.qualities ?? const <int>[];
    if (session == null || offered.isEmpty || _onlineQuality == null) {
      quality.value = null;
      return;
    }
    final wanted = _onlineQuality.watching;
    quality.value = PlayerQualityChoice(
      offered: offered,
      // A height this file lacks shows as the one it plays in.
      selected: wanted == null || offered.contains(wanted)
          ? wanted
          : session.quality,
    );
  }

  void _refreshStreamServerChoice() {
    if (_closed) return;
    final session = _session;
    final offered = session?.servers ?? const <String>[];
    final selected = session?.server;
    if (session == null ||
        offered.length <= 1 ||
        selected == null ||
        !offered.contains(selected)) {
      streamServer.value = null;
      return;
    }
    streamServer.value = PlayerStreamServerChoice(
      offered: offered,
      selected: selected,
    );
  }

  /// A stream failed or timed out: reopens it on an untried mirror or a fresh
  /// link at the current position, or shows the failure when there is none.
  Future<void> _reopenOnFreshLink({
    PlayerSessionRenewalReason reason = PlayerSessionRenewalReason.streamFailed,
    bool requireDifferentStream = false,
    bool failingOver = false,
    PlayerEngineFailure failureOnGiveUp = PlayerEngineFailure.generic,
  }) async {
    final session = _session;
    if (session == null) return;
    final fileGeneration = _fileGeneration;
    final streamRequest = _streamRequest;
    _renewsOnFailure = false;
    _cancelStartupTimeout();
    _cancelErrorCheck();
    _updateStartupState(
      PlayerEngineStartupState.openingSource(failingOver: failingOver),
    );
    final renewed = await _renewSession(session, reason: reason);
    await _reopenAfterRenewal(
      session,
      renewed,
      fileGeneration,
      streamRequest,
      failIfMissing: true,
      requireDifferentStream: requireDifferentStream,
      failingOver: failingOver,
      failureOnGiveUp: failureOnGiveUp,
    );
  }

  Future<void> _tryFailoverOrFail(PlayerEngineFailure failure) async {
    final session = _session;
    if (session == null) {
      _fail(failure);
      return;
    }
    _failedUrls.add(session.streamUrl);
    final server = session.server;
    if (server != null && server.isNotEmpty) _failedServers.add(server);
    final hasUntriedServer =
        session.servers.length > 1 &&
        session.servers.any((candidate) => !_failedServers.contains(candidate));
    if ((_renewsOnFailure || hasUntriedServer) && _renewalsLeft > 0) {
      _renewalsLeft--;
      await _reopenOnFreshLink(
        reason: PlayerSessionRenewalReason.streamFailed,
        requireDifferentStream: !_renewsOnFailure,
        failingOver: hasUntriedServer,
        failureOnGiveUp: failure,
      );
      return;
    }
    _fail(failure);
  }

  @override
  Future<void> seek(Duration position) async {
    _lastKnownPosition = position;
    final player = _player;
    if (player == null || _closed) return;
    // Until the file is loaded mpv drops seeks and then goes to the
    // position the file was opened at; keep this one until it can be done.
    if (!_canSeek) {
      _pendingSeek = position;
      return;
    }
    await _seekPlayer(player, position);
  }

  Future<void> _seekPlayer(Player player, Duration position) async {
    final generation = _startupGeneration;
    await player.seek(position);
    if (!_closed && generation == _startupGeneration) {
      _emit(PlayerEngineMediaChanged(seekPosition: position));
    }
  }

  bool get _canSeek => _startupState.hasDuration || _isReady;

  /// Where playback is, or where it will be once the file has started:
  /// until then mpv reports 0 while the file opens at the resume position,
  /// and a step from there would lose it.
  Duration get position {
    final player = _player;
    if (player == null || _closed) return Duration.zero;
    final reported = player.state.position;
    // mpv may report zero before the resume seek lands (see _onPosition).
    if (_isReady && (reported > Duration.zero || _openPosition == null)) {
      return reported;
    }
    return _pendingSeek ?? _openPosition ?? reported;
  }

  void _applyPendingSeek() {
    final position = _pendingSeek;
    final player = _player;
    if (position == null || player == null || _closed || !_canSeek) return;
    _pendingSeek = null;
    developer.log(
      'Applying a seek asked for during startup. position=$position',
      name: 'iris.player.media',
    );
    unawaited(_seekPlayer(player, position));
  }

  @override
  void expectSkipTimes() {
    if (_closed) return;
    _skipTimesPending = true;
    _refreshPositionOffers();
  }

  @override
  void useSkipTimes(List<PlayerSkipSegment> segments) {
    if (_closed) return;
    _skipTimesPending = false;
    _lookedUpSegments = List.unmodifiable(segments);
    _refreshTimeline();
    _refreshPositionOffers();
  }

  @override
  void setPlaybackRate(double rate) {
    if (_closed || rate <= 0 || rate == _playbackRate.value) return;
    _playbackRate.value = rate;
    unawaited(_applyPlaybackRate());
  }

  @override
  void holdFastForward(bool held) {
    if (_closed || held == _fastForwardHeld) return;
    _fastForwardHeld = held;
    unawaited(_applyPlaybackRate());
  }

  /// Sends the speed to mpv, which keeps it from file to file; a new native
  /// player starts at 1 and gets it again when it opens the file.
  Future<void> _applyPlaybackRate() async {
    final player = _player;
    final rate = _effectiveRate;
    if (_closed || player == null || player.state.rate == rate) return;
    try {
      await player.setRate(rate);
    } catch (error) {
      developer.log(
        'Failed to change the playback speed.',
        name: 'iris.player.media',
        error: error,
      );
    }
  }

  /// Jumps to the end of the opening or recap playing now.
  Future<void> skipCurrentSegment() async {
    final segment = skipSegment.value;
    if (segment != null) await seek(segment.end);
  }

  /// Jumps [skipForwardStep] ahead, for files whose opening is unknown.
  Future<void> skipForward() async {
    if (_player == null || _closed) return;
    final duration = player.state.duration;
    final target = position + skipForwardStep;
    await seek(
      duration > Duration.zero && target > duration ? duration : target,
    );
  }

  @override
  Future<void> stop() async {
    if (_closed) return;
    final fileGeneration = ++_fileGeneration;
    _audioTransport?.cancel();
    _startupGeneration++;
    _session = null;
    _ignoreEofTrackReset = false;
    _ignoreEofTracksReset = false;
    selectedTrack.value = const Track();
    availableTracks.value = const Tracks();
    _failedUrls.clear();
    _failedServers.clear();
    _lastMpvErrorFailure = PlayerEngineFailure.generic;
    _requestedServer = null;
    _hasPendingQualityRollback = false;
    _pendingQualityRollback = null;
    _refreshQualityChoice();
    _refreshStreamServerChoice();
    _renewsOnFailure = false;
    completed.value = false;
    _resetPositionOffers();
    _stopWatchingPlaybackStats();
    _stopWatchingDiagnostics();
    _cancelStartupTimeout();
    _cancelErrorCheck();
    _updateStartupState(const PlayerEngineStartupState.openingSource());
    final recreation = _recreation;
    if (recreation != null) {
      await recreation.future;
      if (_closed || fileGeneration != _fileGeneration) return;
    }
    final player = _player;
    if (player == null) return;

    developer.log('Stopping media_kit playback.', name: 'iris.player.media');
    final transport = _audioTransport;
    await transport?.pending;
    if (_closed || fileGeneration != _fileGeneration) return;
    final stopped = await _stopAndWaitForIdle(player);
    if (_closed || fileGeneration != _fileGeneration) return;
    if (stopped) {
      await transport?.restore();
      return;
    }

    // mpv may still hold the local stream connection; tearing that stream
    // down now could block in a native send(). Disposing the player is
    // guaranteed to close it, at the cost of a new native player.
    appLog.log(
      'mpv did not release the stream in time; recreating the player.',
      name: 'iris.player.media',
      level: 'WARN',
    );
    await _disposePlayer();
    if (_closed || fileGeneration != _fileGeneration) return;
    _createPlayer();
    await _audioTransport?.restore();
    notifyListeners();
  }

  Future<bool> _stopAndWaitForIdle(Player player) async {
    try {
      await player.stop();
    } catch (error, stackTrace) {
      appLog.log(
        'media_kit failed to stop playback.',
        name: 'iris.player.media',
        error: error,
        stackTrace: stackTrace,
        level: 'WARN',
      );
      return false;
    }
    final platform = player.platform;
    if (platform == null) return true;

    final stopwatch = Stopwatch()..start();
    while (stopwatch.elapsed < stopTimeout) {
      try {
        final idle = await _getMpvProperty(platform, 'idle-active');
        if (idle == 'yes') return true;
      } catch (_) {
        return false;
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    return false;
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    developer.log('Closing media_kit engine.', name: 'iris.player.media');
    _closed = true;
    _startupGeneration++;
    _cancelStartupTimeout();
    _cancelErrorCheck();
    _stopWatchingDiagnostics();
    final disposingPlayer = _disposePlayer();
    await _subtitlePreferencesSubscription?.cancel();
    await _decodingPreferencesSubscription?.cancel();
    // Not awaited: a stats poll may end only at its next tick, and the
    // listener already ignores what comes after close.
    unawaited(_playbackStatsSubscription?.cancel());
    _subtitlePreferencesSubscription = null;
    _decodingPreferencesSubscription = null;
    _playbackStatsSubscription = null;
    await disposingPlayer;
    await _events.close();
    playbackStats.dispose();
    phase.dispose();
    selectedTrack.dispose();
    availableTracks.dispose();
    buffering.dispose();
    bufferMargin.dispose();
    diagnostics.dispose();
    completed.dispose();
    advancing.dispose();
    quality.dispose();
    streamServer.dispose();
    finishing.dispose();
    skipSegment.dispose();
    timeline.dispose();
    skipForwardOffered.dispose();
    _playbackRate.dispose();
    _userVolume.dispose();
    super.dispose();
  }

  /// Plays [track] and remembers it for the release.
  Future<void> selectAudioTrack(AudioTrack track) async {
    await player.setAudioTrack(track);
    final preferred = preferredAudioTrackFrom(track);
    if (preferred != null) {
      _emit(PlayerEngineTracksChosen(PlayerTrackPreferences(audio: preferred)));
    }
  }

  /// Shows [track] and remembers it for the release.
  Future<void> selectSubtitleTrack(SubtitleTrack track) async {
    await player.setSubtitleTrack(track);
    final preferred = preferredSubtitleTrackFrom(track);
    if (preferred != null) {
      _emit(
        PlayerEngineTracksChosen(PlayerTrackPreferences(subtitle: preferred)),
      );
    }
  }

  void _emit(PlayerEngineEvent event) {
    if (!_events.isClosed) _events.add(event);
  }

  @override
  void notifyListeners() {
    if (!_closed) super.notifyListeners();
  }

  void _watchPlaybackStats(String sessionId) {
    if (_statsSessionId == sessionId) return;
    _statsSessionId = sessionId;
    unawaited(_playbackStatsSubscription?.cancel());
    _playbackStatsSubscription = _repository
        .watchPlaybackStats(sessionId: sessionId)
        .listen((stats) {
          if (_closed) return;
          playbackStats.value = stats;
          _updateBufferMargin(stats);
          unawaited(_logStartupProgress(stats));
        });
  }

  void _watchDiagnostics() {
    _diagnosticsTimer?.cancel();
    _diagnosticsTimer = Timer.periodic(
      _diagnosticsInterval,
      (_) => unawaited(_refreshPlaybackDiagnostics()),
    );
  }

  void _stopWatchingDiagnostics() {
    _diagnosticsTimer?.cancel();
    _diagnosticsTimer = null;
  }

  /// A stopped file's stats stream ends with the file. The next [open] watches
  /// again, also when it belongs to the same session.
  void _stopWatchingPlaybackStats() {
    unawaited(_playbackStatsSubscription?.cancel());
    _playbackStatsSubscription = null;
    _statsSessionId = null;
    playbackStats.value = null;
  }

  Future<void> _onRenderingPreferencesChanged({
    SubtitlePreferences? subtitles,
    PlayerDecodingPreferences? decoding,
  }) async {
    if (_closed) return;
    final previousSubtitles = _subtitlePreferences;
    final previousDecoding = _decodingPreferences;
    _subtitlePreferences = subtitles ?? previousSubtitles;
    _decodingPreferences = decoding ?? previousDecoding;

    if (requiresPlaybackRecreation(
      previousSubtitlePreferences: previousSubtitles,
      nextSubtitlePreferences: _subtitlePreferences,
      previousDecodingPreferences: previousDecoding,
      nextDecodingPreferences: _decodingPreferences,
    )) {
      await _recreatePlayer();
      return;
    }

    // The Flutter subtitle view reads [subtitleViewConfiguration].
    if (subtitles != null) notifyListeners();
    await _applyMpvProperties({
      if (subtitles != null) ..._subtitleMpvProperties,
      if (decoding != null) ..._debandMpvProperties,
    });
    if (decoding != null) unawaited(_refreshPlaybackDiagnostics());
  }

  void _createPlayer() {
    final configuration = buildPlayerRenderingConfiguration(
      _subtitlePreferences,
      _decodingPreferences,
    );
    final player = _playerBuilder(configuration.playerConfiguration);
    _player = player;
    _audioTransport = _MediaKitAudioTransport(
      player,
      _userVolume,
      audioFadeDuration,
    );
    _videoController = _videoControllerBuilder(
      player,
      configuration.videoControllerConfiguration,
    );
    selectedTrack.value = const Track();
    availableTracks.value = const Tracks();
    buffering.value = player.state.buffering;
    _attachPlayerListeners(player);
  }

  Future<void> _openPlayback({bool failingOver = false}) async {
    final session = _session;
    final player = _player;
    if (_closed || session == null || player == null) return;
    final restoringVolume = _audioTransport?.restore(pauseIfFading: true);
    final startupGeneration = ++_startupGeneration;
    _ignoreEofTrackReset = false;
    _ignoreEofTracksReset = false;
    _lastMpvErrorFailure = PlayerEngineFailure.generic;
    selectedTrack.value = const Track();
    availableTracks.value = const Tracks();
    _externalSubtitleReady = false;
    _hwdecTextureFallbackArmed = false;
    _hwdecTextureFallbackApplied = false;
    _reopened = _opened;
    _opened = true;
    _startupClock
      ..reset()
      ..start();
    _cancelStartupTimeout();
    _cancelErrorCheck();
    _updateStartupState(
      PlayerEngineStartupState.openingSource(failingOver: failingOver),
    );

    appLog.log(
      'Opening media source in media_kit. '
      'server=${session.server ?? 'default'} '
      'quality=${session.quality ?? 'auto'} '
      'url=${session.streamUrl}',
      name: 'iris.player.media',
    );
    try {
      await _applyMpvProperties({
        ...playbackMpvProperties,
        ..._debandMpvProperties,
        ..._subtitleMpvProperties,
      });
      await _restoreHwdecIfOverridden(startupGeneration);
      await _applyDemuxerLavfOptions();
      await _applyPlaybackRate();
      await restoringVolume;
      if (_closed || startupGeneration != _startupGeneration) return;
      _preferredTracksApplied = false;
      _openTarget = _openPosition;
      _hwdecTextureFallbackArmed = true;
      await player.open(
        Media(
          session.streamUrl,
          httpHeaders: session.httpHeaders.isEmpty ? null : session.httpHeaders,
          start: _openPosition,
        ),
        play: allowsStartingMediaPlayback,
      );
      if (_closed || startupGeneration != _startupGeneration) return;
      _externalSubtitleReady = true;
      _attachExternalSubtitle(player.state.tracks);

      appLog.log(
        'media_kit opened the stream successfully. Waiting for first frame or timeline metadata.',
        name: 'iris.player.media',
      );
      _transitionToWaitingForFirstFrame(startupGeneration);
    } catch (error, stackTrace) {
      appLog.log(
        'media_kit failed to open the stream.',
        name: 'iris.player.media',
        error: error,
        stackTrace: stackTrace,
        level: 'ERROR',
      );
      if (startupGeneration != _startupGeneration) return;
      await _tryFailoverOrFail(classifyMpvError('$error'));
    }
  }

  /// Raises the subtitles mpv draws itself (libass) by [fraction] of the
  /// video's height, clear of controls over the video; 0 puts them back.
  Future<void> liftSubtitles(double fraction) async {
    final lift = fraction.clamp(0.0, 0.6);
    if (lift == _subtitleLift) return;
    _subtitleLift = lift;
    final platform = _player?.platform;
    if (platform == null || _closed) return;
    try {
      await _setMpvProperty(platform, 'sub-pos', _liftedSubtitlePosition);
    } catch (error) {
      developer.log(
        'Failed to move subtitles.',
        name: 'iris.player.media',
        error: error,
      );
    }
  }

  bool get pictureInPictureSubtitles => _pictureInPictureSubtitles;

  /// Flutter overlays cannot appear in AVKit's separate video layer.
  Future<void> setPictureInPictureSubtitles(bool enabled) async {
    if (_closed || enabled == _pictureInPictureSubtitles) return;
    _pictureInPictureSubtitles = enabled;
    final native =
        enabled || (_player?.platform?.configuration.libass ?? false);
    await _applyMpvProperties({
      'sub-ass': native ? 'yes' : 'no',
      'sub-visibility': native ? 'yes' : 'no',
      'secondary-sub-visibility': native ? 'yes' : 'no',
    });
    if (!_closed) notifyListeners();
  }

  /// mpv's `sub-pos` (percent of the height, 100 = bottom) with the lift.
  String get _liftedSubtitlePosition {
    final position = subtitleMpvPosition(_subtitlePreferences.verticalPosition);
    final lifted = position - (_subtitleLift * 100).round();
    return lifted.clamp(0, 150).toString();
  }

  Map<String, String> get _debandMpvProperties =>
      buildDebandMpvProperties(enabled: _decodingPreferences.debandEnabled);

  Map<String, String> get _subtitleMpvProperties => {
    ...buildSubtitleMpvProperties(_subtitlePreferences),
    if (_pictureInPictureSubtitles) ...{
      'sub-ass': 'yes',
      'sub-visibility': 'yes',
      'secondary-sub-visibility': 'yes',
    },
    'sub-pos': _liftedSubtitlePosition,
  };

  Future<void> _applyMpvProperties(Map<String, String> properties) async {
    final platform = _player?.platform;
    if (platform == null) return;

    for (final entry in properties.entries) {
      try {
        await _setMpvProperty(platform, entry.key, entry.value);
      } catch (error, stackTrace) {
        developer.log(
          'Failed to apply native player property ${entry.key}.',
          name: 'iris.player.media',
          error: error,
          stackTrace: stackTrace,
        );
      }
    }
  }

  Future<void> _applyDemuxerLavfOptions() async {
    final platform = _player?.platform;
    if (_closed || platform == null || _demuxerLavfOptionsApplied) return;
    var appliedAll = true;
    for (final option in playbackDemuxerLavfOptions) {
      try {
        await _runMpvCommand(platform, [
          'change-list',
          'demuxer-lavf-o',
          'append',
          option,
        ]);
      } catch (error, stackTrace) {
        appliedAll = false;
        developer.log(
          'Failed to append demuxer-lavf-o option $option.',
          name: 'iris.player.media',
          error: error,
          stackTrace: stackTrace,
        );
      }
    }
    if (appliedAll && identical(_player?.platform, platform)) {
      _demuxerLavfOptionsApplied = true;
    }
  }

  Future<void> _restoreHwdecIfOverridden(int startupGeneration) async {
    final player = _player;
    final platform = player?.platform;
    if (_closed || player == null || platform == null || !_hwdecOverridden) {
      return;
    }
    final configured =
        buildVideoControllerConfiguration(_decodingPreferences).hwdec ??
        'auto-safe';
    try {
      // Unload the file that failed hardware texture init before restoring
      // hwdec so mpv does not re-init VideoToolbox on the old file or emit a
      // stray texture error right before opening the next one.
      await player.stop();
      if (_closed ||
          !identical(_player, player) ||
          startupGeneration != _startupGeneration) {
        return;
      }
      await _setMpvProperty(platform, 'hwdec', configured);
      if (identical(_player?.platform, platform)) _hwdecOverridden = false;
    } catch (error, stackTrace) {
      developer.log(
        'Failed to restore configured hwdec ($configured).',
        name: 'iris.player.media',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  Future<void> _recreatePlayer() async {
    if (_closed) return;
    if (_reconfiguring) {
      _recreateQueued = true;
      return;
    }
    if (_player == null) return;

    final fileGeneration = _fileGeneration;
    final recreation = _recreation = Completer<void>();
    _reconfiguring = true;
    try {
      do {
        _recreateQueued = false;
        _startupGeneration++;
        appLog.log(
          'Recreating media_kit player because native rendering preferences changed. libass=${_subtitlePreferences.libassEnabled} hwdec=${_decodingPreferences.hwdecMode.name}',
          name: 'iris.player.media',
        );
        _updateStartupState(const PlayerEngineStartupState.openingSource());
        notifyListeners();

        await _disposePlayer();
        if (_closed) break;
        _createPlayer();
        notifyListeners();

        if (fileGeneration == _fileGeneration) await _openPlayback();
      } while (_recreateQueued && !_closed);
    } finally {
      _reconfiguring = false;
      _recreation = null;
      recreation.complete();
      if (!_closed) notifyListeners();
    }
  }

  void _attachPlayerListeners(Player player) {
    // media_kit 1.2.6 exposes unfiltered metadata only via protected controllers.
    final platform = player.platform;
    // ignore: invalid_use_of_protected_member
    final trackEvents = platform?.trackController.stream ?? player.stream.track;
    final trackLists =
        // ignore: invalid_use_of_protected_member
        platform?.tracksController.stream ?? player.stream.tracks;
    final logEvents =
        // ignore: invalid_use_of_protected_member
        platform?.logController.stream ?? player.stream.log;
    _playerSubscriptions.addAll([
      player.stream.buffering.listen(_onBuffering),
      player.stream.playing.listen(_onPlaying),
      player.stream.completed.listen(_onCompleted),
      player.stream.position.listen(_onPosition),
      player.stream.duration.listen(_onDuration),
      player.stream.rate.listen((_) => _emit(const PlayerEngineMediaChanged())),
      trackEvents.listen(_onTrack),
      trackLists.listen(_onTracks),
      player.stream.error.listen(_onError),
      logEvents.listen(_onLog),
    ]);
  }

  bool get _isReady => _startupState.phase == PlayerEnginePhase.ready;

  void _onBuffering(bool value) {
    if (_closed) return;
    developer.log(
      'media_kit buffering changed: $value',
      name: 'iris.player.media',
    );
    buffering.value = value;
    _emit(const PlayerEngineMediaChanged());
    _refreshAdvancing();
    unawaited(_logCacheBufferingState('buffering changed'));
  }

  void _noteMotion(Duration position) {
    if (_movedSinceReady) return;
    final from = _readyPosition;
    if (from == null) {
      _readyPosition = position;
    } else if (position != from) {
      _movedSinceReady = true;
      _refreshAdvancing();
    }
  }

  /// The first frame is shown, as the controller reports it for a file
  /// opened afresh, or the position has moved since the file was ready.
  bool get _pictureMoves =>
      _movedSinceReady ||
      (_startAnnounced && _startupState.firstFrameRendered && !_reopened);

  void _refreshAdvancing() {
    if (_closed) return;
    // A reopened file (retry, quality, a fresh link) starts over: nothing
    // counts while it loads behind the spinner.
    // From the player's state, not [buffering]: a batch of its events
    // reaches this through whichever handler runs first.
    final state = _player?.state;
    final now =
        _isReady &&
        _pictureMoves &&
        state != null &&
        state.playing &&
        !state.buffering;
    advancing.value = now;
    if (now && !_hasAdvanced) {
      _hasAdvanced = true;
      // The offers held back until the picture moved.
      _refreshPositionOffers();
    }
  }

  void _onPlaying(bool playing) {
    if (_closed) return;
    developer.log(
      'media_kit playing changed: $playing',
      name: 'iris.player.media',
    );
    _refreshAdvancing();
    _emit(const PlayerEngineMediaChanged());
    if (!_isReady) return;
    if (!playing) _reportProgress(flush: true);
  }

  void _onCompleted(bool completed) {
    if (_closed || _session == null) return;
    _ignoreEofTrackReset = completed;
    _ignoreEofTracksReset = completed;
    developer.log(
      'media_kit completed changed: $completed',
      name: 'iris.player.media',
    );
    // Seeking back from the end clears it.
    this.completed.value = completed && _isReady;
    _emit(const PlayerEngineMediaChanged());
    if (this.completed.value) _emit(const PlayerEngineCompleted());
  }

  void _onPosition(Duration position) {
    if (_closed || !_isReady || _reconfiguring) return;
    // mpv may report zero before the resume seek lands; do not let that
    // overwrite the saved position.
    if (position == Duration.zero && _openPosition != null) return;
    _noteMotion(position);
    _lastKnownPosition = position;
    _updatePositionOffers(position);
    _reportProgress();
  }

  void _resetPositionOffers() {
    _chapters = const [];
    timeline.value = const [];
    _chapterSegments = const [];
    _lookedUpSegments = const [];
    _skipTimesPending = false;
    finishing.value = false;
    _watchedReported = false;
    skipSegment.value = null;
    skipForwardOffered.value = false;
  }

  void _refreshTimeline() {
    final parts = timelineParts(
      chapters: _chapters,
      segments: _lookedUpSegments,
      duration: _player?.state.duration ?? Duration.zero,
    );
    if (!sameList(parts, timeline.value)) timeline.value = parts;
  }

  void _refreshPositionOffers() {
    final position = _lastKnownPosition;
    if (position != null && _player != null) _updatePositionOffers(position);
  }

  void _updatePositionOffers(Duration position) {
    final duration = player.state.duration;
    if (duration <= Duration.zero) return;
    final segments = _skipSegments;
    final currentSegment = segments
        .where(
          (segment) =>
              segment.kind != PlayerSkipKind.ending &&
              segment.contains(position),
        )
        .firstOrNull;
    final finishingNow = position >= _finishingStart(segments, duration);
    if (finishingNow && !_watchedReported) {
      _watchedReported = true;
      _emit(const PlayerEngineWatched());
    }
    // Nothing is offered over a picture that has not moved yet: a file
    // still filling its buffer would count an offer down unseen.
    if (!_hasAdvanced) return;
    skipSegment.value = currentSegment;
    skipForwardOffered.value =
        position < _skipForwardWindow &&
        !_skipTimesPending &&
        !segments.any((segment) => segment.kind == PlayerSkipKind.opening);
    finishing.value = finishingNow;
  }

  /// The ending's start when known (an "ending" in the first half is a
  /// misnamed chapter), otherwise the point where the file counts as
  /// watched.
  Duration _finishingStart(
    List<PlayerSkipSegment> segments,
    Duration duration,
  ) {
    for (final segment in segments) {
      if (segment.kind == PlayerSkipKind.ending &&
          segment.start >= duration ~/ 2) {
        return segment.start;
      }
    }
    return duration * WatchProgress.finishedFraction;
  }

  /// Reads the chapters mpv found in the file; BD rips usually name the
  /// opening and the ending.
  Future<void> _loadChapters(int startupGeneration) async {
    final count =
        int.tryParse(
          await _readNativeStringProperty('chapter-list/count') ?? '',
        ) ??
        0;
    final chapters = <PlayerChapter>[];
    for (var index = 0; index < count; index++) {
      final title = await _readNativeStringProperty(
        'chapter-list/$index/title',
      );
      final seconds = double.tryParse(
        await _readNativeStringProperty('chapter-list/$index/time') ?? '',
      );
      // The reader drops "0", which is the first chapter's time.
      if (seconds == null && index > 0) continue;
      chapters.add(
        PlayerChapter(
          // Untitled chapters still end the one before them.
          title: title ?? '',
          start: Duration(milliseconds: ((seconds ?? 0) * 1000).round()),
        ),
      );
    }
    if (_closed || startupGeneration != _startupGeneration) return;
    _chapters = List.unmodifiable(chapters);
    _refreshTimeline();
    _refreshChapterSegments();
    developer.log(
      'Chapters read. count=${chapters.length} skip=$_chapterSegments',
      name: 'iris.player.media',
    );
    _refreshPositionOffers();
  }

  /// Again once the duration is known: the last chapter ends with the file.
  void _refreshChapterSegments() {
    _chapterSegments = skipSegmentsFromChapters(
      _chapters,
      _player?.state.duration ?? Duration.zero,
    );
  }

  void _onDuration(Duration duration) {
    if (_closed) return;
    _emit(const PlayerEngineMediaChanged());
    _refreshTimeline();
    if (_chapters.isNotEmpty) {
      _refreshChapterSegments();
      _refreshPositionOffers();
    }
    final hasDuration = duration > Duration.zero;
    if (_startupState.hasDuration == hasDuration) return;

    developer.log(
      'media_kit duration metadata changed. duration=$duration hasDuration=$hasDuration',
      name: 'iris.player.media',
    );
    _updateStartupState(_startupState.copyWith(hasDuration: hasDuration));
    _applyPendingSeek();
    _markReadyIfPrepared();
  }

  void _onTrack(Track track) {
    if (_closed || _session == null) return;
    if (_ignoreEofTrackReset && track == const Track()) {
      _ignoreEofTrackReset = false;
      return;
    }
    developer.log(
      'media_kit selected tracks changed. video=${track.video.codec} audio=${track.audio.codec} subtitle=${track.subtitle.codec}',
      name: 'iris.player.media',
    );
    selectedTrack.value = track;
  }

  void _onTracks(Tracks tracks) {
    // media_kit clears both snapshots on EOF, even with mpv's keep-open.
    if (_closed || _session == null) return;
    if (_ignoreEofTracksReset && tracks == const Tracks()) {
      _ignoreEofTracksReset = false;
      return;
    }
    availableTracks.value = tracks;
    _attachExternalSubtitle(tracks);
    unawaited(_applyPreferredTracks(tracks));
    final hasVideoTrack = _hasRealVideoTrack(tracks);
    if (_startupState.hasVideoTrack == hasVideoTrack) return;

    developer.log(
      'media_kit available video tracks changed. count=${tracks.video.length} hasVideoTrack=$hasVideoTrack',
      name: 'iris.player.media',
    );
    _updateStartupState(_startupState.copyWith(hasVideoTrack: hasVideoTrack));
    _markReadyIfPrepared();
  }

  void _attachExternalSubtitle(Tracks tracks) {
    final session = _session;
    final player = _player;
    final generation = _startupGeneration;
    if (!_externalSubtitleReady ||
        !_hasRealVideoTrack(tracks) ||
        session?.subtitleUrl == null ||
        player == null ||
        _externalSubtitleGeneration == generation) {
      return;
    }
    _externalSubtitleGeneration = generation;
    unawaited(() async {
      try {
        await player.setSubtitleTrack(
          SubtitleTrack.uri(
            session!.subtitleUrl!,
            title: 'Русские',
            language: 'ru',
          ),
        );
        final preference = _preferredTracks?.subtitle;
        if (!_closed &&
            generation == _startupGeneration &&
            preference != null) {
          // Adding the external track selects it, even after a preference applied.
          final preferred = matchSubtitleTrack(
            player.state.tracks.subtitle,
            preference,
          );
          if (preferred != null && preferred != player.state.track.subtitle) {
            await player.setSubtitleTrack(preferred);
          }
        }
      } on Object catch (error, stackTrace) {
        appLog.log(
          'Failed to load external subtitles.',
          name: 'iris.player.media',
          error: error,
          stackTrace: stackTrace,
          level: 'WARN',
        );
      }
    }());
  }

  void _onLog(PlayerLog log) {
    if (_closed) return;
    final level = log.level.toLowerCase();
    if (level == 'warn' || level == 'error' || level == 'fatal') {
      final prefix = log.prefix.trim();
      appLog.record(
        log.text,
        name: prefix.isEmpty ? 'mpv' : 'mpv.$prefix',
        level: level.toUpperCase(),
        collapseRepeats: true,
      );
    }
    if (_session == null ||
        !_hwdecTextureFallbackArmed ||
        _hwdecTextureFallbackApplied) {
      return;
    }
    if (log.level != 'error' ||
        !log.text.contains(_hwdecTextureInitFailedMarker)) {
      return;
    }
    final configured = buildVideoControllerConfiguration(
      _decodingPreferences,
    ).hwdec;
    if (configured == 'no') return;
    _hwdecTextureFallbackApplied = true;
    _hwdecOverridden = true;
    unawaited(_fallbackToSoftwareDecoding(_player, _startupGeneration));
  }

  Future<void> _fallbackToSoftwareDecoding(
    Player? player,
    int startupGeneration,
  ) async {
    final platform = player?.platform;
    if (_closed ||
        player == null ||
        platform == null ||
        !identical(_player, player) ||
        startupGeneration != _startupGeneration) {
      return;
    }
    appLog.log(
      'Hardware texture initialization failed; falling back to software decoding for the current file.',
      name: 'iris.player.media',
      level: 'WARN',
    );
    try {
      await _setMpvProperty(platform, 'hwdec', 'no');
    } catch (error, stackTrace) {
      appLog.log(
        'Failed to switch to software decoding after hardware texture failure.',
        name: 'iris.player.media',
        error: error,
        stackTrace: stackTrace,
        level: 'ERROR',
      );
      return;
    }
    if (_closed ||
        !identical(_player, player) ||
        startupGeneration != _startupGeneration) {
      return;
    }
    unawaited(_refreshPlaybackDiagnostics());
  }

  void _onError(String error) {
    if (_closed) return;
    appLog.log(
      'media_kit emitted player error: $error',
      name: 'iris.player.media',
      level: 'ERROR',
      collapseRepeats: true,
    );
    final fallback = resolveAudioFallbackTrack(
      errorMessage: error,
      audioTracks: player.state.tracks.audio,
      selectedAudioTrack: player.state.track.audio,
    );
    if (fallback != null && !_recoveringAudioTrack) {
      appLog.log(
        'Attempting audio fallback after decoder error. selected=${player.state.track.audio.codec} fallback=${fallback.codec} fallbackId=${fallback.id}',
        name: 'iris.player.media',
        level: 'WARN',
      );
      unawaited(_recoverFromUnsupportedAudio(fallback));
      return;
    }
    // Errors of a stopped file (between files) are not playback failures.
    if (_session == null) return;
    final classified = classifyMpvError(error);
    if (classified != PlayerEngineFailure.generic) {
      _lastMpvErrorFailure = classified;
    }
    // mpv logs a hiccup it gets over (a segment that did not load, a frame
    // that did not decode) as it logs one that ends the file: only a file
    // mpv let go of is a failure.
    final startupGeneration = _startupGeneration;
    _errorCheckTimer?.cancel();
    _errorCheckTimer = Timer(errorGrace, () {
      unawaited(_failIfFileDropped(startupGeneration));
    });
  }

  Future<void> _failIfFileDropped(int startupGeneration) async {
    final platform = _player?.platform;
    if (_closed ||
        platform == null ||
        startupGeneration != _startupGeneration ||
        _startupState.phase == PlayerEnginePhase.failed) {
      return;
    }
    final String idle;
    try {
      idle = '${await _getMpvProperty(platform, 'idle-active')}';
    } catch (_) {
      return;
    }
    if (_closed || startupGeneration != _startupGeneration) return;
    if (idle != 'yes') {
      appLog.log(
        'mpv kept the file after an error; playback goes on.',
        name: 'iris.player.media',
      );
      return;
    }
    appLog.log(
      'mpv dropped the file after an error.',
      name: 'iris.player.media',
      level: 'ERROR',
    );
    await _tryFailoverOrFail(_lastMpvErrorFailure);
  }

  void _reportProgress({bool flush = false}) {
    final position = _lastKnownPosition;
    final duration = player.state.duration;
    if (position == null || duration <= Duration.zero) return;
    _emit(PlayerEngineProgress(position, duration, flush: flush));
  }

  /// Applies the release's remembered audio/subtitle choice once per opened
  /// file, as soon as its tracks are known.
  Future<void> _applyPreferredTracks(Tracks tracks) async {
    final preferences = _preferredTracks;
    if (_preferredTracksApplied || preferences == null || preferences.isEmpty) {
      return;
    }
    final hasChoices = tracks.audio.length > 2 || tracks.subtitle.length > 2;
    if (!hasChoices) return;
    _preferredTracksApplied = true;

    try {
      final audio = preferences.audio;
      final audioTrack = audio == null
          ? null
          : matchAudioTrack(tracks.audio, audio);
      if (audioTrack != null && audioTrack != player.state.track.audio) {
        await player.setAudioTrack(audioTrack);
      }
      final subtitle = preferences.subtitle;
      final subtitleTrack = subtitle == null
          ? null
          : matchSubtitleTrack(tracks.subtitle, subtitle);
      if (subtitleTrack != null &&
          subtitleTrack != player.state.track.subtitle) {
        await player.setSubtitleTrack(subtitleTrack);
      }
    } catch (error, stackTrace) {
      developer.log(
        'Unable to apply remembered tracks.',
        name: 'iris.player.media',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  Future<void> _recoverFromUnsupportedAudio(AudioTrack fallbackTrack) async {
    final transport = _audioTransport;
    if (_closed || transport == null) return;
    final generation = transport.generation;
    final shouldResume = transport.wantsToPlay;
    _recoveringAudioTrack = true;
    try {
      await player.setAudioTrack(fallbackTrack);
      if (shouldResume &&
          identical(_audioTransport, transport) &&
          transport.generation == generation &&
          allowsStartingMediaPlayback) {
        await setPlaying(true, fade: false);
      }
      appLog.log(
        'Audio fallback applied successfully. codec=${fallbackTrack.codec} trackId=${fallbackTrack.id}',
        name: 'iris.player.media',
      );
    } catch (error, stackTrace) {
      appLog.log(
        'Audio fallback failed.',
        name: 'iris.player.media',
        error: error,
        stackTrace: stackTrace,
        level: 'ERROR',
      );
      if (!_closed) _fail(PlayerEngineFailure.generic);
    } finally {
      _recoveringAudioTrack = false;
    }
  }

  void _transitionToWaitingForFirstFrame(int startupGeneration) {
    if (_closed || startupGeneration != _startupGeneration) return;

    _updateStartupState(
      _startupState.copyWith(phase: PlayerEnginePhase.waitingForFirstFrame),
    );
    _startupTimeoutTimer = Timer(startupTimeout, () {
      unawaited(_handleStartupTimeout(startupGeneration));
    });
    unawaited(_awaitFirstFrame(startupGeneration));
    _markReadyIfPrepared();
  }

  Future<void> _awaitFirstFrame(int startupGeneration) async {
    try {
      await _firstFrameAwaiter(videoController);
      if (_closed || startupGeneration != _startupGeneration) return;

      appLog.log(
        'media_kit rendered the first frame successfully. '
        't=${(_startupClock.elapsedMilliseconds / 1000).toStringAsFixed(1)}s',
        name: 'iris.player.media',
      );
      _updateStartupState(_startupState.copyWith(firstFrameRendered: true));
      _markReadyIfPrepared();
    } catch (error, stackTrace) {
      if (_closed || startupGeneration != _startupGeneration) return;
      appLog.log(
        'media_kit failed while waiting for the first frame.',
        name: 'iris.player.media',
        error: error,
        stackTrace: stackTrace,
        level: 'ERROR',
      );
      _fail(PlayerEngineFailure.generic);
    }
  }

  Future<void> _handleStartupTimeout(int startupGeneration) async {
    if (_closed ||
        startupGeneration != _startupGeneration ||
        _startupState.phase != PlayerEnginePhase.waitingForFirstFrame) {
      return;
    }

    await _logCacheBufferingState('first frame timeout');
    final failure =
        isOnlineSession &&
            !_startupState.hasDuration &&
            !_startupState.hasVideoTrack
        ? PlayerEngineFailure.timeout
        : PlayerEngineFailure.firstFrameTimeout;
    appLog.log(
      'media_kit startup timed out before the first frame was ready. '
      'failure=${failure.name} '
      'hasDuration=${_startupState.hasDuration} '
      'hasVideoTrack=${_startupState.hasVideoTrack} '
      'firstFrameRendered=${_startupState.firstFrameRendered}',
      name: 'iris.player.media',
      level: 'ERROR',
    );
    await _tryFailoverOrFail(failure);
  }

  void _markReadyIfPrepared() {
    if (_startupState.phase != PlayerEnginePhase.waitingForFirstFrame) return;

    final hasFallbackReadiness =
        _startupState.hasDuration && _startupState.hasVideoTrack;
    if (!_startupState.firstFrameRendered && !hasFallbackReadiness) return;

    final readinessReason = _startupState.firstFrameRendered
        ? 'first-frame'
        : 'timeline-fallback';
    appLog.log(
      'media_kit playback is ready. reason=$readinessReason firstFrameRendered=${_startupState.firstFrameRendered} hasDuration=${_startupState.hasDuration} hasVideoTrack=${_startupState.hasVideoTrack}',
      name: 'iris.player.media',
    );
    _cancelStartupTimeout();
    _renewsOnFailure = true;
    _updateStartupState(
      _startupState.copyWith(
        phase: PlayerEnginePhase.ready,
        failingOver: false,
      ),
    );
    // A seek asked for during startup decides where playback is.
    if (_pendingSeek != null) _openTarget = null;
    _applyPendingSeek();
    unawaited(_checkOpenedAt(_startupGeneration));
    unawaited(_loadChapters(_startupGeneration));
  }

  /// The video gives way to the error; mpv, which may still get the file
  /// going, is paused, so nothing plays behind it. Retry opens it anew.
  /// mpv does not start every stream where asked (some HLS opens at 0
  /// whatever the start), so once the file is ready it is sent there.
  Future<void> _checkOpenedAt(int startupGeneration) async {
    final target = _openTarget;
    _openTarget = null;
    final player = _player;
    final platform = player?.platform;
    if (target == null || player == null || platform == null) return;
    final double? seconds;
    try {
      seconds = double.tryParse(
        '${await _getMpvProperty(platform, 'time-pos')}',
      );
    } catch (_) {
      return;
    }
    if (seconds == null ||
        _closed ||
        startupGeneration != _startupGeneration ||
        _pendingSeek != null) {
      return;
    }
    final actual = Duration(milliseconds: (seconds * 1000).round());
    if ((actual - target).abs() <= _openTolerance) return;
    developer.log(
      'mpv opened the file at $actual instead of $target; seeking there.',
      name: 'iris.player.media',
    );
    await _seekPlayer(player, target);
  }

  void _fail(PlayerEngineFailure failure) {
    appLog.log(
      'Playback failed. failure=${failure.name} '
      'server=${_session?.server ?? 'default'}',
      name: 'iris.player.media',
      level: 'ERROR',
    );
    _cancelStartupTimeout();
    _cancelErrorCheck();
    final player = _player;
    if (player != null) {
      unawaited(
        setPlaying(false, fade: false).catchError((Object error) {
          developer.log(
            'media_kit failed to pause a failed file.',
            name: 'iris.player.media',
            error: error,
          );
        }),
      );
    }
    _updateStartupState(
      _startupState.copyWith(
        phase: PlayerEnginePhase.failed,
        failure: failure,
        failingOver: false,
      ),
    );
  }

  void _updateStartupState(PlayerEngineStartupState next) {
    if (next == _startupState) return;
    final wasReady = _isReady;
    _startupState = next;
    if (wasReady != _isReady) _emit(const PlayerEngineMediaChanged());
    if (next.phase != PlayerEnginePhase.ready) {
      _movedSinceReady = false;
      _readyPosition = null;
    }
    if (!_closed) phase.value = next.phase;
    notifyListeners();
    // A picture on screen is when the file has started for the viewer.
    if (!_startAnnounced &&
        next.phase == PlayerEnginePhase.ready &&
        next.firstFrameRendered) {
      _startAnnounced = true;
      _emit(const PlayerEnginePlaybackStarted());
    }
    _refreshAdvancing();
  }

  void _cancelStartupTimeout() {
    _startupTimeoutTimer?.cancel();
    _startupTimeoutTimer = null;
  }

  void _cancelErrorCheck() {
    _errorCheckTimer?.cancel();
    _errorCheckTimer = null;
  }

  void _updateBufferMargin(PlayerPlaybackStats stats) {
    final next = resolvePlayerBufferMargin(stats);
    if (next != bufferMargin.value) bufferMargin.value = next;
  }

  /// mpv's view of a starting stream: where it reads the file, what its
  /// cache holds, and whether it waits for data.
  static const _startupMpvProperties = [
    'stream-pos',
    'file-size',
    'time-pos',
    'demuxer-cache-time',
    'demuxer-cache-duration',
    'cache-buffering-state',
    'paused-for-cache',
    'core-idle',
  ];

  /// Until the first picture, a line per stats update: what the torrent
  /// delivers next to what mpv has, to tell a slow swarm from a demuxer
  /// waiting on data elsewhere in the file.
  Future<void> _logStartupProgress(PlayerPlaybackStats stats) async {
    final state = _startupState;
    if (state.firstFrameRendered ||
        state.phase == PlayerEnginePhase.failed ||
        !_startupClock.isRunning) {
      return;
    }
    final elapsed = _startupClock.elapsedMilliseconds / 1000;
    final platform = _player?.platform;
    final mpv = <String>[];
    if (platform != null) {
      for (final name in _startupMpvProperties) {
        try {
          final value = await _getMpvProperty(platform, name);
          mpv.add('$name=$value');
        } catch (_) {}
      }
    }
    developer.log(
      'Startup progress. t=${elapsed.toStringAsFixed(1)}s '
      'phase=${state.phase.name} '
      'rate=${stats.downloadRateBytesPerSecond ~/ 1024}KB/s '
      'peers=${stats.activePeers} '
      'buffer=${stats.bufferPieces}/${stats.readaheadWindow} pieces '
      '${stats.bufferSeconds.toStringAsFixed(1)}s '
      'mpv: ${mpv.join(' ')}',
      name: 'iris.player.startup',
    );
  }

  Future<void> _logCacheBufferingState(String reason) async {
    final platform = _player?.platform;
    if (platform == null) return;

    try {
      final cacheBufferingState = await _getMpvProperty(
        platform,
        'cache-buffering-state',
      );
      developer.log(
        'media_kit cache buffering state. reason=$reason value=$cacheBufferingState',
        name: 'iris.player.media',
      );
    } catch (_) {}
  }

  Future<void> _refreshPlaybackDiagnostics() async {
    if (_closed) return;
    final player = _player;
    if (player?.platform == null) {
      _diagnosticsGeneration++;
      diagnostics.value = null;
      return;
    }

    final generation = ++_diagnosticsGeneration;
    final debandRaw = await _readNativeStringProperty('deband');
    final next = PlayerPlaybackDiagnostics(
      hwdecCurrent: await _readNativeStringProperty('hwdec-current'),
      currentVo: await _readNativeStringProperty('current-vo'),
      videoCodec: await _readNativeStringProperty('current-tracks/video/codec'),
      videoDecoder: await _readNativeStringProperty(
        'current-tracks/video/decoder',
      ),
      videoDecoderDescription: await _readNativeStringProperty(
        'current-tracks/video/decoder-desc',
      ),
      deband: debandRaw == 'yes' ? 'yes' : null,
    );
    if (_closed ||
        !identical(_player, player) ||
        generation != _diagnosticsGeneration) {
      return;
    }

    final value = next.isEmpty ? null : next;
    if (diagnostics.value != value) diagnostics.value = value;
  }

  Future<String?> _readNativeStringProperty(String property) async {
    final platform = _player?.platform;
    if (platform == null) return null;

    try {
      final value = await _getMpvProperty(platform, property);
      if (value is! String) return null;
      final trimmed = value.trim();
      if (trimmed.isEmpty || trimmed == '0') return null;
      return trimmed;
    } catch (_) {
      return null;
    }
  }

  Future<void> _disposePlayer() async {
    final player = _player;
    final restoringVolume = _audioTransport?.restore(pauseIfFading: true);
    _audioTransport = null;
    // The old controller stays until a new one replaces it.
    _player = null;
    _diagnosticsGeneration++;
    _pictureInPictureSubtitles = false;
    _demuxerLavfOptionsApplied = false;
    _hwdecTextureFallbackArmed = false;
    _hwdecTextureFallbackApplied = false;
    _hwdecOverridden = false;
    _cancelStartupTimeout();
    final subscriptions = List.of(_playerSubscriptions);
    _playerSubscriptions.clear();
    if (!_closed) diagnostics.value = null;
    for (final subscription in subscriptions) {
      await subscription.cancel();
    }
    await restoringVolume;
    await player?.dispose();
  }
}

/// mpv's own property access, which [PlatformPlayer] does not declare.
///
/// Only once mpv exists: read before (a player still starting, as the
/// first one of the app copies its fonts) it would dereference no handle
/// and take the app down. The video controller is not waited for; a read
/// should not hang on it.
Future<Object?> _getMpvProperty(PlatformPlayer platform, String name) async {
  if (!platform.completer.isCompleted) {
    await platform.waitForPlayerInitialization;
  }
  return await (platform as dynamic).getProperty(
    name,
    waitForInitialization: false,
  );
}

Future<void> _setMpvProperty(
  PlatformPlayer platform,
  String name,
  String value,
) async {
  await (platform as dynamic).setProperty(name, value);
}

Future<void> _runMpvCommand(
  PlatformPlayer platform,
  List<String> command,
) async {
  await (platform as dynamic).command(command);
}

bool _hasRealVideoTrack(Tracks tracks) {
  return tracks.video.any((track) => track.id != 'auto' && track.id != 'no');
}

Player _defaultPlayerBuilder(PlayerConfiguration configuration) {
  return Player(configuration: configuration);
}

VideoController _defaultVideoControllerBuilder(
  Player player,
  VideoControllerConfiguration configuration,
) {
  return VideoController(player, configuration: configuration);
}

/// The controller's signal comes once, for the first file; every file is
/// then known by mpv sizing its video output anew.
Future<void> _defaultFirstFrameAwaiter(VideoController controller) async {
  await controller.waitUntilFirstFrameRendered;
  final player = controller.player;
  await playerVideoSized(
    state: () => player.state,
    widths: player.stream.width,
  );
}
