import 'dart:async';

import 'package:iris/shared/logging/app_log.dart';

import 'package:iris/features/online_sources/domain/entities/online_provider.dart';
import 'package:iris/features/online_sources/domain/entities/online_release.dart';
import 'package:iris/features/online_sources/domain/entities/online_stream.dart';
import 'package:iris/features/online_sources/domain/online_episode_files.dart';
import 'package:iris/features/online_sources/domain/online_stream_choice.dart';
import 'package:iris/features/online_sources/domain/repositories/animejoy_account_repository.dart';
import 'package:iris/features/online_sources/domain/repositories/online_quality_preferences.dart';
import 'package:iris/shared/online/online_source_link.dart';
import 'package:iris/features/online_sources/domain/repositories/online_sources_repository.dart';
import 'package:iris/features/player/domain/entities/player_launch_update.dart';
import 'package:iris/features/player/domain/entities/player_playback_stats.dart';
import 'package:iris/features/player/domain/entities/player_session.dart';
import 'package:iris/features/player/domain/entities/player_video_file.dart';
import 'package:iris/features/player/domain/entities/prepared_player_source.dart';
import 'package:iris/features/player/domain/repositories/player_repository.dart';
import 'package:iris/shared/torrent/preparation_cancelled_exception.dart';

/// Plays an online release as a torrent is played: its episodes are the
/// files, and each prepared player gets its own session id backed by the
/// release's [OnlineSourceLink].
///
/// Stream links expire, so each episode's link is asked for right before it
/// plays; mpv does the buffering. The quality is the one chosen for
/// watching, the best when none is.
class OnlinePlayerRepository implements PlayerRepository {
  OnlinePlayerRepository({
    required OnlineSourcesRepository repository,
    OnlineQualityPreferences? qualityPreferences,
    AnimejoyAccountRepository? animejoyAccount,
    Duration streamCacheTtl = defaultStreamCacheTtl,
    DateTime Function() now = DateTime.now,
  }) : _repository = repository,
       _qualityPreferences = qualityPreferences,
       _animejoyAccount = animejoyAccount,
       _streamCacheTtl = streamCacheTtl,
       _now = now;

  static const _sessionPrefix = 'online-session:';
  static const defaultStreamCacheTtl = Duration(minutes: 5);

  /// Whether [sessionId] belongs to an online playback session (either a
  /// per-player session id or a raw [OnlineSourceLink]).
  static bool isOnlineSessionId(String sessionId) =>
      sessionId.startsWith(_sessionPrefix) ||
      OnlineSourceLink.tryParse(sessionId) != null;

  final OnlineSourcesRepository _repository;
  final OnlineQualityPreferences? _qualityPreferences;
  final AnimejoyAccountRepository? _animejoyAccount;
  final Duration _streamCacheTtl;
  final DateTime Function() _now;

  int _nextSessionId = 0;

  /// Active online sessions, each isolated by its own id so a closing player
  /// never clears a replacement player for the same release.
  final _sessions = <String, _OnlineSession>{};

  /// Stops waiting when [cancelled] completes; a slow server's late answer
  /// is dropped.
  @override
  Future<PreparedPlayerSource> prepareSource({
    required String magnet,
    Future<void>? cancelled,
  }) async {
    final sessionId = '$_sessionPrefix${++_nextSessionId}';
    final session = _OnlineSession(link: magnet);
    _sessions[sessionId] = session;
    final OnlineRelease release;
    try {
      release = await _release(session, cancelled: cancelled);
    } on PreparationCancelledException {
      if (identical(_sessions[sessionId], session)) {
        _sessions.remove(sessionId);
      }
      rethrow;
    } on Object catch (error) {
      appLog.log(
        'Online release $sessionId did not prepare: $error',
        name: 'iris.player.online',
        level: 'WARN',
      );
      if (identical(_sessions[sessionId], session)) {
        _sessions.remove(sessionId);
      }
      rethrow;
    }
    return PreparedPlayerSource(
      sessionId: sessionId,
      files: [
        for (final (index, episode) in onlineEpisodeFileIndices(
          release,
        ).indexed)
          PlayerVideoFile(
            index: episode,
            name: onlineEpisodeFileName(
              release.episodes[index].number,
              release.episodes[index].title,
            ),
            size: 0,
            extension: '',
            episodeNumber: release.episodes[index].number,
            title: release.episodes[index].title,
            duration: release.episodes[index].duration,
          ),
      ],
    );
  }

  /// One update, ready or failed. Cancelling does not wait for the server:
  /// switching episodes or leaving the player stays immediate, and an
  /// answer that comes after is dropped.
  @override
  Stream<PlayerLaunchUpdate> startPlayback({
    required String sessionId,
    required int fileIndex,
  }) {
    final cancelled = Completer<void>();
    late final StreamController<PlayerLaunchUpdate> controller;
    controller = StreamController<PlayerLaunchUpdate>(
      onListen: () async {
        final session = _sessionFor(sessionId);
        if (session == null) {
          controller.add(const PlayerLaunchFailureUpdate());
          await controller.close();
          return;
        }
        final launched = await _launch(
          session: session,
          sessionId: sessionId,
          fileIndex: fileIndex,
          cancelled: cancelled.future,
        );
        if (cancelled.isCompleted ||
            !identical(_sessions[sessionId], session)) {
          return;
        }
        if (launched.update is PlayerLaunchReadyUpdate) {
          session.playingFileIndex = fileIndex;
          session.episodeStreams = launched.cachedStreams;
          session.failedUrls.clear();
          session.failedServers.clear();
        }
        controller.add(launched.update);
        await controller.close();
      },
      onCancel: cancelled.complete,
    );
    return controller.stream;
  }

  Future<({PlayerLaunchUpdate update, _CachedEpisodeStreams? cachedStreams})>
  _launch({
    required _OnlineSession session,
    required String sessionId,
    required int fileIndex,
    required Future<void> cancelled,
  }) async {
    try {
      final fetched = await _fetchEpisodeStreams(
        session,
        fileIndex,
        cancelled: cancelled,
      );
      final resolved = _selectSession(
        sessionId: sessionId,
        allStreams: fetched.streams,
        preferredServer: session.preferredServer,
      );
      if (resolved == null) throw const NoOnlineStreamsException();
      return (
        update: PlayerLaunchReadyUpdate(resolved),
        cachedStreams: fetched,
      );
    } on PreparationCancelledException {
      return (update: const PlayerLaunchFailureUpdate(), cachedStreams: null);
    } on Object catch (error) {
      appLog.log(
        'Online episode $fileIndex of $sessionId did not start: $error',
        name: 'iris.player.online',
        level: 'WARN',
      );
      return (
        update: PlayerLaunchFailureUpdate(
          reason: playerLaunchFailureFromError(error),
        ),
        cachedStreams: null,
      );
    }
  }

  /// Issues another [PlayerSession] for the playing episode:
  /// - [PlayerSessionRenewalReason.switchStream] reuses the episode's fresh
  ///   stream pool when available so quality or server switches avoid an extra
  ///   resolver round-trip;
  /// - [PlayerSessionRenewalReason.streamFailed] switches to an untried mirror
  ///   or server in the fresh pool before refreshing links from the network;
  /// - [PlayerSessionRenewalReason.refreshLink] always resolves fresh links.
  @override
  Future<PlayerSession?> renewSession(
    PlayerSession session, {
    PlayerSessionRenewalReason reason = PlayerSessionRenewalReason.refreshLink,
    String? server,
  }) async {
    final state = _sessions[session.sessionId];
    final fileIndex = state?.playingFileIndex;
    if (state == null || fileIndex == null) return null;

    return switch (reason) {
      PlayerSessionRenewalReason.switchStream => _switchStream(
        state,
        session.sessionId,
        fileIndex,
        server: server,
      ),
      PlayerSessionRenewalReason.streamFailed => _failoverStream(
        state,
        session,
        fileIndex,
      ),
      PlayerSessionRenewalReason.refreshLink => _refreshStream(
        state,
        session.sessionId,
        fileIndex,
        server: server,
      ),
    };
  }

  Future<PlayerSession?> _switchStream(
    _OnlineSession state,
    String sessionId,
    int fileIndex, {
    String? server,
  }) async {
    final cached = _freshEpisodeStreams(state, fileIndex);
    _CachedEpisodeStreams? fetched;
    final List<OnlineStream> allStreams;
    if (cached != null) {
      allStreams = cached;
    } else {
      fetched = await _fetchEpisodeStreams(state, fileIndex);
      if (!_isStillPlaying(sessionId, state, fileIndex)) return null;
      allStreams = fetched.streams;
    }

    final PlayerSession? built;
    if (server != null) {
      final matching = filterOnlineStreamsBySource(allStreams, server);
      if (matching.isEmpty) {
        if (fetched != null) state.episodeStreams = fetched;
        return null;
      }
      built = _buildSession(
        sessionId: sessionId,
        allStreams: allStreams,
        candidateStreams: matching,
        pinnedServer: true,
      );
      if (built == null) return null;
      if (fetched != null) state.episodeStreams = fetched;
      state.preferredServer = server;
      state.failedServers.remove(server);
      for (final item in matching) {
        state.failedUrls.remove(item.url);
      }
    } else {
      built = _selectSession(
        sessionId: sessionId,
        allStreams: allStreams,
        preferredServer: state.preferredServer,
      );
      if (built == null) return null;
      if (fetched != null) state.episodeStreams = fetched;
    }

    appLog.log(
      'Switched stream of online episode $fileIndex of $sessionId '
      '(server=${built.server ?? 'default'}, quality=${built.quality}p, '
      'cached=${fetched == null}).',
      name: 'iris.player.online',
    );
    return built;
  }

  Future<PlayerSession?> _failoverStream(
    _OnlineSession state,
    PlayerSession session,
    int fileIndex,
  ) async {
    final failedUrls = {...state.failedUrls, session.streamUrl};
    final failedServers = {
      ...state.failedServers,
      if (session.server != null && session.server!.isNotEmpty) session.server!,
    };
    final cached = _freshEpisodeStreams(state, fileIndex);
    if (cached != null) {
      final untried = [
        for (final item in cached)
          if (!failedUrls.contains(item.url) &&
              (item.source.isEmpty || !failedServers.contains(item.source)))
            item,
      ];
      if (untried.isNotEmpty) {
        final chosen = chooseOnlineStream(
          untried,
          maxQuality: _qualityPreferences?.watching,
        );
        if (chosen != null) {
          final nextServer = chosen.source.isEmpty ? null : chosen.source;
          final serverStreams = nextServer == null
              ? cached
              : filterOnlineStreamsBySource(cached, nextServer);
          state.failedUrls
            ..clear()
            ..addAll(failedUrls);
          state.failedServers
            ..clear()
            ..addAll(failedServers);
          state.preferredServer = nextServer;
          appLog.log(
            'Failing over online episode $fileIndex of ${session.sessionId} '
            'from ${session.server ?? 'default'} to ${nextServer ?? 'mirror'}.',
            name: 'iris.player.online',
            level: 'WARN',
          );
          return PlayerSession(
            sessionId: session.sessionId,
            streamUrl: chosen.url,
            subtitleUrl: chosen.subtitleUrl,
            httpHeaders: chosen.httpHeaders,
            qualities: onlineQualities(serverStreams),
            quality: chosen.quality,
            servers: onlineStreamSources(cached),
            server: nextServer,
          );
        }
      }
    }

    // No untried mirror remained in the fresh pool (or the pool expired):
    // fetch fresh links from the network.
    final fetched = await _fetchEpisodeStreams(state, fileIndex);
    if (!_isStillPlaying(session.sessionId, state, fileIndex)) return null;
    final exhaustedPool = cached != null;
    final preferred = exhaustedPool ? null : state.preferredServer;
    final built = _selectSession(
      sessionId: session.sessionId,
      allStreams: fetched.streams,
      preferredServer: preferred,
    );
    if (built == null) throw const NoOnlineStreamsException();
    state.episodeStreams = fetched;
    state.failedUrls.clear();
    state.failedServers.clear();
    if (exhaustedPool) state.preferredServer = null;
    appLog.log(
      'Renewed the link of online episode $fileIndex of ${session.sessionId}.',
      name: 'iris.player.online',
    );
    return built;
  }

  Future<PlayerSession?> _refreshStream(
    _OnlineSession state,
    String sessionId,
    int fileIndex, {
    String? server,
  }) async {
    final fetched = await _fetchEpisodeStreams(state, fileIndex);
    if (!_isStillPlaying(sessionId, state, fileIndex)) return null;

    final PlayerSession? built;
    if (server != null) {
      final matching = filterOnlineStreamsBySource(fetched.streams, server);
      if (matching.isEmpty) return null;
      built = _buildSession(
        sessionId: sessionId,
        allStreams: fetched.streams,
        candidateStreams: matching,
        pinnedServer: true,
      );
      if (built == null) return null;
      state.preferredServer = server;
    } else {
      built = _selectSession(
        sessionId: sessionId,
        allStreams: fetched.streams,
        preferredServer: state.preferredServer,
      );
      if (built == null) throw const NoOnlineStreamsException();
    }

    state.episodeStreams = fetched;
    state.failedUrls.clear();
    state.failedServers.clear();
    appLog.log(
      'Renewed the link of online episode $fileIndex of $sessionId.',
      name: 'iris.player.online',
    );
    return built;
  }

  bool _isStillPlaying(String sessionId, _OnlineSession state, int fileIndex) =>
      identical(_sessions[sessionId], state) &&
      state.playingFileIndex == fileIndex;

  List<OnlineStream>? _freshEpisodeStreams(
    _OnlineSession session,
    int fileIndex,
  ) {
    final cached = session.episodeStreams;
    if (cached == null || cached.fileIndex != fileIndex) return null;
    if (cached.generation != _sessionGeneration(cached.provider)) {
      session.episodeStreams = null;
      return null;
    }
    if (_now().difference(cached.resolvedAt) >= _streamCacheTtl) {
      session.episodeStreams = null;
      return null;
    }
    return cached.streams;
  }

  Future<_CachedEpisodeStreams> _fetchEpisodeStreams(
    _OnlineSession session,
    int fileIndex, {
    Future<void>? cancelled,
  }) async {
    final release = await _release(session, cancelled: cancelled);
    final position = onlineEpisodeFileIndices(release).indexOf(fileIndex);
    if (position < 0) {
      throw RangeError.value(fileIndex, 'fileIndex', 'No such episode');
    }
    final generation = _sessionGeneration(release.provider);
    final streams = await unlessCancelled(
      _repository.resolveStreams(
        provider: release.provider,
        episodeId: release.episodes[position].id,
      ),
      cancelled,
    );
    if (generation != _sessionGeneration(release.provider)) {
      throw const AnimejoySessionChanged();
    }
    if (streams.isEmpty) throw const NoOnlineStreamsException();
    return (
      provider: release.provider,
      fileIndex: fileIndex,
      streams: List<OnlineStream>.unmodifiable(streams),
      resolvedAt: _now(),
      generation: generation,
    );
  }

  PlayerSession? _selectSession({
    required String sessionId,
    required List<OnlineStream> allStreams,
    required String? preferredServer,
  }) {
    if (preferredServer != null) {
      final matching = filterOnlineStreamsBySource(allStreams, preferredServer);
      if (matching.isNotEmpty) {
        return _buildSession(
          sessionId: sessionId,
          allStreams: allStreams,
          candidateStreams: matching,
          pinnedServer: true,
        );
      }
    }
    return _buildSession(
      sessionId: sessionId,
      allStreams: allStreams,
      candidateStreams: allStreams,
      pinnedServer: false,
    );
  }

  PlayerSession? _buildSession({
    required String sessionId,
    required List<OnlineStream> allStreams,
    required List<OnlineStream> candidateStreams,
    required bool pinnedServer,
  }) {
    final stream = chooseOnlineStream(
      candidateStreams,
      maxQuality: _qualityPreferences?.watching,
    );
    if (stream == null) return null;
    return PlayerSession(
      sessionId: sessionId,
      streamUrl: stream.url,
      subtitleUrl: stream.subtitleUrl,
      httpHeaders: stream.httpHeaders,
      qualities: onlineQualities(pinnedServer ? candidateStreams : allStreams),
      quality: stream.quality,
      servers: onlineStreamSources(allStreams),
      server: stream.source.isEmpty ? null : stream.source,
    );
  }

  /// No peers or pieces to count: mpv's own buffering is the whole story.
  @override
  Stream<PlayerPlaybackStats> watchPlaybackStats({required String sessionId}) {
    return const Stream.empty();
  }

  @override
  Future<void> stopPlayback({required String sessionId}) async {
    final session = _sessions[sessionId];
    if (session == null) return;
    session.playingFileIndex = null;
    session.episodeStreams = null;
    session.failedUrls.clear();
    session.failedServers.clear();
  }

  @override
  Future<void> disposePlayback({required String sessionId}) async {
    final removed = _sessions.remove(sessionId);
    if (removed != null) {
      removed.releaseLoad = null;
      removed.release = null;
      removed.playingFileIndex = null;
      removed.episodeStreams = null;
      removed.preferredServer = null;
      removed.failedUrls.clear();
      removed.failedServers.clear();
    }
  }

  _OnlineSession? _sessionFor(String sessionId) {
    final existing = _sessions[sessionId];
    if (existing != null) return existing;
    if (OnlineSourceLink.tryParse(sessionId) == null) return null;
    return _sessions[sessionId] = _OnlineSession(link: sessionId);
  }

  Future<OnlineRelease> _release(
    _OnlineSession session, {
    Future<void>? cancelled,
  }) async {
    final known = session.release;
    if (known != null) {
      if (known.generation == _sessionGeneration(known.release.provider)) {
        return known.release;
      }
      session.release = null;
    }
    final parsed = OnlineSourceLink.tryParse(session.link);
    final provider = parsed == null
        ? null
        : OnlineProvider.named(parsed.provider);
    if (parsed == null || provider == null) {
      throw ArgumentError.value(session.link, 'link');
    }
    final load = Object();
    final generation = _sessionGeneration(provider);
    session.releaseLoad = load;
    try {
      final release = await unlessCancelled(
        _repository.fetchRelease(provider: provider, id: parsed.releaseId),
        cancelled,
      );
      if (generation != _sessionGeneration(provider)) {
        throw const AnimejoySessionChanged();
      }
      if (identical(session.releaseLoad, load)) {
        session.release = (release: release, generation: generation);
      }
      return release;
    } finally {
      if (identical(session.releaseLoad, load)) session.releaseLoad = null;
    }
  }

  int? _sessionGeneration(OnlineProvider provider) =>
      provider == OnlineProvider.animejoy ? _animejoyAccount?.generation : null;
}

typedef _CachedEpisodeStreams = ({
  OnlineProvider provider,
  int fileIndex,
  List<OnlineStream> streams,
  DateTime resolvedAt,
  int? generation,
});

class _OnlineSession {
  _OnlineSession({required this.link});

  final String link;
  ({OnlineRelease release, int? generation})? release;
  Object? releaseLoad;
  int? playingFileIndex;
  _CachedEpisodeStreams? episodeStreams;
  String? preferredServer;
  final failedUrls = <String>{};
  final failedServers = <String>{};
}
