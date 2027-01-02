import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haptic_feedback/haptic_feedback.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'package:iris/app/theme/app_theme.dart';
import 'package:iris/entities/user_rate/data/mock_user_rate_repository.dart';
import 'package:iris/entities/user_rate/domain/mark_episode_watched.dart';
import 'package:iris/features/online_sources/domain/repositories/online_quality_preferences.dart';
import 'package:iris/features/player/domain/entities/anime_player_source.dart';
import 'package:iris/features/player/domain/entities/player_playback_stats.dart';
import 'package:iris/features/player/domain/entities/player_skip_segment.dart';
import 'package:iris/features/player/domain/entities/player_session.dart';
import 'package:iris/features/player/domain/entities/player_track_preferences.dart';
import 'package:iris/features/player/domain/entities/player_video_file.dart';
import 'package:iris/features/player/domain/entities/player_decoding_preferences.dart';
import 'package:iris/features/player/domain/entities/subtitle_preferences.dart';
import 'package:iris/features/player/domain/repositories/player_repository.dart';
import 'package:iris/features/player/presentation/cubit/player_decoding_preferences_cubit.dart';
import 'package:iris/features/player/presentation/cubit/episode_mark_cubit.dart';
import 'package:iris/features/player/presentation/cubit/player_subtitle_preferences_cubit.dart';
import 'package:iris/features/player/presentation/playback/media_kit_player_engine.dart';
import 'package:iris/features/player/presentation/widgets/media_kit_player_viewport_factory.dart';
import 'package:iris/features/player/presentation/widgets/episode_mark_plate.dart';
import 'package:iris/features/player/presentation/widgets/player_auto_hiding_offer.dart';
import 'package:iris/features/player/presentation/widgets/player_immersive_controls.dart';
import 'package:iris/features/player/presentation/widgets/player_viewport_factory.dart';
import 'package:iris/features/player/presentation/widgets/player_overlay_preferences.dart';
import 'package:iris/features/player/presentation/widgets/player_track_selector_sheet.dart';
import 'package:iris/features/player/presentation/widgets/player_wait_indicator.dart';
import 'package:iris/shared/widgets/pixel_icon.dart';
import 'package:iris/shared/logging/app_log.dart';
import 'package:iris/shared/widgets/segmented_choice.dart';
import 'package:iris/shared/window/picture_in_picture.dart';
import 'package:iris/shared/window/ios_picture_in_picture.dart';
import 'package:iris/shared/window/screen_brightness_control.dart';

import '../../../../helpers/fake_player_repository.dart';
import '../../../../helpers/memory_online_quality_preferences.dart';
import '../../../../helpers/record_haptics.dart';
import '../../../../helpers/test_app.dart';
import '../../../../helpers/test_window.dart';
import '../../player_test_doubles.dart';

const _availableTracks = Tracks(
  audio: [AudioTrack('1', 'Japanese', 'ja'), AudioTrack('2', 'English', 'en')],
  subtitle: [SubtitleTrack('1', 'Russian', 'ru', codec: 'ass')],
);

void main() {
  group('audio transport', () {
    _testAudioTransport('fades out before pausing and fades in after play', (
      clock,
      engine,
      player,
    ) {
      unawaited(engine.setPlaying(false));
      clock.elapse(const Duration(milliseconds: 59));
      expect(player.state.playing, isTrue);
      expect(player.audioCommands, [
        ('volume', 60),
        ('volume', 40),
        ('volume', 20),
      ]);
      clock.elapse(const Duration(milliseconds: 1));
      expect(player.audioCommands.skip(3), [
        ('volume', 0),
        ('pause', 0),
        ('volume', 80),
      ]);
      expect(player.state.playing, isFalse);
      expect(player.state.volume, 80);

      player.audioCommands.clear();
      unawaited(engine.setPlaying(true));
      clock.flushMicrotasks();
      expect(player.audioCommands, [('volume', 0), ('play', 0)]);
      clock.elapse(const Duration(milliseconds: 60));
      expect(player.audioCommands.skip(2), [
        ('volume', 20),
        ('volume', 40),
        ('volume', 60),
        ('volume', 80),
      ]);
      expect(player.state.playing, isTrue);
    });

    _testAudioTransport(
      'a new play cancels pause even with a volume write in flight',
      (clock, engine, player) {
        unawaited(engine.togglePlayPause());
        clock.elapse(const Duration(milliseconds: 45));
        final write = player.nextVolumeWrite = Completer<void>();
        clock.elapse(const Duration(milliseconds: 15));
        expect(engine.wantsToPlay, isFalse);
        expect(player.state.volume, 20);
        unawaited(engine.togglePlayPause());
        expect(engine.wantsToPlay, isTrue);
        write.complete();
        clock.elapse(const Duration(milliseconds: 60));
        expect(player.pauseCount, 0);
        expect(player.state.playing, isTrue);
        expect(player.state.volume, 80);
      },
    );

    _testAudioTransport('muted play and pause take effect without ramping', (
      clock,
      engine,
      player,
    ) {
      unawaited(engine.setUserVolume(0));
      clock.flushMicrotasks();
      player.audioCommands.clear();
      unawaited(engine.setPlaying(false));
      clock.flushMicrotasks();
      unawaited(engine.setPlaying(true));
      clock.flushMicrotasks();
      expect(player.audioCommands, [('pause', 0), ('play', 0)]);
      expect(player.state.volume, 0);
    });

    _testAudioTransport(
      'adjusting volume mid-fade applies it and honors transport',
      (clock, engine, player) {
        unawaited(engine.setPlaying(false));
        clock.elapse(const Duration(milliseconds: 15));
        unawaited(engine.setUserVolume(36));
        clock.flushMicrotasks();
        expect(player.audioCommands, [
          ('volume', 60),
          ('pause', 60),
          ('volume', 36),
        ]);
        expect(player.state.playing, isFalse);

        player.audioCommands.clear();
        unawaited(engine.setPlaying(true));
        clock.elapse(const Duration(milliseconds: 15));
        unawaited(engine.setUserVolume(0));
        clock.flushMicrotasks();
        expect(player.state.volume, 0);
        expect(player.state.playing, isTrue);
        clock.elapse(const Duration(milliseconds: 60));
        expect(player.audioCommands, [
          ('volume', 0),
          ('play', 0),
          ('volume', 9),
          ('volume', 0),
        ]);
      },
    );

    _testAudioTransport(
      'an immediate pause interrupts the fade without raising live audio',
      (clock, engine, player) {
        unawaited(engine.setPlaying(false));
        clock.elapse(const Duration(milliseconds: 15));
        unawaited(engine.setPlaying(false, fade: false));
        clock.flushMicrotasks();
        expect(player.audioCommands, [
          ('volume', 60),
          ('pause', 60),
          ('volume', 80),
        ]);
        clock.elapse(const Duration(milliseconds: 60));
        expect(player.audioCommands, hasLength(3));
      },
    );

    for (final action in ['stop', 'open', 'close']) {
      _testAudioTransport('$action restores the chosen volume during a fade', (
        clock,
        engine,
        player,
      ) {
        unawaited(engine.setPlaying(false, fade: false));
        clock.flushMicrotasks();
        unawaited(engine.setPlaying(true));
        clock.flushMicrotasks();
        expect(player.state.volume, 0);
        player.audioCommands.clear();

        unawaited(switch (action) {
          'stop' => engine.stop(),
          'open' => engine.open(_onlineSession),
          _ => engine.close(),
        });
        clock.elapse(Duration.zero);
        expect(player.state.volume, 80);
        if (action == 'open') {
          expect(player.audioCommands.last, ('open', 80));
        }
        final commandCount = player.audioCommands.length;
        clock.elapse(const Duration(milliseconds: 60));
        expect(player.audioCommands, hasLength(commandCount));
      });
    }
  });

  testWidgets('retains track snapshots at EOF until the file changes', (
    tester,
  ) async {
    final platform = _FakePlatformPlayer(
      configuration: const PlayerConfiguration(),
      initialTracks: const Tracks(),
    );
    late MediaKitPlayerEngine engine;
    await tester.pumpWidget(
      _wrapViewport(
        platformPlayer: platform,
        onEngine: (value) => engine = value,
      ),
    );
    await tester.pump();
    const selected = Track(
      audio: AudioTrack('2', 'English', 'en'),
      subtitle: SubtitleTrack('1', 'Russian', 'ru', codec: 'ass'),
    );
    platform
      ..emitTracks(_availableTracks)
      ..emitTrack(selected);
    await _deliverPlayerEvent(tester);

    // This is the sequence sent by native media_kit on EOF with keep-open.
    platform
      ..emitCompleted()
      ..emitTracks(const Tracks())
      ..emitTrack(const Track());
    await _deliverPlayerEvent(tester);
    expect(engine.completed.value, isTrue);
    expect(engine.availableTracks.value, _availableTracks);
    expect(engine.selectedTrack.value, selected);
    expect(engine.selectedTrack.value.subtitle.codec, 'ass');
    expect(find.byKey(const Key('player_tracks_button')), findsOneWidget);

    platform.emitTrack(Track(subtitle: SubtitleTrack.no()));
    await _deliverPlayerEvent(tester);
    expect(engine.selectedTrack.value.subtitle.id, 'no');
    platform.emitTrack(const Track());
    await _deliverPlayerEvent(tester);
    expect(engine.selectedTrack.value, const Track());
    platform.emitTracks(const Tracks());
    await _deliverPlayerEvent(tester);
    expect(engine.availableTracks.value, const Tracks());
    expect(find.byKey(const Key('player_tracks_button')), findsNothing);

    const changed = Tracks(subtitle: [SubtitleTrack('7', 'English', 'en')]);
    platform.emitTracks(changed);
    await _deliverPlayerEvent(tester);
    expect(engine.availableTracks.value, changed);
    platform
      ..emitTracks(_availableTracks)
      ..emitTrack(selected);
    await _deliverPlayerEvent(tester);

    await engine.seek(const Duration(minutes: 2));
    platform.emitCompleted(false);
    await _deliverPlayerEvent(tester);
    expect(engine.completed.value, isFalse);
    expect(engine.availableTracks.value, _availableTracks);
    expect(engine.selectedTrack.value, selected);

    final opening = engine.open(
      const PlayerSession(
        sessionId: '42',
        streamUrl: 'https://video.example/next.mp4',
      ),
    );
    expect(engine.availableTracks.value, const Tracks());
    expect(engine.selectedTrack.value, const Track());
    await tester.pump();
    await opening;
    platform
      ..emitTracks(_availableTracks)
      ..emitTrack(selected);
    await _deliverPlayerEvent(tester);
    await tester.runAsync(engine.stop);
    expect(engine.availableTracks.value, const Tracks());
    expect(engine.selectedTrack.value, const Track());
    platform.emitTrack(selected);
    await _deliverPlayerEvent(tester);
    expect(engine.selectedTrack.value, const Track());
  });

  testWidgets('forwards session HTTP headers to media_kit Media', (
    tester,
  ) async {
    final platform = _FakePlatformPlayer(
      configuration: const PlayerConfiguration(),
    );
    late MediaKitPlayerEngine engine;
    await tester.pumpWidget(
      _wrapViewport(
        platformPlayer: platform,
        onEngine: (value) => engine = value,
        session: const PlayerSession(
          sessionId: '42',
          streamUrl: 'https://cdn.example.test/1080.mpd',
          httpHeaders: {'Referer': 'https://player.aksor.tv/'},
        ),
      ),
    );
    await tester.pump();
    final withHeaders = platform.lastOpened as Media;
    expect(withHeaders.uri, 'https://cdn.example.test/1080.mpd');
    expect(withHeaders.httpHeaders, const {
      'Referer': 'https://player.aksor.tv/',
    });

    final opening = engine.open(
      const PlayerSession(
        sessionId: '42',
        streamUrl: 'https://cdn.example.test/plain.m3u8',
      ),
    );
    await tester.pump();
    await opening;
    final plain = platform.lastOpened as Media;
    expect(plain.uri, 'https://cdn.example.test/plain.m3u8');
    expect(plain.httpHeaders, isNull);
  });

  testWidgets(
    'keeps available and selected track metadata updates with unchanged ids',
    (tester) async {
      setTestWindowSize(tester, TestWindowSizes.landscape);
      final platform = _FakePlatformPlayer(
        configuration: const PlayerConfiguration(),
        initialTracks: const Tracks(),
      );
      late MediaKitPlayerEngine engine;
      await tester.pumpWidget(
        _wrapViewport(
          platformPlayer: platform,
          onEngine: (value) => engine = value,
        ),
      );
      await tester.pump();
      const before = Tracks(subtitle: [SubtitleTrack('1', 'Old', 'en')]);
      const after = Tracks(
        subtitle: [
          SubtitleTrack('1', 'Russian PGS', 'ru', codec: 'hdmv_pgs_subtitle'),
        ],
      );
      platform.emitTracks(before);
      await _deliverPlayerEvent(tester);
      await tester.tap(find.byKey(const Key('player_settings_button')));
      await tester.pumpAndSettle();
      expect(find.text('Subtitle appearance'), findsOneWidget);
      platform.emitTracks(after);
      await _deliverPlayerEvent(tester);
      final retained = engine.availableTracks.value.subtitle.single;
      expect(platform.state.tracks.subtitle.single.codec, 'hdmv_pgs_subtitle');
      expect(retained.codec, 'hdmv_pgs_subtitle');
      expect(retained.title, 'Russian PGS');
      expect(retained.language, 'ru');
      expect(find.text('Subtitle appearance'), findsNothing);
      platform.emitTrack(
        const Track(subtitle: SubtitleTrack('1', 'Old', 'en')),
      );
      await _deliverPlayerEvent(tester);
      platform.emitTrack(
        const Track(
          subtitle: SubtitleTrack(
            '1',
            'Russian PGS',
            'ru',
            codec: 'hdmv_pgs_subtitle',
          ),
        ),
      );
      await _deliverPlayerEvent(tester);
      final selected = engine.selectedTrack.value.subtitle;
      expect(selected.codec, 'hdmv_pgs_subtitle');
      expect(selected.title, 'Russian PGS');
      expect(selected.language, 'ru');
    },
  );

  testWidgets('shows the tracks button only when real track choices arrive', (
    tester,
  ) async {
    final firstFrameCompleter = Completer<void>();
    final platformPlayer = _FakePlatformPlayer(
      configuration: const PlayerConfiguration(),
      initialTracks: const Tracks(),
    );
    await tester.pumpWidget(
      _wrapViewport(
        platformPlayer: platformPlayer,
        firstFrameFuture: firstFrameCompleter.future,
      ),
    );
    await tester.pump();

    expect(find.byKey(const Key('player_tracks_button')), findsNothing);

    firstFrameCompleter.complete();
    await tester.pump();
    expect(find.byKey(const Key('player_tracks_button')), findsNothing);

    platformPlayer.emitTracks(
      const Tracks(
        audio: [
          AudioTrack('auto', null, null),
          AudioTrack('no', null, null),
          AudioTrack('1', 'Japanese', 'ja'),
        ],
      ),
    );
    await _deliverPlayerEvent(tester);
    expect(find.byKey(const Key('player_tracks_button')), findsNothing);

    platformPlayer.emitTracks(
      const Tracks(
        subtitle: [SubtitleTrack('1', 'Russian', 'ru', codec: 'webvtt')],
      ),
    );
    await _deliverPlayerEvent(tester);
    expect(find.byKey(const Key('player_tracks_button')), findsOneWidget);

    platformPlayer.emitTracks(const Tracks());
    await _deliverPlayerEvent(tester);
    expect(find.byKey(const Key('player_tracks_button')), findsNothing);

    platformPlayer.emitTracks(
      const Tracks(
        audio: [
          AudioTrack('1', 'Japanese', 'ja'),
          AudioTrack('2', 'English', 'en'),
        ],
      ),
    );
    await _deliverPlayerEvent(tester);
    expect(find.byKey(const Key('player_tracks_button')), findsOneWidget);
  });

  testWidgets(
    'updates open settings when subtitles arrive, change or disappear',
    (tester) async {
      setTestWindowSize(tester, TestWindowSizes.landscape);
      final platformPlayer = _FakePlatformPlayer(
        configuration: const PlayerConfiguration(),
        initialTracks: const Tracks(),
      );
      await tester.pumpWidget(_wrapViewport(platformPlayer: platformPlayer));
      await tester.pump();
      await tester.tap(find.byKey(const Key('player_settings_button')));
      await tester.pumpAndSettle();

      expect(find.text('Subtitle appearance'), findsNothing);
      expect(find.text('Playback speed'), findsOneWidget);
      platformPlayer.emitTracks(
        const Tracks(
          subtitle: [
            SubtitleTrack('1', 'Russian', 'ru', codec: 'ass'),
            SubtitleTrack('2', 'English', 'en', codec: 'hdmv_pgs_subtitle'),
          ],
        ),
      );
      await _deliverPlayerEvent(tester);
      expect(find.text('Subtitle appearance'), findsOneWidget);

      platformPlayer.emitTrack(
        const Track(subtitle: SubtitleTrack('2', 'English', 'en')),
      );
      await _deliverPlayerEvent(tester);
      expect(find.text('Subtitle appearance'), findsNothing);

      platformPlayer.emitTrack(Track(subtitle: SubtitleTrack.no()));
      await _deliverPlayerEvent(tester);
      expect(find.text('Subtitle appearance'), findsOneWidget);

      platformPlayer.emitTracks(const Tracks());
      await _deliverPlayerEvent(tester);
      expect(find.text('Subtitle appearance'), findsNothing);
      expect(find.text('Playback speed'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('updates open track sections after external subtitles attach', (
    tester,
  ) async {
    setTestWindowSize(tester, TestWindowSizes.landscape);
    final platformPlayer = _FakePlatformPlayer(
      configuration: const PlayerConfiguration(),
      initialTracks: const Tracks(
        audio: [
          AudioTrack('1', 'Japanese', 'ja'),
          AudioTrack('2', 'English', 'en'),
        ],
      ),
    );
    await tester.pumpWidget(_wrapViewport(platformPlayer: platformPlayer));
    await tester.pump();
    await tester.tap(find.byKey(const Key('player_tracks_button')));
    await tester.pumpAndSettle();
    expect(find.text('Audio'), findsOneWidget);
    expect(find.text('Subtitles'), findsNothing);

    platformPlayer.emitTracks(
      Tracks(
        audio: const [AudioTrack('1', 'Japanese', 'ja')],
        subtitle: [
          SubtitleTrack.uri(
            'https://example.test/episode.vtt',
            title: 'Russian',
          ),
        ],
      ),
    );
    await _deliverPlayerEvent(tester);
    expect(find.text('Audio'), findsNothing);
    expect(find.text('Subtitles'), findsOneWidget);
    expect(find.text('Russian'), findsOneWidget);
    await tester.tap(find.text('Off'));
    await tester.pumpAndSettle();
    expect(platformPlayer.subtitles.single.id, 'no');
    expect(find.byType(PlayerTrackSelectorSheet), findsOneWidget);
  });

  testWidgets('selects audio and subtitles in the same open panel', (
    tester,
  ) async {
    setTestWindowSize(tester, TestWindowSizes.landscape);
    final platformPlayer = _FakePlatformPlayer(
      configuration: const PlayerConfiguration(),
    );
    await tester.pumpWidget(_wrapViewport(platformPlayer: platformPlayer));
    await tester.pump();
    await tester.tap(find.byKey(const Key('player_tracks_button')));
    await tester.pumpAndSettle();

    ListTile trackRow(String label) => tester.widget(
      find.ancestor(of: find.text(label), matching: find.byType(ListTile)),
    );

    expect(trackRow('English').selected, isFalse);
    await tester.tap(find.text('English'));
    await _deliverPlayerEvent(tester);
    expect(platformPlayer.state.track.audio, _availableTracks.audio.last);
    expect(trackRow('English').selected, isTrue);

    expect(trackRow('Russian').selected, isFalse);
    await tester.tap(find.text('Russian'));
    await _deliverPlayerEvent(tester);
    expect(platformPlayer.subtitles.single, _availableTracks.subtitle.single);
    expect(trackRow('Russian').selected, isTrue);
    expect(trackRow('English').selected, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(PlayerTrackSelectorSheet), findsNothing);
  });

  testWidgets(
    'settings change video fit and lift subtitles in the same player',
    (tester) async {
      setTestWindowSize(tester, const Size(1280, 600));
      late _FakePlatformPlayer platformPlayer;
      var playersCreated = 0;
      await tester.pumpWidget(
        _wrapViewport(
          playerBuilder: (configuration) {
            playersCreated++;
            platformPlayer = _FakePlatformPlayer(configuration: configuration);
            return Player(platformPlayer: platformPlayer);
          },
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('player_settings_button')));
      await tester.pumpAndSettle();
      expect(find.text('Video fit'), findsOneWidget);
      expect(_videoZoom(tester), 1);
      final subtitlePosition = int.parse(
        platformPlayer.nativeProperties['sub-pos']!,
      );

      await tester.tap(find.text('Fill screen'));
      await tester.pumpAndSettle();
      expect(_videoZoom(tester), moreOrLessEquals(1.2));
      expect(
        int.parse(platformPlayer.nativeProperties['sub-pos']!),
        lessThan(subtitlePosition),
      );

      await tester.tap(find.text('Fit to screen'));
      await tester.pumpAndSettle();
      expect(_videoZoom(tester), 1);
      expect(platformPlayer.nativeProperties['sub-pos'], '$subtitlePosition');
      expect(platformPlayer.openCount, 1);
      expect(playersCreated, 1);
    },
  );

  testWidgets(
    'keeps viewport in local buffering state until the first frame is rendered',
    (tester) async {
      final firstFrameCompleter = Completer<void>();
      final platformPlayer = _FakePlatformPlayer(
        configuration: const PlayerConfiguration(),
      );

      await tester.pumpWidget(
        _wrapViewport(
          platformPlayer: platformPlayer,
          firstFrameFuture: firstFrameCompleter.future,
        ),
      );
      await tester.pump();

      expect(find.text('Buffering'), findsAtLeastNWidgets(1));
      expect(find.byKey(const Key('player_video_surface')), findsOneWidget);
      expect(find.byType(BlockRunner), findsOneWidget);

      firstFrameCompleter.complete();
      await tester.pump();

      expect(find.text('Buffering'), findsNothing);
    },
  );

  testWidgets('becomes ready from the duration and a real video track, '
      'and keeps buffering on screen until the first frame', (tester) async {
    final firstFrameCompleter = Completer<void>();
    final platformPlayer = _FakePlatformPlayer(
      configuration: const PlayerConfiguration(),
    );
    late MediaKitPlayerEngine engine;

    await tester.pumpWidget(
      _wrapViewport(
        platformPlayer: platformPlayer,
        firstFrameFuture: firstFrameCompleter.future,
        onEngine: (value) => engine = value,
      ),
    );
    await tester.pump();

    platformPlayer.emitDuration(const Duration(minutes: 107));
    platformPlayer.emitTracks(
      const Tracks(
        video: [
          VideoTrack('auto', null, null),
          VideoTrack('no', null, null),
          VideoTrack('1', 'Main Video', 'jpn'),
        ],
      ),
    );
    await tester.pump();

    expect(engine.phase.value, PlayerEnginePhase.ready);
    // As on desktop: a black frame alone would hide that the stream waits.
    expect(find.text('Buffering'), findsOneWidget);
    expect(find.byKey(const Key('player_startup_label')), findsOneWidget);

    firstFrameCompleter.complete();
    await tester.pump();
    await tester.pump();

    expect(find.text('Buffering'), findsNothing);
  });

  testWidgets('a hiccup mpv gets over is not shown as an error', (
    tester,
  ) async {
    final firstFrameCompleter = Completer<void>();
    final platformPlayer = _FakePlatformPlayer(
      configuration: const PlayerConfiguration(),
    );

    await tester.pumpWidget(
      _wrapViewport(
        platformPlayer: platformPlayer,
        firstFrameFuture: firstFrameCompleter.future,
      ),
    );
    await tester.pump();

    // A segment that did not load; mpv still has the file.
    platformPlayer.emitError('tcp: ffurl_read returned 0xffffff99');
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Unable to start playback.'), findsNothing);

    firstFrameCompleter.complete();
    await tester.pump();
    expect(find.text('Unable to start playback.'), findsNothing);
    expect(platformPlayer.pauseCount, 0);
  });

  testWidgets('an error that ends the file is shown, with nothing behind it', (
    tester,
  ) async {
    final platformPlayer = _FakePlatformPlayer(
      configuration: const PlayerConfiguration(),
    );

    await tester.pumpWidget(
      _wrapViewport(
        platformPlayer: platformPlayer,
        firstFrameFuture: Completer<void>().future,
      ),
    );
    await tester.pump();

    platformPlayer
      ..emitError('Failed to recognize file format.')
      ..nativeProperties['idle-active'] = 'yes';
    await tester.pump(const Duration(seconds: 3));

    expect(find.text('Couldn’t recognize the video stream.'), findsOneWidget);
    expect(platformPlayer.pauseCount, 1);
  });

  testWidgets('retry after a failure goes on from where it stopped', (
    tester,
  ) async {
    final platformPlayer = await _failMidStream(tester);
    expect(
      find.text(
        'Couldn’t connect to the video server. Check your network or VPN.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Try again'));
    await tester.pump();

    expect(platformPlayer.openCount, 2);
    expect(
      (platformPlayer.lastOpened! as Media).start,
      const Duration(minutes: 2),
    );
  });

  testWidgets('a file that played and is dropped reopens where it was on a '
      'renewed link', (tester) async {
    final repository = StubPlayerRepository()
      ..renewals = (session) async =>
          const PlayerSession(sessionId: '42', streamUrl: _renewedUrl);
    final platformPlayer = await _failMidStream(tester, repository: repository);

    expect(repository.renewedSessions, [_session]);
    expect(platformPlayer.openCount, 2);
    final reopened = platformPlayer.lastOpened! as Media;
    expect(reopened.uri, _renewedUrl);
    expect(reopened.start, const Duration(minutes: 2));
    expect(
      find.text(
        'Couldn’t connect to the video server. Check your network or VPN.',
      ),
      findsNothing,
    );
  });

  testWidgets('a dropped file whose link is not renewed shows the failure', (
    tester,
  ) async {
    final repository = StubPlayerRepository()
      ..renewals = (session) async => throw StateError('no streams');
    final platformPlayer = await _failMidStream(tester, repository: repository);

    expect(repository.renewedSessions, hasLength(1));
    expect(platformPlayer.openCount, 1);
    expect(
      find.text(
        'Couldn’t connect to the video server. Check your network or VPN.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a file that never played is not renewed on its own', (
    tester,
  ) async {
    final repository = StubPlayerRepository()
      ..renewals = (session) async =>
          const PlayerSession(sessionId: '42', streamUrl: _renewedUrl);
    final platformPlayer = _FakePlatformPlayer(
      configuration: const PlayerConfiguration(),
    );
    await tester.pumpWidget(
      _wrapViewport(
        platformPlayer: platformPlayer,
        repository: repository,
        firstFrameFuture: Completer<void>().future,
      ),
    );
    await tester.pump();

    platformPlayer
      ..emitError('HTTP error 403 Forbidden')
      ..emitError('Failed to open https://video.example/1.m3u8')
      ..nativeProperties['idle-active'] = 'yes';
    await tester.pump(const Duration(seconds: 3));

    expect(repository.renewedSessions, isEmpty);
    expect(
      find.text('The video server refused access. Try another server or VPN.'),
      findsOneWidget,
    );

    // Retry, though, asks for a fresh link.
    await tester.tap(find.text('Try again'));
    await tester.pump();
    expect(repository.renewedSessions, [_session]);
    expect((platformPlayer.lastOpened! as Media).uri, _renewedUrl);
  });

  testWidgets('a dropped file is renewed only a few times', (tester) async {
    var renewals = 0;
    final repository = StubPlayerRepository()
      ..renewals = (session) async => PlayerSession(
        sessionId: '42',
        streamUrl: '$_renewedUrl?${++renewals}',
      );
    final platformPlayer = await _failMidStream(tester, repository: repository);
    for (var drop = 0; drop < 3; drop++) {
      platformPlayer
        ..emitError('HTTP error 403 Forbidden')
        ..nativeProperties['idle-active'] = 'yes';
      await tester.pump(const Duration(seconds: 3));
    }

    expect(renewals, 3);
    expect(
      find.text('The video server refused access. Try another server or VPN.'),
      findsOneWidget,
    );
  });

  testWidgets('an online episode offers its qualities in the settings and '
      'reopens where it was in the one chosen', (tester) async {
    final preferences = MemoryOnlineQualityPreferences();
    final repository = StubPlayerRepository()
      ..renewals = (session) async => PlayerSession(
        sessionId: session.sessionId,
        streamUrl: 'https://video.example/${preferences.watching}.m3u8',
        qualities: const [1080, 720],
        quality: preferences.watching,
      );
    final platformPlayer = _FakePlatformPlayer(
      configuration: const PlayerConfiguration(),
    );
    await tester.pumpWidget(
      _wrapViewport(
        platformPlayer: platformPlayer,
        repository: repository,
        onlineQuality: preferences,
        session: _onlineSession,
      ),
    );
    await tester.pump();
    platformPlayer.emitPosition(const Duration(minutes: 3));
    await _deliverPlayerEvent(tester);

    await tester.tap(find.byKey(const Key('player_settings_button')));
    await tester.pumpAndSettle();
    expect(find.text('Quality'), findsOneWidget);
    final qualityChoice = find.byKey(const Key('player_quality_choice'));
    for (final label in ['Auto', '1080p', '720p']) {
      expect(
        find.descendant(of: qualityChoice, matching: find.text(label)),
        findsOneWidget,
        reason: label,
      );
    }
    expect(
      tester
          .widget<SegmentedChoice<int?>>(
            find.byKey(const Key('player_quality_choice')),
          )
          .selected,
      isNull,
    );

    await tester.tap(find.text('720p'));
    await tester.pump();

    expect(preferences.watching, 720);
    expect(repository.renewedSessions, [_onlineSession]);
    expect(platformPlayer.openCount, 2);
    final reopened = platformPlayer.lastOpened! as Media;
    expect(reopened.uri, 'https://video.example/720.m3u8');
    expect(reopened.start, const Duration(minutes: 3));
    expect(
      tester
          .widget<SegmentedChoice<int?>>(
            find.byKey(const Key('player_quality_choice')),
          )
          .selected,
      720,
    );
  });

  testWidgets('returning to the playing quality supersedes a pending choice', (
    tester,
  ) async {
    final preferences = MemoryOnlineQualityPreferences(watching: 1080);
    final renewed = Completer<PlayerSession?>();
    final repository = StubPlayerRepository()..renewals = (_) => renewed.future;
    final platformPlayer = _FakePlatformPlayer(
      configuration: const PlayerConfiguration(),
    );
    await tester.pumpWidget(
      _wrapViewport(
        platformPlayer: platformPlayer,
        repository: repository,
        onlineQuality: preferences,
        session: _onlineSession,
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('player_settings_button')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('720p'));
    await tester.pump();
    expect(repository.renewedSessions, [_onlineSession]);
    await tester.tap(find.text('1080p'));
    await tester.pump();
    renewed.complete(
      const PlayerSession(
        sessionId: 'online:anilibria/9542',
        streamUrl: 'https://video.example/720.m3u8',
        qualities: [1080, 720],
        quality: 720,
      ),
    );
    await tester.pump();

    expect(preferences.watching, 1080);
    expect(platformPlayer.openCount, 1);
    expect((platformPlayer.lastOpened! as Media).uri, _onlineSession.streamUrl);
  });

  for (final renewBeforeRecreation in [true, false]) {
    testWidgets(
      'applies quality when renewal finishes ${renewBeforeRecreation ? 'before' : 'after'} recreation',
      (tester) async {
        final preferences = MemoryOnlineQualityPreferences(watching: 1080);
        final renewed = Completer<PlayerSession?>();
        final disposeGate = Completer<void>();
        addTearDown(() {
          if (!disposeGate.isCompleted) disposeGate.complete();
        });
        final repository = StubPlayerRepository()
          ..renewals = (_) => renewed.future;
        final decoding = PlayerDecodingPreferencesCubit(
          repository: MemoryDecodingPreferencesRepository(),
        );
        final players = <_FakePlatformPlayer>[];
        late MediaKitPlayerEngine engine;
        await tester.pumpWidget(
          _wrapViewport(
            decodingCubit: decoding,
            repository: repository,
            onlineQuality: preferences,
            session: _onlineSession,
            onEngine: (value) => engine = value,
            playerBuilder: (configuration) {
              final player = players.isEmpty
                  ? _DelayedDisposePlatformPlayer(
                      configuration: configuration,
                      gate: disposeGate.future,
                    )
                  : _FakePlatformPlayer(configuration: configuration);
              players.add(player);
              return Player(platformPlayer: player);
            },
          ),
        );
        await tester.pump();
        players.first.emitPosition(const Duration(minutes: 3));
        await _deliverPlayerEvent(tester);
        final recreationDone = Completer<void>();
        final firstPlayer = players.first as _DelayedDisposePlatformPlayer;
        engine.addListener(() {
          if (firstPlayer.disposing &&
              !engine.reconfiguring &&
              !recreationDone.isCompleted) {
            recreationDone.complete();
          }
        });

        final choice = engine.chooseQuality(720);
        await tester.pump();
        expect(repository.renewedSessions, [_onlineSession]);
        await decoding.setHwdecMode(PlayerHwdecModePreset.softwareOnly);
        await _deliverPlayerEvent(tester);
        await _waitForPlayer(tester, firstPlayer.disposeStarted.future);
        if (renewBeforeRecreation) {
          renewed.complete(_online720Session);
          await tester.pump();
        }
        disposeGate.complete();
        await tester.pump();
        await _waitForPlayer(tester, recreationDone.future);
        await tester.pump();
        expect(players, hasLength(2));
        if (!renewBeforeRecreation) {
          expect(
            (players.last.lastOpened! as Media).uri,
            _onlineSession.streamUrl,
          );
          renewed.complete(_online720Session);
          await _deliverPlayerEvent(tester);
        }
        await _waitForPlayer(tester, choice);
        await tester.pump();
        final opened = players.last.lastOpened! as Media;
        expect(opened.uri, _online720Session.streamUrl);
        expect(opened.start, const Duration(minutes: 3));
        expect(engine.quality.value?.selected, 720);
        await engine.chooseQuality(720);
        expect(repository.renewedSessions, hasLength(1));
      },
    );
  }

  testWidgets('the last quality choice wins during player recreation', (
    tester,
  ) async {
    final preferences = MemoryOnlineQualityPreferences(watching: 1080);
    final first = Completer<PlayerSession?>();
    final last = Completer<PlayerSession?>();
    final renewals = [first, last];
    final repository = StubPlayerRepository()
      ..renewals = (_) => renewals.removeAt(0).future;
    final disposeGate = Completer<void>();
    addTearDown(() {
      if (!disposeGate.isCompleted) disposeGate.complete();
    });
    final decoding = PlayerDecodingPreferencesCubit(
      repository: MemoryDecodingPreferencesRepository(),
    );
    final players = <_FakePlatformPlayer>[];
    late MediaKitPlayerEngine engine;
    const session = PlayerSession(
      sessionId: 'online:anilibria/9542',
      streamUrl: 'https://video.example/1080.m3u8',
      qualities: [1080, 720, 480],
      quality: 1080,
    );
    await tester.pumpWidget(
      _wrapViewport(
        decodingCubit: decoding,
        repository: repository,
        onlineQuality: preferences,
        session: session,
        onEngine: (value) => engine = value,
        playerBuilder: (configuration) {
          final player = players.isEmpty
              ? _DelayedDisposePlatformPlayer(
                  configuration: configuration,
                  gate: disposeGate.future,
                )
              : _FakePlatformPlayer(configuration: configuration);
          players.add(player);
          return Player(platformPlayer: player);
        },
      ),
    );
    await tester.pump();
    await decoding.setHwdecMode(PlayerHwdecModePreset.softwareOnly);
    await _deliverPlayerEvent(tester);
    await _waitForPlayer(
      tester,
      (players.first as _DelayedDisposePlatformPlayer).disposeStarted.future,
    );
    final choice720 = engine.chooseQuality(720);
    await tester.pump();
    final choice480 = engine.chooseQuality(480);
    await tester.pump();
    last.complete(
      const PlayerSession(
        sessionId: 'online:anilibria/9542',
        streamUrl: 'https://video.example/480.m3u8',
        qualities: [1080, 720, 480],
        quality: 480,
      ),
    );
    first.complete(_online720Session);
    await tester.pump();
    disposeGate.complete();
    await tester.pump();
    await _waitForPlayer(tester, Future.wait([choice720, choice480]));
    await tester.pump();
    expect(
      (players.last.lastOpened! as Media).uri,
      'https://video.example/480.m3u8',
    );
    expect(engine.quality.value?.selected, 480);
    expect(preferences.watching, 480);
  });

  testWidgets('toggles deband live without recreating the player', (
    tester,
  ) async {
    final decoding = PlayerDecodingPreferencesCubit(
      repository: MemoryDecodingPreferencesRepository(),
    );
    final players = <_FakePlatformPlayer>[];
    late MediaKitPlayerEngine engine;

    await tester.pumpWidget(
      _wrapViewport(
        decodingCubit: decoding,
        onEngine: (value) => engine = value,
        playerBuilder: (configuration) {
          final player = _FakePlatformPlayer(configuration: configuration)
            ..nativeProperties['hwdec-current'] = 'mediacodec-copy'
            ..nativeProperties['current-vo'] = 'gpu';
          players.add(player);
          return Player(platformPlayer: player);
        },
      ),
    );
    await tester.pump();
    await _deliverPlayerEvent(tester);

    expect(players, hasLength(1));
    expect(players.single.nativeProperties['deband'], 'no');
    expect(engine.diagnostics.value?.deband, isNull);

    await decoding.setDebandEnabled(true);
    await _deliverPlayerEvent(tester);
    expect(players, hasLength(1), reason: 'deband switches without restart');
    expect(players.single.nativeProperties['deband'], 'yes');
    expect(players.single.nativeProperties['deband-iterations'], '1');
    expect(players.single.nativeProperties['deband-threshold'], '48');
    expect(players.single.nativeProperties['deband-grain'], '16');
    expect(engine.diagnostics.value?.deband, 'yes');

    await decoding.setDebandEnabled(false);
    await _deliverPlayerEvent(tester);
    expect(players, hasLength(1));
    expect(players.single.nativeProperties['deband'], 'no');
    expect(engine.diagnostics.value?.deband, isNull);
  });

  testWidgets(
    'a new episode cancels an old quality response during recreation',
    (tester) async {
      final renewed = Completer<PlayerSession?>();
      final repository = StubPlayerRepository()
        ..renewals = (_) => renewed.future;
      final disposeGate = Completer<void>();
      addTearDown(() {
        if (!disposeGate.isCompleted) disposeGate.complete();
      });
      final decoding = PlayerDecodingPreferencesCubit(
        repository: MemoryDecodingPreferencesRepository(),
      );
      final players = <_FakePlatformPlayer>[];
      late MediaKitPlayerEngine engine;
      await tester.pumpWidget(
        _wrapViewport(
          decodingCubit: decoding,
          repository: repository,
          onlineQuality: MemoryOnlineQualityPreferences(watching: 1080),
          session: _onlineSession,
          onEngine: (value) => engine = value,
          playerBuilder: (configuration) {
            final player = players.isEmpty
                ? _DelayedDisposePlatformPlayer(
                    configuration: configuration,
                    gate: disposeGate.future,
                  )
                : _FakePlatformPlayer(configuration: configuration);
            players.add(player);
            return Player(platformPlayer: player);
          },
        ),
      );
      await tester.pump();
      final choice = engine.chooseQuality(720);
      await tester.pump();
      await decoding.setHwdecMode(PlayerHwdecModePreset.softwareOnly);
      await _deliverPlayerEvent(tester);
      await _waitForPlayer(
        tester,
        (players.first as _DelayedDisposePlatformPlayer).disposeStarted.future,
      );
      const next = PlayerSession(
        sessionId: 'same-release',
        streamUrl: 'https://video.example/next.mp4',
      );
      final nextOpen = engine.open(next);
      renewed.complete(_online720Session);
      await tester.pump();
      disposeGate.complete();
      await tester.pump();
      await _waitForPlayer(tester, Future.wait([choice, nextOpen]));
      await tester.pump();
      expect(players.last.openCount, 1);
      expect((players.last.lastOpened! as Media).uri, next.streamUrl);
      expect(engine.quality.value, isNull);
    },
  );

  testWidgets('stopping cancels a quality response during recreation', (
    tester,
  ) async {
    final renewed = Completer<PlayerSession?>();
    final repository = StubPlayerRepository()..renewals = (_) => renewed.future;
    final disposeGate = Completer<void>();
    addTearDown(() {
      if (!disposeGate.isCompleted) disposeGate.complete();
    });
    final decoding = PlayerDecodingPreferencesCubit(
      repository: MemoryDecodingPreferencesRepository(),
    );
    final players = <_FakePlatformPlayer>[];
    late MediaKitPlayerEngine engine;
    await tester.pumpWidget(
      _wrapViewport(
        decodingCubit: decoding,
        repository: repository,
        onlineQuality: MemoryOnlineQualityPreferences(watching: 1080),
        session: _onlineSession,
        onEngine: (value) => engine = value,
        playerBuilder: (configuration) {
          final player = players.isEmpty
              ? _DelayedDisposePlatformPlayer(
                  configuration: configuration,
                  gate: disposeGate.future,
                )
              : _FakePlatformPlayer(configuration: configuration);
          players.add(player);
          return Player(platformPlayer: player);
        },
      ),
    );
    await tester.pump();
    final choice = engine.chooseQuality(720);
    await tester.pump();
    await decoding.setHwdecMode(PlayerHwdecModePreset.softwareOnly);
    await _deliverPlayerEvent(tester);
    await _waitForPlayer(
      tester,
      (players.first as _DelayedDisposePlatformPlayer).disposeStarted.future,
    );
    final stopped = engine.stop();
    renewed.complete(_online720Session);
    await tester.pump();
    disposeGate.complete();
    await tester.pump();
    await _waitForPlayer(tester, Future.wait([choice, stopped]));
    await tester.pump();
    expect(players.last.openCount, 0);
    expect(engine.quality.value, isNull);
    expect(engine.availableTracks.value, const Tracks());
    expect(engine.selectedTrack.value, const Track());
  });

  for (final retry in [true, false]) {
    testWidgets(
      '${retry ? 'retry' : 'automatic recovery'} applies its renewed link after recreation',
      (tester) async {
        final renewed = Completer<PlayerSession?>();
        final repository = StubPlayerRepository()
          ..renewals = (_) => renewed.future;
        final disposeGate = Completer<void>();
        addTearDown(() {
          if (!disposeGate.isCompleted) disposeGate.complete();
        });
        final decoding = PlayerDecodingPreferencesCubit(
          repository: MemoryDecodingPreferencesRepository(),
        );
        final players = <_FakePlatformPlayer>[];
        final renewedOpened = Completer<void>();
        late MediaKitPlayerEngine engine;
        await tester.pumpWidget(
          _wrapViewport(
            decodingCubit: decoding,
            repository: repository,
            session: _onlineSession,
            onEngine: (value) => engine = value,
            playerBuilder: (configuration) {
              final player = players.isEmpty
                  ? _DelayedDisposePlatformPlayer(
                      configuration: configuration,
                      gate: disposeGate.future,
                    )
                  : (_FakePlatformPlayer(configuration: configuration)
                      ..onOpen = (playable) {
                        if ((playable as Media).uri ==
                                _online720Session.streamUrl &&
                            !renewedOpened.isCompleted) {
                          renewedOpened.complete();
                        }
                      });
              players.add(player);
              return Player(platformPlayer: player);
            },
          ),
        );
        await tester.pump();
        players.first.emitPosition(const Duration(minutes: 2));
        await _deliverPlayerEvent(tester);
        if (retry) {
          unawaited(engine.retry());
          await tester.pump();
        } else {
          players.first
            ..emitError('tcp: Connection reset by peer')
            ..nativeProperties['idle-active'] = 'yes';
          await tester.pump(const Duration(seconds: 3));
        }
        expect(repository.renewedSessions, [_onlineSession]);
        final firstPlayer = players.first as _DelayedDisposePlatformPlayer;
        await decoding.setHwdecMode(PlayerHwdecModePreset.softwareOnly);
        await _deliverPlayerEvent(tester);
        await _waitForPlayer(tester, firstPlayer.disposeStarted.future);
        renewed.complete(_online720Session);
        await tester.pump();
        disposeGate.complete();
        await tester.pump();
        await _waitForPlayer(tester, renewedOpened.future);
        await tester.pump();
        expect(
          (players.last.lastOpened! as Media).uri,
          _online720Session.streamUrl,
        );
      },
    );
  }

  testWidgets('retry still renews after choosing the playing quality', (
    tester,
  ) async {
    final renewed = Completer<PlayerSession?>();
    final repository = StubPlayerRepository()..renewals = (_) => renewed.future;
    final platform = _FakePlatformPlayer(
      configuration: const PlayerConfiguration(),
    );
    late MediaKitPlayerEngine engine;
    await tester.pumpWidget(
      _wrapViewport(
        platformPlayer: platform,
        repository: repository,
        onlineQuality: MemoryOnlineQualityPreferences(watching: 1080),
        session: _onlineSession,
        onEngine: (value) => engine = value,
      ),
    );
    await tester.pump();
    final retry = engine.retry();
    await tester.pump();
    await engine.chooseQuality(1080);
    renewed.complete(
      const PlayerSession(
        sessionId: 'online:anilibria/9542',
        streamUrl: 'https://video.example/fresh-1080.m3u8',
        qualities: [1080, 720],
        quality: 1080,
      ),
    );
    await _waitForPlayer(tester, retry);
    expect(repository.renewedSessions, [_onlineSession]);
    expect(platform.openCount, 2);
    expect(
      (platform.lastOpened! as Media).uri,
      'https://video.example/fresh-1080.m3u8',
    );
  });

  testWidgets('retry cannot reopen an older quality choice', (tester) async {
    final retryRenewal = Completer<PlayerSession?>();
    final qualityRenewal = Completer<PlayerSession?>();
    final renewals = [retryRenewal, qualityRenewal];
    final repository = StubPlayerRepository()
      ..renewals = (_) => renewals.removeAt(0).future;
    final platform = _FakePlatformPlayer(
      configuration: const PlayerConfiguration(),
    );
    late MediaKitPlayerEngine engine;
    await tester.pumpWidget(
      _wrapViewport(
        platformPlayer: platform,
        repository: repository,
        onlineQuality: MemoryOnlineQualityPreferences(watching: 1080),
        session: _onlineSession,
        onEngine: (value) => engine = value,
      ),
    );
    await tester.pump();
    final retry = engine.retry();
    await tester.pump();
    final choice = engine.chooseQuality(720);
    await tester.pump();
    retryRenewal.complete(
      const PlayerSession(
        sessionId: 'online:anilibria/9542',
        streamUrl: 'https://video.example/fresh-1080.m3u8',
        qualities: [1080, 720],
        quality: 1080,
      ),
    );
    await _waitForPlayer(tester, retry);
    expect(platform.openCount, 1);
    qualityRenewal.complete(_online720Session);
    await _waitForPlayer(tester, choice);
    expect(platform.openCount, 2);
    expect((platform.lastOpened! as Media).uri, _online720Session.streamUrl);
  });

  testWidgets('choosing the quality that plays opens nothing anew', (
    tester,
  ) async {
    final preferences = MemoryOnlineQualityPreferences(watching: 720);
    final repository = StubPlayerRepository();
    final platformPlayer = _FakePlatformPlayer(
      configuration: const PlayerConfiguration(),
    );
    await tester.pumpWidget(
      _wrapViewport(
        platformPlayer: platformPlayer,
        repository: repository,
        onlineQuality: preferences,
        session: const PlayerSession(
          sessionId: 'online:anilibria/9542',
          streamUrl: 'https://video.example/720.m3u8',
          qualities: [1080, 720],
          quality: 720,
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('player_settings_button')));
    await tester.pumpAndSettle();
    // 720 plays: picking it again, or anything that comes to 720, is a no-op.
    await tester.tap(find.text('720p'));
    await tester.pump();

    expect(repository.renewedSessions, isEmpty);
    expect(platformPlayer.openCount, 1);
  });

  testWidgets('a torrent offers no quality', (tester) async {
    await tester.pumpWidget(
      _wrapViewport(onlineQuality: MemoryOnlineQualityPreferences()),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('player_settings_button')));
    await tester.pumpAndSettle();

    expect(find.text('Playback speed'), findsOneWidget);
    expect(find.text('Quality'), findsNothing);
    expect(find.byKey(const Key('player_server_choice')), findsNothing);
  });

  testWidgets(
    'settings offers Server only when multiple servers exist and switches '
    'at the current position',
    (tester) async {
      const aksorSession = PlayerSession(
        sessionId: 'online:yummy_anime/10661:AniDUB',
        streamUrl: 'https://aksor.example/1080.mpd',
        qualities: [1080, 720],
        quality: 1080,
        servers: ['Aksor', 'Kodik'],
        server: 'Aksor',
      );
      const kodikSession = PlayerSession(
        sessionId: 'online:yummy_anime/10661:AniDUB',
        streamUrl: 'https://kodik.example/720.m3u8',
        qualities: [720, 480],
        quality: 720,
        servers: ['Aksor', 'Kodik'],
        server: 'Kodik',
      );
      final repository = StubPlayerRepository()
        ..onRenew = (session, {required reason, server}) async {
          if (reason == PlayerSessionRenewalReason.switchStream &&
              server == 'Kodik') {
            return kodikSession;
          }
          return null;
        };
      final platformPlayer = _FakePlatformPlayer(
        configuration: const PlayerConfiguration(),
      );

      await tester.pumpWidget(
        _wrapViewport(
          platformPlayer: platformPlayer,
          repository: repository,
          onlineQuality: MemoryOnlineQualityPreferences(),
          session: aksorSession,
        ),
      );
      await tester.pump();
      platformPlayer.emitPosition(const Duration(minutes: 3));
      await _deliverPlayerEvent(tester);

      await tester.tap(find.byKey(const Key('player_settings_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('player_server_choice')), findsOneWidget);
      expect(find.text('Server'), findsOneWidget);
      expect(find.text('Aksor'), findsOneWidget);
      expect(find.text('Kodik'), findsOneWidget);

      await tester.tap(find.text('Kodik'));
      await tester.pumpAndSettle();

      expect(repository.renewRequests, hasLength(1));
      expect(
        repository.renewRequests.single.reason,
        PlayerSessionRenewalReason.switchStream,
      );
      expect(repository.renewRequests.single.server, 'Kodik');
      expect(platformPlayer.openCount, 2);
      final reopened = platformPlayer.lastOpened! as Media;
      expect(reopened.uri, kodikSession.streamUrl);
      expect(reopened.start, const Duration(minutes: 3));
    },
  );

  testWidgets('a failed quality switch restores the previous preference and '
      'notifies the viewer', (tester) async {
    final preferences = MemoryOnlineQualityPreferences(watching: 1080);
    final repository = StubPlayerRepository()
      ..onRenew = (session, {required reason, server}) async => null;
    final platformPlayer = _FakePlatformPlayer(
      configuration: const PlayerConfiguration(),
    );
    late MediaKitPlayerEngine engine;

    await tester.pumpWidget(
      _wrapViewport(
        platformPlayer: platformPlayer,
        repository: repository,
        onlineQuality: preferences,
        session: _onlineSession,
        onEngine: (value) => engine = value,
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('player_settings_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('720p'));
    await tester.pumpAndSettle();

    expect(preferences.watching, 1080);
    expect(engine.quality.value?.selected, 1080);
    expect(platformPlayer.openCount, 1);
    expect(find.text('Couldn’t switch quality.'), findsOneWidget);
  });

  testWidgets(
    'a failed server switch keeps the current server and notifies the viewer',
    (tester) async {
      const aksorSession = PlayerSession(
        sessionId: 'online:yummy_anime/10661:AniDUB',
        streamUrl: 'https://aksor.example/1080.mpd',
        qualities: [1080, 720],
        quality: 1080,
        servers: ['Aksor', 'Kodik'],
        server: 'Aksor',
      );
      final repository = StubPlayerRepository()
        ..onRenew = (session, {required reason, server}) async => null;
      final platformPlayer = _FakePlatformPlayer(
        configuration: const PlayerConfiguration(),
      );
      late MediaKitPlayerEngine engine;

      await tester.pumpWidget(
        _wrapViewport(
          platformPlayer: platformPlayer,
          repository: repository,
          onlineQuality: MemoryOnlineQualityPreferences(),
          session: aksorSession,
          onEngine: (value) => engine = value,
        ),
      );
      await tester.pump();

      await tester.tap(find.byKey(const Key('player_settings_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kodik'));
      await tester.pumpAndSettle();

      expect(engine.streamServer.value?.selected, 'Aksor');
      expect(platformPlayer.openCount, 1);
      expect(find.text('Couldn’t switch server.'), findsOneWidget);
    },
  );

  testWidgets(
    'startup failure on a multi-server episode automatically fails over to '
    'an alternate server and stops when every server fails',
    (tester) async {
      const aksorSession = PlayerSession(
        sessionId: 'online:yummy_anime/10661:AniDUB',
        streamUrl: 'https://aksor.example/1080.mpd',
        qualities: [1080, 720],
        quality: 1080,
        servers: ['Aksor', 'Kodik'],
        server: 'Aksor',
      );
      const kodikSession = PlayerSession(
        sessionId: 'online:yummy_anime/10661:AniDUB',
        streamUrl: 'https://kodik.example/720.m3u8',
        qualities: [720],
        quality: 720,
        servers: ['Aksor', 'Kodik'],
        server: 'Kodik',
      );
      final repository = StubPlayerRepository()
        ..onRenew = (session, {required reason, server}) async {
          if (reason == PlayerSessionRenewalReason.streamFailed &&
              session.server == 'Aksor') {
            return kodikSession;
          }
          return aksorSession;
        };
      final platformPlayer = _FakePlatformPlayer(
        configuration: const PlayerConfiguration(),
      );

      await tester.pumpWidget(
        _wrapViewport(
          platformPlayer: platformPlayer,
          repository: repository,
          firstFrameFuture: Completer<void>().future,
          session: aksorSession,
        ),
      );
      await tester.pump();

      // Primary server drops before producing a frame: auto-failover to Kodik.
      platformPlayer
        ..emitError('Failed to open https://aksor.example/1080.mpd')
        ..nativeProperties['idle-active'] = 'yes';
      await tester.pump(const Duration(seconds: 3));

      expect(repository.renewRequests, hasLength(1));
      expect(
        repository.renewRequests.single.reason,
        PlayerSessionRenewalReason.streamFailed,
      );
      expect(platformPlayer.openCount, 2);
      expect((platformPlayer.lastOpened! as Media).uri, kodikSession.streamUrl);
      expect(find.text('Switching to backup server'), findsOneWidget);

      // Backup server also drops on startup: stop and show error without looping.
      platformPlayer
        ..emitError('Failed to open https://kodik.example/720.m3u8')
        ..nativeProperties['idle-active'] = 'yes';
      await tester.pump(const Duration(seconds: 3));

      expect(repository.renewRequests, hasLength(1));
      expect(platformPlayer.openCount, 2);
      expect(find.text('Unable to start playback.'), findsOneWidget);
    },
  );

  testWidgets(
    'slow online startup shows a server hint after 10 s with Settings prompt '
    'when multiple servers exist',
    (tester) async {
      const aksorSession = PlayerSession(
        sessionId: 'online:yummy_anime/10661:AniDUB',
        streamUrl: 'https://aksor.example/1080.mpd',
        qualities: [1080, 720],
        quality: 1080,
        servers: ['Aksor', 'Kodik'],
        server: 'Aksor',
      );
      await tester.pumpWidget(
        _wrapViewport(
          firstFrameFuture: Completer<void>().future,
          session: aksorSession,
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('player_wait_slow_hint')), findsNothing);

      await tester.pump(const Duration(seconds: 10));
      expect(
        find.text(
          'Aksor is responding slowly. You can choose another server in Settings.',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'startup timeout on a multi-server episode automatically fails over to '
    'an alternate server',
    (tester) async {
      const aksorSession = PlayerSession(
        sessionId: 'online:yummy_anime/10661:AniDUB',
        streamUrl: 'https://aksor.example/1080.mpd',
        qualities: [1080, 720],
        quality: 1080,
        servers: ['Aksor', 'Kodik'],
        server: 'Aksor',
      );
      const kodikSession = PlayerSession(
        sessionId: 'online:yummy_anime/10661:AniDUB',
        streamUrl: 'https://kodik.example/720.m3u8',
        qualities: [720],
        quality: 720,
        servers: ['Aksor', 'Kodik'],
        server: 'Kodik',
      );
      final repository = StubPlayerRepository()
        ..onRenew = (session, {required reason, server}) async => kodikSession;
      final platformPlayer = _FakePlatformPlayer(
        configuration: const PlayerConfiguration(),
      );

      await tester.pumpWidget(
        _wrapViewport(
          platformPlayer: platformPlayer,
          repository: repository,
          firstFrameFuture: Completer<void>().future,
          session: aksorSession,
        ),
      );
      await tester.pump();

      await tester.pump(const Duration(seconds: 46));

      expect(repository.renewRequests, hasLength(1));
      expect(
        repository.renewRequests.single.reason,
        PlayerSessionRenewalReason.streamFailed,
      );
      expect(platformPlayer.openCount, 2);
      expect((platformPlayer.lastOpened! as Media).uri, kodikSession.streamUrl);
    },
  );

  testWidgets('a stream mpv opens at the start is sent where it should be', (
    tester,
  ) async {
    final platformPlayer = await _failMidStream(tester);

    // mpv takes no notice of the start position and plays from 0.
    platformPlayer.nativeProperties['time-pos'] = '0.000000';
    await tester.tap(find.text('Try again'));
    await _deliverPlayerEvent(tester);
    await tester.pump();

    expect(platformPlayer.seeks, [const Duration(minutes: 2)]);
  });

  testWidgets('a stream opened where it should be is not sought again', (
    tester,
  ) async {
    final platformPlayer = await _failMidStream(tester);

    platformPlayer.nativeProperties['time-pos'] = '120.040000';
    await tester.tap(find.text('Try again'));
    await _deliverPlayerEvent(tester);
    await tester.pump();

    expect(platformPlayer.seeks, isEmpty);
  });

  testWidgets('shows a dedicated error, with nothing playing behind it, when '
      'media_kit does not prepare the first frame in time', (tester) async {
    final platformPlayer = _FakePlatformPlayer(
      configuration: const PlayerConfiguration(),
    );

    await tester.pumpWidget(
      _wrapViewport(
        platformPlayer: platformPlayer,
        firstFrameFuture: Completer<void>().future,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 46));

    expect(find.text('Couldn’t display video.'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Copy logs'), findsOneWidget);
    expect(platformPlayer.pauseCount, 1);
  });

  testWidgets(
    'reports a video-server timeout when an online stream never returns headers',
    (tester) async {
      final platformPlayer = _FakePlatformPlayer(
        configuration: const PlayerConfiguration(),
      );

      await tester.pumpWidget(
        _wrapViewport(
          platformPlayer: platformPlayer,
          firstFrameFuture: Completer<void>().future,
          session: const PlayerSession(
            sessionId: 'online-session:1',
            streamUrl: 'https://video.example/1080.m3u8',
            qualities: [720, 1080],
            quality: 1080,
            server: 'Aksor',
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 46));

      expect(
        find.text('The video server took too long to respond.'),
        findsOneWidget,
      );
      expect(find.text('Try again'), findsOneWidget);
      expect(find.text('Copy logs'), findsOneWidget);
    },
  );

  testWidgets(
    'records mpv warnings in diagnostic logs and copies them from the error plate',
    (tester) async {
      appLog.clear();
      addTearDown(appLog.clear);
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );

      final platformPlayer = _FakePlatformPlayer(
        configuration: const PlayerConfiguration(),
      );

      await tester.pumpWidget(
        _wrapViewport(
          platformPlayer: platformPlayer,
          firstFrameFuture: Completer<void>().future,
          session: const PlayerSession(
            sessionId: 'online-session:2',
            streamUrl: 'https://video.example/master.m3u8?token=topsecret',
            qualities: [1080],
            quality: 1080,
            server: 'Alloha',
          ),
        ),
      );
      await tester.pump();
      platformPlayer.emitLog(
        const PlayerLog(
          prefix: 'ffmpeg',
          level: 'warn',
          text:
              'Connection timed out on https://video.example/seg.ts?token=topsecret',
        ),
      );
      await tester.pump(const Duration(seconds: 46));

      await tester.tap(find.byKey(const Key('player_copy_logs_button')));
      await tester.pumpAndSettle();

      expect(find.text('Logs copied'), findsOneWidget);
      expect(copied, isNotNull);
      expect(copied, contains('Iris diagnostic log'));
      expect(copied, contains('[mpv.ffmpeg] Connection timed out'));
      expect(copied, contains('token=<redacted>'));
      expect(copied, isNot(contains('topsecret')));
    },
  );

  testWidgets(
    'shows only startup status on the overlay while waiting for the first frame',
    (tester) async {
      final firstFrameCompleter = Completer<void>();
      final platformPlayer = _FakePlatformPlayer(
        configuration: const PlayerConfiguration(),
      );
      final repository = _LateStatsPlayerRepository();

      await tester.pumpWidget(
        _wrapViewport(
          platformPlayer: platformPlayer,
          firstFrameFuture: firstFrameCompleter.future,
          repository: repository,
        ),
      );
      await tester.pump();

      repository.emitStat(
        const PlayerPlaybackStats(
          downloadRateBytesPerSecond: 3 * 1024 * 1024,
          appMemoryBytes: null,
          activePeers: 8,
          bufferSeconds: 12,
          bufferPieces: 16,
          readaheadWindow: 30,
          isTorrent: true,
        ),
      );
      await tester.pump();

      expect(find.text('Buffering'), findsOneWidget);
      expect(find.text('3.0 MB/s'), findsNothing);
      expect(find.text('8'), findsNothing);
      expect(find.text('53%'), findsNothing);

      repository.finishCancel();
    },
  );

  testWidgets(
    'keeps waiting for a torrent without peers and says it has none yet',
    (tester) async {
      final firstFrameCompleter = Completer<void>();
      final platformPlayer = _FakePlatformPlayer(
        configuration: const PlayerConfiguration(),
      );
      final repository = _LateStatsPlayerRepository();

      await tester.pumpWidget(
        _wrapViewport(
          platformPlayer: platformPlayer,
          firstFrameFuture: firstFrameCompleter.future,
          repository: repository,
        ),
      );
      await tester.pump();

      repository.emitStat(
        const PlayerPlaybackStats(
          downloadRateBytesPerSecond: 0,
          appMemoryBytes: null,
          activePeers: 0,
          bufferSeconds: 0,
          bufferPieces: 0,
          readaheadWindow: 30,
          isTorrent: true,
        ),
      );
      await tester.pump();
      // Past the old 15 s cut-off: mpv keeps waiting for the data.
      await tester.pump(const Duration(seconds: 16));

      expect(find.text('Unable to start playback.'), findsNothing);
      expect(find.text('No peers yet'), findsOneWidget);

      repository.finishCancel();
    },
  );

  testWidgets('ignores late playback stats after the player page closes', (
    tester,
  ) async {
    final firstFrameCompleter = Completer<void>()..complete();
    final platformPlayer = _FakePlatformPlayer(
      configuration: const PlayerConfiguration(),
    );
    final repository = _LateStatsPlayerRepository();

    await tester.pumpWidget(
      _wrapViewport(
        platformPlayer: platformPlayer,
        firstFrameFuture: firstFrameCompleter.future,
        repository: repository,
      ),
    );
    await tester.pump();

    await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
    repository.emitStat(
      const PlayerPlaybackStats(
        downloadRateBytesPerSecond: 1024,
        appMemoryBytes: 2048,
        activePeers: 3,
        bufferSeconds: 12,
        bufferPieces: 18,
        readaheadWindow: 30,
        isTorrent: true,
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    repository.finishCancel();
  });

  testWidgets(
    'applies the latest subtitle renderer preference after queued recreates',
    (tester) async {
      final subtitleCubit = PlayerSubtitlePreferencesCubit(
        repository: MemorySubtitlePreferencesRepository(),
      );
      final slowOpenCompleter = Completer<void>();
      final createdPlayers = <_ControllablePlatformPlayer>[];

      await tester.pumpWidget(
        _wrapViewport(
          subtitleCubit: subtitleCubit,
          playerBuilder: (configuration) {
            final player = _ControllablePlatformPlayer(
              configuration: configuration,
              openFuture: createdPlayers.isEmpty
                  ? Future<void>.value()
                  : createdPlayers.length == 1
                  ? slowOpenCompleter.future
                  : Future<void>.value(),
            );
            createdPlayers.add(player);
            return Player(platformPlayer: player);
          },
          videoControllerBuilder: (player, configuration) =>
              _FakeVideoController(
                player: player,
                firstFrameFuture: Future<void>.value(),
              ),
        ),
      );
      await tester.pump();

      await subtitleCubit.setLibassEnabled(false);
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      });
      for (
        var attempt = 0;
        attempt < 10 && createdPlayers.length < 2;
        attempt++
      ) {
        await tester.pump(const Duration(milliseconds: 10));
      }

      expect(createdPlayers.length, 2);
      expect(createdPlayers.last.configuration.libass, isFalse);

      await subtitleCubit.setLibassEnabled(true);
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      });
      await tester.pump();
      await tester.pump();

      slowOpenCompleter.complete();
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      });
      for (
        var attempt = 0;
        attempt < 10 && createdPlayers.length < 3;
        attempt++
      ) {
        await tester.pump(const Duration(milliseconds: 10));
      }

      expect(createdPlayers.length, 3);
      expect(createdPlayers.last.configuration.libass, isTrue);
    },
  );

  testWidgets(
    'passes decoding preferences into video controller configuration',
    (tester) async {
      late VideoControllerConfiguration capturedConfiguration;
      final decodingCubit = PlayerDecodingPreferencesCubit(
        repository: MemoryDecodingPreferencesRepository(
          const PlayerDecodingPreferences(
            hwdecMode: PlayerHwdecModePreset.softwareOnly,
          ),
        ),
      );
      await decodingCubit.loadPreferences();

      await tester.pumpWidget(
        _wrapViewport(
          decodingCubit: decodingCubit,
          videoControllerBuilder: (player, configuration) {
            capturedConfiguration = configuration;
            return _FakeVideoController(
              player: player,
              firstFrameFuture: Future<void>.value(),
            );
          },
        ),
      );
      await tester.pump();

      expect(capturedConfiguration.hwdec, 'no');
      expect(capturedConfiguration.enableHardwareAcceleration, isFalse);
    },
  );

  testWidgets('keeps the chosen speed and volume across a decoder change', (
    tester,
  ) async {
    final decodingCubit = PlayerDecodingPreferencesCubit(
      repository: MemoryDecodingPreferencesRepository(),
    );
    final createdPlayers = <_FakePlatformPlayer>[];
    late MediaKitPlayerEngine engine;

    await tester.pumpWidget(
      _wrapViewport(
        decodingCubit: decodingCubit,
        playerBuilder: (configuration) {
          final player = _FakePlatformPlayer(configuration: configuration);
          createdPlayers.add(player);
          return Player(platformPlayer: player);
        },
        onEngine: (value) => engine = value,
      ),
    );
    await tester.pump();
    expect(createdPlayers.single.rates, isEmpty, reason: 'normal speed');

    engine.setPlaybackRate(1.5);
    await tester.pump();
    expect(engine.playbackRate.value, 1.5);
    expect(createdPlayers.single.rates, [1.5]);

    await engine.setUserVolume(65);
    unawaited(engine.setPlaying(true));
    await tester.pump();
    expect(createdPlayers.single.state.volume, 0);

    await decodingCubit.setHwdecMode(PlayerHwdecModePreset.softwareOnly);
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    });
    for (
      var attempt = 0;
      attempt < 10 &&
          (createdPlayers.length < 2 || createdPlayers.last.openCount == 0);
      attempt++
    ) {
      await tester.pump(const Duration(milliseconds: 10));
    }

    expect(createdPlayers, hasLength(2));
    expect(createdPlayers.last.rates, [1.5]);
    expect(engine.playbackRate.value, 1.5);
    expect(createdPlayers.first.state.volume, 65);
    expect(createdPlayers.last.audioCommands.last, ('open', 65));
  });

  testWidgets('plays at 2x while fast forward is held, then at the chosen '
      'speed again', (tester) async {
    final platformPlayer = _FakePlatformPlayer(
      configuration: const PlayerConfiguration(),
    );
    late MediaKitPlayerEngine engine;
    await tester.pumpWidget(
      _wrapViewport(
        platformPlayer: platformPlayer,
        onEngine: (value) => engine = value,
      ),
    );
    await tester.pump();

    engine.setPlaybackRate(1.25);
    engine.holdFastForward(true);
    await tester.pump();
    expect(platformPlayer.rates, [1.25, 2]);
    expect(engine.playbackRate.value, 1.25, reason: 'the choice stays');

    engine.holdFastForward(false);
    await tester.pump();
    expect(platformPlayer.rates.last, 1.25);

    // A chosen 2x is already as fast as the hold.
    engine.setPlaybackRate(2);
    engine.holdFastForward(true);
    engine.holdFastForward(false);
    await tester.pump();
    expect(platformPlayer.rates, [1.25, 2, 1.25, 2]);
  });

  testWidgets('plays the next file in the same player and video surface', (
    tester,
  ) async {
    final createdPlayers = <_FakePlatformPlayer>[];
    final controllers = <VideoController>{};
    late MediaKitPlayerEngine engine;

    await tester.pumpWidget(
      _wrapViewport(
        playerBuilder: (configuration) {
          final player = _FakePlatformPlayer(configuration: configuration);
          createdPlayers.add(player);
          return Player(platformPlayer: player);
        },
        onEngine: (value) => engine = value,
        videoSurfaceBuilder: ({required controller}) {
          controllers.add(controller);
          return _videoSurface;
        },
      ),
    );
    await tester.pump();
    expect(find.text('Buffering'), findsNothing);

    await tester.runAsync(engine.stop);
    await tester.pump();
    expect(find.text('Preparing video'), findsAtLeastNWidgets(1));
    expect(find.byKey(const Key('player_video_surface')), findsOneWidget);

    unawaited(
      engine.open(
        const PlayerSession(
          sessionId: '42',
          streamUrl: 'http://127.0.0.1:8080/stream/3',
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(createdPlayers, hasLength(1));
    expect(createdPlayers.single.openCount, 2);
    expect(controllers, hasLength(1));
    expect(find.text('Buffering'), findsNothing);
  });

  testWidgets('a delayed open cannot replace the selected episode', (
    tester,
  ) async {
    final platformPlayer = _FakePlatformPlayer(
      configuration: const PlayerConfiguration(),
    );
    late MediaKitPlayerEngine engine;
    await tester.pumpWidget(
      _wrapViewport(
        platformPlayer: platformPlayer,
        onEngine: (value) => engine = value,
      ),
    );
    await tester.pump();
    await tester.runAsync(engine.stop);

    final gate = Completer<void>();
    platformPlayer.nextPropertyGate = gate;
    final oldOpening = engine.open(
      const PlayerSession(
        sessionId: '42',
        streamUrl: 'https://video.example/episode6.mp4',
      ),
    );
    await tester.pump();
    expect(platformPlayer.nextPropertyGate, isNull);

    await tester.runAsync(engine.stop);
    const selected = PlayerSession(
      sessionId: '42',
      streamUrl: 'https://video.example/episode5.mp4',
    );
    await tester.runAsync(() => engine.open(selected));
    expect((platformPlayer.lastOpened! as Media).uri, selected.streamUrl);

    gate.complete();
    await tester.runAsync(() => oldOpening);
    expect((platformPlayer.lastOpened! as Media).uri, selected.streamUrl);
    expect(platformPlayer.openCount, 2);
  });

  testWidgets('offers the next episode while controls are hidden', (
    tester,
  ) async {
    setTestWindowSize(tester, TestWindowSizes.landscape);
    late _FakePlatformPlayer platformPlayer;
    var plays = 0;

    await tester.pumpWidget(
      _wrapViewport(
        playerBuilder: (configuration) {
          platformPlayer = _FakePlatformPlayer(configuration: configuration);
          return Player(platformPlayer: platformPlayer);
        },
        next: PlayerNextFile(title: 'Episode 3', play: () => plays++),
      ),
    );
    await tester.pump();
    platformPlayer.emitDuration(const Duration(minutes: 24));
    platformPlayer.emitPosition(const Duration(minutes: 20));
    platformPlayer.emitPlaying(true);
    await _deliverPlayerEvent(tester);
    await tester.pump(PlayerImmersiveControls.hideAfter);
    expect(find.byKey(const Key('player_floating_next_button')), findsNothing);

    platformPlayer.emitPosition(const Duration(minutes: 22));
    await _deliverPlayerEvent(tester);
    await tester.pump(PlayerImmersiveControls.hideAfter);
    expect(_controlsOpacity(tester), 0);
    expect(
      find.byKey(const Key('player_floating_next_button')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('player_floating_next_button')));
    expect(plays, 1);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    // Over the video, clear of the bars that hold the controls.
    await mouse.addPointer(location: const Offset(300, 300));
    await mouse.moveTo(const Offset(310, 300));
    await tester.pump();
    expect(_controlsOpacity(tester), 1);
    expect(find.byKey(const Key('player_floating_next_button')), findsNothing);
  });

  testWidgets('does not suggest a next file when there is none', (
    tester,
  ) async {
    setTestWindowSize(tester, const Size(844, 390));
    final player = _FakePlatformPlayer(
      configuration: const PlayerConfiguration(),
    );
    await tester.pumpWidget(
      _wrapViewport(platformPlayer: player, input: PlayerInputMode.touch),
    );
    await tester.pump();
    player.emitDuration(const Duration(minutes: 24));
    player.emitPosition(const Duration(minutes: 22));
    player.emitPlaying(true);
    await _deliverPlayerEvent(tester);
    expect(find.byKey(const Key('player_next_file_button')), findsNothing);
    await tester.pump(PlayerImmersiveControls.hideAfter);
    await tester.pump();
    expect(find.byKey(const Key('player_floating_next_button')), findsNothing);
  });

  testWidgets('by touch, moves the next hint between the compact button '
      'and the bar', (tester) async {
    setTestWindowSize(tester, const Size(844, 390));
    late _FakePlatformPlayer platformPlayer;

    await tester.pumpWidget(
      _wrapViewport(
        input: PlayerInputMode.touch,
        playerBuilder: (configuration) {
          platformPlayer = _FakePlatformPlayer(configuration: configuration);
          return Player(platformPlayer: platformPlayer);
        },
        next: PlayerNextFile(title: 'Episode 3', play: () {}),
      ),
    );
    await tester.pump();
    platformPlayer.emitDuration(const Duration(minutes: 24));
    platformPlayer.emitPosition(const Duration(minutes: 22));
    platformPlayer.emitPlaying(true);
    await _deliverPlayerEvent(tester);
    await tester.pump();
    await tester.pump(PlayerImmersiveControls.hideAfter);
    await tester.pump();
    expect(
      find.byKey(const Key('player_floating_next_button')),
      findsOneWidget,
    );

    // In the middle a tap answers at once.
    const middle = Offset(422, 120);
    await tester.tapAt(middle);
    await tester.pump();
    expect(find.byKey(const Key('player_floating_next_button')), findsNothing);
    expect(find.byKey(const Key('player_next_file_button')), findsOneWidget);

    await tester.tapAt(middle);
    await tester.pump();
    expect(
      find.byKey(const Key('player_floating_next_button')),
      findsOneWidget,
    );
  });

  testWidgets('offers the fixed skip for 8 s, then with the controls', (
    tester,
  ) async {
    setTestWindowSize(tester, TestWindowSizes.landscape);
    late _FakePlatformPlayer platformPlayer;
    await tester.pumpWidget(
      _wrapViewport(
        playerBuilder: (configuration) {
          platformPlayer = _FakePlatformPlayer(configuration: configuration);
          return Player(platformPlayer: platformPlayer);
        },
      ),
    );
    await tester.pump();
    platformPlayer.emitDuration(const Duration(minutes: 24));
    platformPlayer.emitPosition(const Duration(seconds: 40));
    platformPlayer.emitPlaying(true);
    await _deliverPlayerEvent(tester);
    double skipOpacity() => tester
        .widget<AnimatedOpacity>(
          find.ancestor(
            of: find.byKey(const Key('player_skip_forward_button')),
            matching: find.byType(AnimatedOpacity),
          ),
        )
        .opacity;
    expect(skipOpacity(), 1);

    await tester.pump();
    await tester.pump(PlayerAutoHidingOffer.shownAtStart);
    await tester.pump();
    expect(skipOpacity(), 0);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: const Offset(10, 10));
    await mouse.moveTo(const Offset(20, 20));
    await tester.pump();
    expect(skipOpacity(), 1);
  });

  testWidgets('offers nothing before the picture moves, and counts only '
      'while it does', (tester) async {
    setTestWindowSize(tester, TestWindowSizes.landscape);
    late _FakePlatformPlayer platformPlayer;
    await tester.pumpWidget(
      _wrapViewport(
        playerBuilder: (configuration) {
          platformPlayer = _FakePlatformPlayer(configuration: configuration);
          return Player(platformPlayer: platformPlayer);
        },
      ),
    );
    await tester.pump();
    // Ready by its header, still filling the buffer.
    platformPlayer
      ..emitDuration(const Duration(minutes: 24))
      ..emitBuffering(true)
      ..emitPlaying(true)
      ..emitPosition(const Duration(seconds: 40));
    await _deliverPlayerEvent(tester);
    await tester.pump(const Duration(seconds: 20));
    expect(find.byKey(const Key('player_skip_forward_button')), findsNothing);

    platformPlayer.emitBuffering(false);
    await _deliverPlayerEvent(tester);
    double skipOpacity() => tester
        .widget<AnimatedOpacity>(
          find.ancestor(
            of: find.byKey(const Key('player_skip_forward_button')),
            matching: find.byType(AnimatedOpacity),
          ),
        )
        .opacity;
    expect(skipOpacity(), 1);

    // Loading again halfway: the offer waits with it.
    await tester.pump(const Duration(seconds: 4));
    platformPlayer.emitBuffering(true);
    await _deliverPlayerEvent(tester);
    await tester.pump(const Duration(seconds: 30));
    expect(skipOpacity(), 1);

    platformPlayer.emitBuffering(false);
    await _deliverPlayerEvent(tester);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(skipOpacity(), 0);
  });

  testWidgets('offers to skip the opening named by a chapter', (tester) async {
    final platformPlayer = _FakePlatformPlayer(
      configuration: const PlayerConfiguration(),
    );
    platformPlayer.nativeProperties.addAll({
      'chapter-list/count': '3',
      'chapter-list/0/title': 'Prologue',
      'chapter-list/0/time': '0.000000',
      'chapter-list/1/title': 'Opening',
      'chapter-list/1/time': '95.500000',
      'chapter-list/2/title': 'Part A',
      'chapter-list/2/time': '185.500000',
    });

    await tester.pumpWidget(_wrapViewport(platformPlayer: platformPlayer));
    await tester.pump();
    platformPlayer.emitDuration(const Duration(minutes: 24));
    platformPlayer.emitPlaying(true);
    platformPlayer.emitPosition(const Duration(seconds: 30));
    await _deliverPlayerEvent(tester);
    expect(find.byKey(_skipSegmentButton), findsNothing);

    platformPlayer.emitPosition(const Duration(seconds: 100));
    await _deliverPlayerEvent(tester);
    expect(find.text('Skip opening'), findsOneWidget);

    await tester.tap(find.byKey(_skipSegmentButton));
    await tester.pump();
    expect(platformPlayer.seeks.last, const Duration(milliseconds: 185500));

    platformPlayer.emitPosition(const Duration(milliseconds: 185500));
    await _deliverPlayerEvent(tester);
    expect(find.byKey(_skipSegmentButton), findsNothing);
  });

  testWidgets('uses looked-up times for the opening and the next file', (
    tester,
  ) async {
    late _FakePlatformPlayer platformPlayer;
    late MediaKitPlayerEngine engine;

    await tester.pumpWidget(
      _wrapViewport(
        playerBuilder: (configuration) {
          platformPlayer = _FakePlatformPlayer(configuration: configuration);
          return Player(platformPlayer: platformPlayer);
        },
        onEngine: (value) => engine = value,
        next: PlayerNextFile(title: 'Episode 3', play: () {}),
      ),
    );
    await tester.pump();
    platformPlayer.emitDuration(const Duration(minutes: 24));
    platformPlayer.emitPlaying(true);
    platformPlayer.emitPosition(const Duration(minutes: 1));
    await _deliverPlayerEvent(tester);
    expect(engine.skipForwardOffered.value, isTrue);

    engine.useSkipTimes(const [
      PlayerSkipSegment(
        kind: PlayerSkipKind.opening,
        start: Duration(seconds: 50),
        end: Duration(seconds: 140),
      ),
      PlayerSkipSegment(
        kind: PlayerSkipKind.ending,
        start: Duration(minutes: 20),
        end: Duration(minutes: 21, seconds: 30),
      ),
    ]);
    await tester.pump();
    expect(find.byKey(_skipSegmentButton), findsOneWidget);
    expect(engine.skipForwardOffered.value, isFalse);

    platformPlayer.emitPosition(const Duration(minutes: 20, seconds: 5));
    await _deliverPlayerEvent(tester);
    expect(find.byKey(_skipSegmentButton), findsNothing);
    expect(engine.finishing.value, isTrue, reason: 'the ending began');
  });

  testWidgets('reads nothing of mpv before it has started', (tester) async {
    final platformPlayer = _FakePlatformPlayer(
      configuration: const PlayerConfiguration(),
      startsLater: true,
    );
    await tester.pumpWidget(_wrapViewport(platformPlayer: platformPlayer));
    await tester.pump();
    // A file on disk opens at once; its events come before mpv is there.
    platformPlayer
      ..emitBuffering(true)
      ..emitDuration(const Duration(minutes: 24))
      ..emitBuffering(false);
    await _deliverPlayerEvent(tester);
    await tester.pump(const Duration(seconds: 3));

    platformPlayer.finishStarting();
    await _deliverPlayerEvent(tester);
    await tester.pump(const Duration(seconds: 3));

    expect(platformPlayer.readsBeforeStart, isEmpty);
  });

  testWidgets('nothing counts down while a reopened file loads', (
    tester,
  ) async {
    late _FakePlatformPlayer platformPlayer;
    late MediaKitPlayerEngine engine;
    await tester.pumpWidget(
      _wrapViewport(
        playerBuilder: (configuration) {
          platformPlayer = _FakePlatformPlayer(configuration: configuration);
          return Player(platformPlayer: platformPlayer);
        },
        onEngine: (value) => engine = value,
      ),
    );
    await tester.pump();
    platformPlayer
      ..emitDuration(const Duration(minutes: 24))
      ..emitPlaying(true)
      ..emitPosition(const Duration(seconds: 40));
    await _deliverPlayerEvent(tester);
    expect(engine.advancing.value, isTrue);

    // Playing and not buffering by mpv's account, but loading anew.
    unawaited(engine.retry());
    expect(engine.advancing.value, isFalse);
    await _deliverPlayerEvent(tester);
    await _deliverPlayerEvent(tester);
    expect(
      engine.advancing.value,
      isFalse,
      reason: 'the first frame reported is the old file\'s',
    );

    platformPlayer.emitPosition(const Duration(seconds: 41));
    await _deliverPlayerEvent(tester);
    platformPlayer.emitPosition(const Duration(seconds: 42));
    await _deliverPlayerEvent(tester);
    expect(engine.advancing.value, isTrue);
  });

  testWidgets('a picture that moves counts without the first-frame report', (
    tester,
  ) async {
    late _FakePlatformPlayer platformPlayer;
    late MediaKitPlayerEngine engine;
    await tester.pumpWidget(
      _wrapViewport(
        playerBuilder: (configuration) {
          platformPlayer = _FakePlatformPlayer(configuration: configuration);
          return Player(platformPlayer: platformPlayer);
        },
        firstFrameFuture: Completer<void>().future,
        onEngine: (value) => engine = value,
        next: PlayerNextFile(title: 'Episode 3', play: () {}),
      ),
    );
    await tester.pump();
    // Ready by its length and video track; the report never comes.
    platformPlayer
      ..emitTracks(
        const Tracks(
          video: [
            VideoTrack('auto', null, null),
            VideoTrack('no', null, null),
            VideoTrack('1', 'Main Video', 'jpn'),
          ],
        ),
      )
      ..emitDuration(const Duration(minutes: 24))
      ..emitPlaying(true)
      ..emitPosition(const Duration(minutes: 23));
    await _deliverPlayerEvent(tester);
    platformPlayer.emitPosition(const Duration(minutes: 23, seconds: 1));
    await _deliverPlayerEvent(tester);

    expect(engine.phase.value, PlayerEnginePhase.ready);
    expect(engine.advancing.value, isTrue);
    expect(engine.finishing.value, isTrue);
  });

  testWidgets('a step right after the start, mpv still at 0, counts from the '
      'resume position', (tester) async {
    late MediaKitPlayerEngine engine;
    await tester.pumpWidget(
      _wrapViewport(
        onEngine: (value) => engine = value,
        startPosition: const Duration(minutes: 10),
      ),
    );
    await tester.pump();
    await _deliverPlayerEvent(tester);

    expect(engine.phase.value, PlayerEnginePhase.ready);
    expect(engine.position, const Duration(minutes: 10));
  });

  testWidgets('chapters naming only the ending keep the looked-up opening', (
    tester,
  ) async {
    late _FakePlatformPlayer platformPlayer;
    late MediaKitPlayerEngine engine;

    await tester.pumpWidget(
      _wrapViewport(
        playerBuilder: (configuration) {
          platformPlayer = _FakePlatformPlayer(configuration: configuration)
            ..nativeProperties.addAll({
              'chapter-list/count': '3',
              'chapter-list/0/title': 'Part A',
              'chapter-list/0/time': '0.000000',
              'chapter-list/1/title': 'Part B',
              'chapter-list/1/time': '700.000000',
              'chapter-list/2/title': 'ED',
              'chapter-list/2/time': '1290.000000',
            });
          return Player(platformPlayer: platformPlayer);
        },
        onEngine: (value) => engine = value,
      ),
    );
    await tester.pump();
    platformPlayer
      ..emitDuration(const Duration(minutes: 24))
      ..emitPlaying(true)
      ..emitPosition(const Duration(seconds: 30));
    await _deliverPlayerEvent(tester);
    await _deliverPlayerEvent(tester);
    expect(engine.timeline.value.map((part) => part.title), [
      'Part A',
      'Part B',
      'ED',
    ], reason: 'the chapters are read');
    engine.useSkipTimes(const [
      PlayerSkipSegment(
        kind: PlayerSkipKind.opening,
        start: Duration(seconds: 50),
        end: Duration(seconds: 140),
      ),
    ]);

    platformPlayer.emitPosition(const Duration(seconds: 100));
    await _deliverPlayerEvent(tester);

    expect(find.text('Skip opening'), findsOneWidget);
    expect(engine.skipForwardOffered.value, isFalse);
  });

  testWidgets('a chapter ending read before the duration counts once it is '
      'known', (tester) async {
    late _FakePlatformPlayer platformPlayer;

    await tester.pumpWidget(
      _wrapViewport(
        playerBuilder: (configuration) {
          platformPlayer = _FakePlatformPlayer(configuration: configuration)
            ..nativeProperties.addAll({
              'chapter-list/count': '2',
              'chapter-list/0/title': 'Episode',
              'chapter-list/0/time': '0.000000',
              'chapter-list/1/title': 'Ending',
              'chapter-list/1/time': '1200.000000',
            });
          return Player(platformPlayer: platformPlayer);
        },
        next: PlayerNextFile(title: 'Episode 3', play: () {}),
      ),
    );
    // The picture comes first; the chapters are read without a duration.
    await tester.pump();
    await _deliverPlayerEvent(tester);
    platformPlayer
      ..emitPlaying(true)
      ..emitDuration(const Duration(minutes: 24))
      ..emitPosition(const Duration(minutes: 20, seconds: 5));
    await _deliverPlayerEvent(tester);

    expect(find.byKey(const Key('player_next_file_button')), findsOneWidget);
  });

  testWidgets('holds a seek asked for before the file loads until it can '
      'take it', (tester) async {
    late _FakePlatformPlayer platformPlayer;
    late MediaKitPlayerEngine engine;

    await tester.pumpWidget(
      _wrapViewport(
        playerBuilder: (configuration) {
          platformPlayer = _FakePlatformPlayer(configuration: configuration);
          return Player(platformPlayer: platformPlayer);
        },
        // No picture yet: the file is still loading.
        firstFrameFuture: Completer<void>().future,
        onEngine: (value) => engine = value,
      ),
    );
    await tester.pump();

    // mpv would drop it and go to the position the file was opened at.
    await tester.runAsync(() => engine.seek(Duration.zero));
    expect(platformPlayer.seeks, isEmpty);

    platformPlayer.emitDuration(const Duration(minutes: 24));
    await _deliverPlayerEvent(tester);
    expect(platformPlayer.seeks, [Duration.zero]);
  });

  testWidgets('offers a fixed skip early in a file with no known opening', (
    tester,
  ) async {
    late _FakePlatformPlayer platformPlayer;
    late MediaKitPlayerEngine engine;

    await tester.pumpWidget(
      _wrapViewport(
        playerBuilder: (configuration) {
          platformPlayer = _FakePlatformPlayer(configuration: configuration);
          return Player(platformPlayer: platformPlayer);
        },
        onEngine: (value) => engine = value,
      ),
    );
    await tester.pump();
    platformPlayer.emitDuration(const Duration(minutes: 24));
    platformPlayer.emitPlaying(true);
    platformPlayer.emitPosition(const Duration(seconds: 40));
    await _deliverPlayerEvent(tester);
    expect(engine.skipForwardOffered.value, isTrue);

    platformPlayer.state = platformPlayer.state.copyWith(
      position: const Duration(seconds: 40),
    );
    await tester.runAsync(engine.skipForward);
    expect(platformPlayer.seeks.last, const Duration(seconds: 125));

    platformPlayer.emitPosition(const Duration(minutes: 6));
    await _deliverPlayerEvent(tester);
    expect(engine.skipForwardOffered.value, isFalse);
  });

  testWidgets('waits for the looked-up times before the fixed skip', (
    tester,
  ) async {
    late _FakePlatformPlayer platformPlayer;
    late MediaKitPlayerEngine engine;

    await tester.pumpWidget(
      _wrapViewport(
        playerBuilder: (configuration) {
          platformPlayer = _FakePlatformPlayer(configuration: configuration);
          return Player(platformPlayer: platformPlayer);
        },
        onEngine: (value) => engine = value,
      ),
    );
    await tester.pump();
    engine.expectSkipTimes();
    platformPlayer.emitDuration(const Duration(minutes: 24));
    platformPlayer.emitPlaying(true);
    platformPlayer.emitPosition(const Duration(seconds: 40));
    await _deliverPlayerEvent(tester);
    expect(engine.skipForwardOffered.value, isFalse);

    engine.useSkipTimes(const []);
    await tester.pump();
    expect(engine.skipForwardOffered.value, isTrue);
  });

  testWidgets('keeps offering the next file once the current one ends', (
    tester,
  ) async {
    late _FakePlatformPlayer platformPlayer;
    var played = 0;

    await tester.pumpWidget(
      _wrapViewport(
        playerBuilder: (configuration) {
          platformPlayer = _FakePlatformPlayer(configuration: configuration);
          return Player(platformPlayer: platformPlayer);
        },
        next: PlayerNextFile(title: 'Episode 3', play: () => played++),
      ),
    );
    await tester.pump();

    platformPlayer.emitCompleted();
    await tester.pump();
    await tester.pump(const Duration(seconds: 10));

    await tester.tap(find.byKey(const Key('player_next_file_button')));
    expect(played, 1);
  });

  testWidgets('recreates the player when mpv does not release a stopped '
      'stream', (tester) async {
    final createdPlayers = <_StuckPlatformPlayer>[];
    late MediaKitPlayerEngine engine;

    await tester.pumpWidget(
      _wrapViewport(
        playerBuilder: (configuration) {
          final player = _StuckPlatformPlayer(configuration: configuration);
          createdPlayers.add(player);
          return Player(platformPlayer: player);
        },
        onEngine: (value) => engine = value,
      ),
    );
    await tester.pump();

    await tester.runAsync(engine.stop);

    expect(createdPlayers, hasLength(2));
    expect(createdPlayers.first.disposed, isTrue);
  });

  testWidgets('opens the session stream', (tester) async {
    final platformPlayer = _FakePlatformPlayer(
      configuration: const PlayerConfiguration(),
    );
    await tester.pumpWidget(
      _wrapViewport(
        platformPlayer: platformPlayer,
        session: const PlayerSession(
          sessionId: '7',
          streamUrl: 'https://video.example/episode/1.m3u8',
        ),
      ),
    );
    await tester.pump();

    expect(
      (platformPlayer.lastOpened! as Media).uri,
      'https://video.example/episode/1.m3u8',
    );
  });

  testWidgets('styles the external subtitles after the video track is ready', (
    tester,
  ) async {
    final platformPlayer = _FakePlatformPlayer(
      configuration: const PlayerConfiguration(libass: true),
    );
    final subtitleCubit = PlayerSubtitlePreferencesCubit(
      repository: MemorySubtitlePreferencesRepository(),
    );
    addTearDown(subtitleCubit.close);
    await tester.pumpWidget(
      _wrapViewport(
        platformPlayer: platformPlayer,
        subtitleCubit: subtitleCubit,
        session: const PlayerSession(
          sessionId: '7',
          streamUrl: 'https://video.example/1.m3u8',
          subtitleUrl: 'http://127.0.0.1/full.vtt',
        ),
      ),
    );
    await tester.pump();
    expect(platformPlayer.subtitles, isEmpty);
    platformPlayer.emitTracks(
      const Tracks(
        video: [
          VideoTrack('auto', null, null),
          VideoTrack('no', null, null),
          VideoTrack('1', 'Video', 'jpn'),
        ],
      ),
    );
    await tester.pump();
    expect(platformPlayer.subtitles.single.id, 'http://127.0.0.1/full.vtt');
    expect(platformPlayer.subtitles.single.language, 'ru');
    platformPlayer.emitTracks(platformPlayer.state.tracks);
    await tester.pump();
    expect(platformPlayer.subtitles, hasLength(1));

    final options = platformPlayer.nativeProperties;
    expect(options['sub-border-style'], 'background-box');
    expect(options['sub-back-color'], '#AA000000');
    await subtitleCubit.setBackgroundStyle(SubtitleBackgroundStylePreset.solid);
    await subtitleCubit.setTextColor(SubtitleTextColorPreset.cyan);
    await tester.pump();
    expect(options['sub-border-style'], 'background-box');
    expect(options['sub-back-color'], '#DD000000');
    expect(options['sub-color'], '#FF7FDBFF');
    await subtitleCubit.setBackgroundStyle(SubtitleBackgroundStylePreset.none);
    await tester.pump();
    expect(options['sub-border-style'], 'outline-and-shadow');
    expect(options['sub-back-color'], '#00000000');
    expect(platformPlayer.subtitles, hasLength(1));
  });

  testWidgets(
    'keeps preferred embedded subtitles after attaching external subtitles',
    (tester) async {
      const english = SubtitleTrack('2', 'English', 'eng');
      final platform = _FakePlatformPlayer(
        configuration: const PlayerConfiguration(),
      );
      platform.onOpen = (_) => platform.emitTracks(
        const Tracks(
          video: [VideoTrack('1', 'Video', 'ja')],
          subtitle: [
            SubtitleTrack('auto', null, null),
            SubtitleTrack('no', null, null),
            english,
          ],
        ),
      );
      const session = PlayerSession(
        sessionId: '7',
        streamUrl: 'https://video.example/1.m3u8',
        subtitleUrl: 'http://127.0.0.1/full.vtt',
      );

      await tester.pumpWidget(
        _wrapViewport(
          platformPlayer: platform,
          session: session,
          preferredTracks: const PlayerTrackPreferences(
            subtitle: PreferredTrack(language: 'en'),
          ),
        ),
      );
      await tester.pump();

      expect(
        platform.subtitles.where((track) => track.uri).single.id,
        session.subtitleUrl,
      );
      expect(platform.subtitles.last, english);
    },
  );

  testWidgets('keep the playback stats coming when the next file opens on the '
      'same session', (tester) async {
    final repository = _SwitchingStatsPlayerRepository();
    addTearDown(repository.close);
    late MediaKitPlayerEngine engine;
    await tester.pumpWidget(
      _wrapViewport(
        repository: repository,
        onEngine: (created) => engine = created,
      ),
    );
    await tester.pump();

    repository.emit(0, _playbackStats(downloadRate: 1024));
    await tester.pump();
    expect(engine.playbackStats.value, _playbackStats(downloadRate: 1024));

    await engine.stop();
    expect(engine.playbackStats.value, isNull);
    repository.emit(0, _playbackStats(downloadRate: 2048));
    await tester.pump();
    expect(
      engine.playbackStats.value,
      isNull,
      reason: 'the stopped file no longer feeds the stats',
    );

    await engine.open(
      const PlayerSession(
        sessionId: '42',
        streamUrl: 'http://127.0.0.1:8080/stream/3',
      ),
    );
    expect(repository.watchedSessionIds, ['42', '42']);

    repository.emit(1, _playbackStats(downloadRate: 4096));
    await tester.pump();
    expect(engine.playbackStats.value, _playbackStats(downloadRate: 4096));
  });

  group('immersive controls', () {
    PlayerChrome chrome({
      VoidCallback? onBack,
      PlayerEpisodesBuilder? episodes,
      PlayerNotice? notice,
    }) {
      return PlayerChrome(
        title: 'Episode 11',
        overline: 'Frieren',
        details: '[SubsPlease] Frieren · 11 of 28',
        onBack: onBack ?? () {},
        episodes: episodes,
        notice: notice,
      );
    }

    for (final (platform, input, size, textScale) in const [
      (TargetPlatform.windows, PlayerInputMode.pointer, Size(1280, 720), 1.0),
      (TargetPlatform.android, PlayerInputMode.touch, Size(844, 390), 1.0),
      (TargetPlatform.iOS, PlayerInputMode.touch, Size(480, 320), 2.0),
    ]) {
      testWidgets(
        'keeps the mark clear of sliders and the next hint on $platform',
        (tester) async {
          setTestWindowSize(tester, size);
          tester.platformDispatcher.textScaleFactorTestValue = textScale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final rates = MockUserRateRepository();
          final marks = EpisodeMarkCubit(
            markEpisode: MarkEpisodeWatched(rates),
            userId: '42',
            sessionGeneration: () => 0,
          );
          addTearDown(marks.close);
          final player = _FakePlatformPlayer(
            configuration: const PlayerConfiguration(),
          );
          const source = AnimePlayerSource(
            animeId: '1',
            animeTitle: 'Anime',
            sourceTitle: 'Source',
            sessionId: 's',
            fileIndex: 0,
            fileName: 'Episode',
            files: [
              PlayerVideoFile(
                index: 0,
                name: 'Episode',
                size: 0,
                extension: '',
                episodeNumber: 11,
              ),
            ],
          );
          await tester.pumpWidget(
            _wrapViewport(
              platformPlayer: player,
              input: input,
              brightness: input == PlayerInputMode.touch
                  ? _FakeScreenBrightness(.5)
                  : null,
              theme: buildAppTheme(
                brightness: Brightness.dark,
              ).copyWith(platform: platform),
              chrome: PlayerChrome(
                title: 'Episode 11',
                onBack: () {},
                mark: (context, visible) =>
                    EpisodeMarkPlate(cubit: marks, controlsVisible: visible),
              ),
              next: PlayerNextFile(title: 'Episode 12', play: () {}),
            ),
          );
          await tester.pump();
          marks.watched(source);
          player.emitDuration(const Duration(minutes: 24));
          player.emitPosition(const Duration(minutes: 22));
          player.emitPlaying(true);
          await _deliverPlayerEvent(tester);
          await tester.pump(const Duration(milliseconds: 400));
          Rect plate() =>
              tester.getRect(find.byKey(const Key('player_mark_plate')));
          final play = find.byKey(const Key('player_play_pause_button'));
          if (play.evaluate().isNotEmpty) {
            expect(plate().overlaps(tester.getRect(play)), isFalse);
          }
          final slider = find.byKey(const Key('player_brightness_slider'));
          if (slider.evaluate().isNotEmpty) {
            expect(plate().overlaps(tester.getRect(slider)), isFalse);
          }
          if (input == PlayerInputMode.pointer) {
            final mouse = await tester.createGesture(
              kind: PointerDeviceKind.mouse,
            );
            await mouse.addPointer(
              location: tester.getCenter(
                find.byKey(const Key('player_mute_button')),
              ),
            );
            await tester.pump(const Duration(milliseconds: 300));
            final volume = find.byKey(const Key('player_volume_slider'));
            expect(volume, findsOneWidget);
            expect(plate().overlaps(tester.getRect(volume)), isFalse);
            await mouse.removePointer();
          }
          await tester.pump(PlayerImmersiveControls.hideAfter);
          await tester.pump(const Duration(milliseconds: 300));
          final next = find.byKey(const Key('player_floating_next_button'));
          expect(next, findsOneWidget);
          expect(plate().overlaps(tester.getRect(next)), isFalse);
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets('draw the titles over a video that fills the window', (
      tester,
    ) async {
      setTestWindowSize(tester, TestWindowSizes.landscape);
      var backs = 0;

      await tester.pumpWidget(
        _wrapViewport(
          chrome: chrome(onBack: () => backs++),
          videoSurfaceBuilder: ({required controller}) {
            return _videoSurface;
          },
        ),
      );
      await tester.pump();

      expect(
        tester.getSize(find.byKey(const Key('player_video_surface'))),
        TestWindowSizes.landscape,
      );
      expect(find.text('Frieren'), findsOneWidget);
      expect(find.text('[SubsPlease] Frieren · 11 of 28'), findsOneWidget);
      expect(find.text('Episode 11'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(const Key('player_back_button')));
      expect(backs, 1);
    });

    for (final size in const [Size(800, 400), Size(800, 300)]) {
      testWidgets('fit the scrims in a ${size.height.toInt()} dp window', (
        tester,
      ) async {
        setTestWindowSize(tester, size);

        await tester.pumpWidget(_wrapViewport(chrome: chrome()));
        await tester.pump();

        expect(find.text('Frieren'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    for (final width in const [360.0, 480.0, 600.0]) {
      testWidgets('fit every bar button in a ${width.toInt()} dp wide window', (
        tester,
      ) async {
        setTestWindowSize(tester, Size(width, 720));

        await tester.pumpWidget(
          _wrapViewport(
            chrome: chrome(episodes: (context, close) => const SizedBox()),
            next: PlayerNextFile(title: 'Episode 3', play: () {}),
          ),
        );
        await tester.pump();

        expect(tester.takeException(), isNull);
        for (final key in const [
          'player_next_file_button',
          'player_episodes_button',
          'player_tracks_button',
          'player_settings_button',
          'player_fullscreen_button',
        ]) {
          final button = tester.getRect(find.byKey(Key(key)));
          expect(button.right, lessThanOrEqualTo(width), reason: key);
          expect(button.left, greaterThanOrEqualTo(0), reason: key);
        }
      });
    }

    testWidgets('play, seek and change the volume from the keyboard', (
      tester,
    ) async {
      final platformPlayer = _FakePlatformPlayer(
        configuration: const PlayerConfiguration(),
      );
      await tester.pumpWidget(
        _wrapViewport(platformPlayer: platformPlayer, chrome: chrome()),
      );
      await tester.pump();
      platformPlayer.emitDuration(const Duration(minutes: 24));
      platformPlayer.emitPosition(const Duration(minutes: 5));
      await _deliverPlayerEvent(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(platformPlayer.state.playing, isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      expect(
        platformPlayer.seeks.last,
        const Duration(minutes: 5, seconds: 10),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
      expect(
        platformPlayer.seeks.last,
        const Duration(minutes: 4, seconds: 50),
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      expect(platformPlayer.volumes.last, 95);
      await tester.pump();
      expect(find.byKey(const Key('player_volume_hud')), findsOneWidget);
      expect(find.text('95%'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
      expect(platformPlayer.volumes.last, 0);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
      expect(platformPlayer.volumes.last, 95);
      await tester.pump(const Duration(seconds: 1));
      expect(find.byKey(const Key('player_volume_hud')), findsNothing);
    });

    testWidgets('slider and HUD keep the selected volume during both fades', (
      tester,
    ) async {
      setTestWindowSize(tester, TestWindowSizes.landscape);
      final platform = _FakePlatformPlayer(
        configuration: const PlayerConfiguration(),
      );
      late MediaKitPlayerEngine engine;
      await tester.pumpWidget(
        _wrapViewport(
          platformPlayer: platform,
          onEngine: (value) => engine = value,
        ),
      );
      platform
        ..emitDuration(const Duration(minutes: 24))
        ..emitPlaying(true);
      await _deliverPlayerEvent(tester);
      await engine.setUserVolume(70);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);

      final mute = find.byKey(const Key('player_mute_button'));
      final slider = find.byKey(const Key('player_volume_slider'));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: tester.getCenter(mute));
      await tester.pump(const Duration(milliseconds: 150));
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 30));
      expect(platform.state.volume, 32.5);
      expect(tester.getSemantics(slider).value, '65%');
      expect(find.text('65%'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 30));
      expect(platform.state.playing, isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.pump();
      expect(platform.state.volume, 0);
      expect(tester.getSemantics(slider).value, '65%');
      expect(find.text('65%'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 60));
      expect(platform.state.volume, 65);
      await mouse.removePointer();
    });

    testWidgets(
      'dragging the volume slider updates volume and shows a live readout',
      (tester) async {
        setTestWindowSize(tester, TestWindowSizes.landscape);
        final platform = _FakePlatformPlayer(
          configuration: const PlayerConfiguration(),
        );
        await tester.pumpWidget(_wrapViewport(platformPlayer: platform));
        platform
          ..emitDuration(const Duration(minutes: 24))
          ..emitPlaying(true);
        await _deliverPlayerEvent(tester);

        final mute = find.byKey(const Key('player_mute_button'));
        final slider = find.byKey(const Key('player_volume_slider'));
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
        expect(find.byKey(const Key('player_volume_hud')), findsOneWidget);

        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: tester.getCenter(mute));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(slider, findsOneWidget);

        final rect = tester.getRect(slider);
        final drag = await tester.startGesture(rect.center);
        await tester.pump();
        // Dragging vertically off the row keeps the slider open while active
        // and dismisses any stale volume HUD from an earlier key/wheel step.
        await drag.moveTo(Offset(rect.left + rect.width * 0.3, rect.top - 40));
        await tester.pump();
        expect(
          find.byKey(const Key('player_volume_slider_readout')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('player_volume_hud')), findsNothing);
        expect(platform.volumes.last, inInclusiveRange(20, 35));

        await drag.up();
        await tester.pump();
        expect(
          find.byKey(const Key('player_volume_slider_readout')),
          findsNothing,
        );
        await mouse.removePointer();
      },
    );

    testWidgets(
      'vertical volume drag holds controls visible and unmounting mid-drag does not throw',
      (tester) async {
        setTestWindowSize(tester, TestWindowSizes.landscape);
        final platform = _FakePlatformPlayer(
          configuration: const PlayerConfiguration(),
        );
        await tester.pumpWidget(_wrapViewport(platformPlayer: platform));
        platform
          ..emitDuration(const Duration(minutes: 24))
          ..emitPlaying(true);
        await _deliverPlayerEvent(tester);

        final mute = find.byKey(const Key('player_mute_button'));
        final slider = find.byKey(const Key('player_volume_slider'));
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        addTearDown(mouse.removePointer);
        await mouse.addPointer(location: tester.getCenter(mute));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        final semantics = tester.ensureSemantics();
        try {
          expect(tester.getSemantics(slider).label, 'Volume');
        } finally {
          semantics.dispose();
        }

        final rect = tester.getRect(slider);
        final drag = await tester.startGesture(rect.center);
        await drag.moveTo(Offset(rect.left + rect.width * 0.4, rect.top - 120));
        await tester.pump();
        await mouse.moveTo(const Offset(10, 10));
        await tester.pump(PlayerImmersiveControls.hideAfter);
        expect(
          _controlsOpacity(tester),
          1,
          reason: 'active volume drag holds controls open',
        );

        // Unmounting mid-drag (e.g. entering PiP or popping player) must not
        // call setState() during dispose().
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        expect(tester.takeException(), isNull);
        await drag.up();
      },
    );

    testWidgets(
      'narrow desktop Mute hover keeps bar height steady and 2x readout stays above thumb',
      (tester) async {
        setTestWindowSize(tester, const Size(640, 500));
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final platform = _FakePlatformPlayer(
          configuration: const PlayerConfiguration(),
        );
        await tester.pumpWidget(_wrapViewport(platformPlayer: platform));
        platform
          ..emitDuration(const Duration(minutes: 24))
          ..emitPlaying(false);
        await _deliverPlayerEvent(tester);

        final seekBarBefore = tester.getRect(
          find.byKey(const Key('player_seek_bar')),
        );
        final mute = find.byKey(const Key('player_mute_button'));
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        addTearDown(mouse.removePointer);
        await mouse.addPointer(location: tester.getCenter(mute));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        final seekBarAfter = tester.getRect(
          find.byKey(const Key('player_seek_bar')),
        );
        expect(
          seekBarAfter.top,
          seekBarBefore.top,
          reason: 'expanding the volume slider must not jump the row height',
        );

        final slider = find.byKey(const Key('player_volume_slider'));
        final rect = tester.getRect(slider);
        final drag = await tester.startGesture(rect.center);
        await drag.moveTo(Offset(rect.right - 2, rect.center.dy));
        await tester.pump();

        final readout = find.byKey(const Key('player_volume_slider_readout'));
        expect(readout, findsOneWidget);
        final readoutRect = tester.getRect(readout);
        expect(
          readoutRect.bottom,
          lessThanOrEqualTo(rect.center.dy - 7),
          reason: '2x readout must stay clear of the active volume thumb',
        );
        await drag.up();
      },
    );

    testWidgets('volume HUD uses volumeDown below 50% and volumeUp at 50%+', (
      tester,
    ) async {
      setTestWindowSize(tester, TestWindowSizes.landscape);
      final platform = _FakePlatformPlayer(
        configuration: const PlayerConfiguration(),
      );
      late MediaKitPlayerEngine engine;
      await tester.pumpWidget(
        _wrapViewport(
          platformPlayer: platform,
          onEngine: (value) => engine = value,
        ),
      );
      await tester.pump();
      await engine.setUserVolume(35);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();

      final hud = find.byKey(const Key('player_volume_hud'));
      expect(hud, findsOneWidget);
      final lowGlyph = tester
          .widget<PixelIcon>(
            find.descendant(of: hud, matching: find.byType(PixelIcon)),
          )
          .glyph;
      expect(lowGlyph, PixelGlyph.volumeDown);

      await engine.setUserVolume(50);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      final highGlyph = tester
          .widget<PixelIcon>(
            find.descendant(of: hud, matching: find.byType(PixelIcon)),
          )
          .glyph;
      expect(highGlyph, PixelGlyph.volumeUp);
    });

    testWidgets('leave the keys to the open episodes, but Escape', (
      tester,
    ) async {
      setTestWindowSize(tester, TestWindowSizes.landscape);
      final platformPlayer = _FakePlatformPlayer(
        configuration: const PlayerConfiguration(),
      );
      await tester.pumpWidget(
        _wrapViewport(
          platformPlayer: platformPlayer,
          chrome: chrome(
            episodes: (context, close) => const Text('Episode list'),
          ),
        ),
      );
      await tester.pump();
      platformPlayer.emitDuration(const Duration(minutes: 24));
      platformPlayer.emitPosition(const Duration(minutes: 5));
      await _deliverPlayerEvent(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
      await tester.pumpAndSettle();

      for (final key in const [
        LogicalKeyboardKey.arrowRight,
        LogicalKeyboardKey.arrowLeft,
        LogicalKeyboardKey.arrowUp,
        LogicalKeyboardKey.arrowDown,
        LogicalKeyboardKey.keyL,
        LogicalKeyboardKey.keyM,
      ]) {
        await tester.sendKeyEvent(key);
      }
      expect(platformPlayer.seeks, isEmpty);
      expect(platformPlayer.volumes, isEmpty);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Episode list'), findsNothing);
    });

    testWidgets('step from the resume position while the file starts', (
      tester,
    ) async {
      late _FakePlatformPlayer platformPlayer;
      await tester.pumpWidget(
        _wrapViewport(
          playerBuilder: (configuration) {
            platformPlayer = _FakePlatformPlayer(configuration: configuration);
            return Player(platformPlayer: platformPlayer);
          },
          firstFrameFuture: Completer<void>().future,
          chrome: chrome(),
          startPosition: const Duration(minutes: 10),
        ),
      );
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      platformPlayer.emitDuration(const Duration(minutes: 24));
      await _deliverPlayerEvent(tester);

      expect(
        platformPlayer.seeks.last,
        const Duration(minutes: 10, seconds: 10),
      );
    });

    group('Space', () {
      Future<_FakePlatformPlayer> playing(WidgetTester tester) async {
        setTestWindowSize(tester, TestWindowSizes.landscape);
        final platformPlayer = _FakePlatformPlayer(
          configuration: const PlayerConfiguration(),
        );
        await tester.pumpWidget(
          _wrapViewport(platformPlayer: platformPlayer, chrome: chrome()),
        );
        await tester.pump();
        platformPlayer
          ..emitDuration(const Duration(minutes: 24))
          ..emitPlaying(true);
        await _deliverPlayerEvent(tester);
        return platformPlayer;
      }

      Finder fastForwardPlate() =>
          find.byKey(const Key('player_fast_forward_plate'));

      testWidgets('held plays at 2x until let go, without pausing', (
        tester,
      ) async {
        final platformPlayer = await playing(tester);

        await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
        await tester.pump(PlayerImmersiveControls.spaceHoldDelay);
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.space);
        await tester.pump();
        expect(platformPlayer.rates, [2]);
        expect(
          find.descendant(of: fastForwardPlate(), matching: find.text('2×')),
          findsOneWidget,
        );

        await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
        await tester.pump();
        expect(platformPlayer.rates, [2, 1]);
        expect(fastForwardPlate(), findsNothing);
        expect(platformPlayer.state.playing, isTrue);
        expect(platformPlayer.volumes, isEmpty);
      });

      testWidgets('tapped plays or pauses as it is let go', (tester) async {
        final platformPlayer = await playing(tester);

        await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
        expect(platformPlayer.state.playing, isTrue);
        await tester.pump(const Duration(milliseconds: 100));
        await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        expect(platformPlayer.state.playing, isFalse);

        await tester.pump(PlayerImmersiveControls.spaceHoldDelay);
        expect(platformPlayer.rates, isEmpty);
      });

      testWidgets('held while paused only plays as it is let go', (
        tester,
      ) async {
        final platformPlayer = await playing(tester);
        platformPlayer.emitPlaying(false);
        await _deliverPlayerEvent(tester);

        await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
        await tester.pump(PlayerImmersiveControls.spaceHoldDelay * 2);
        expect(platformPlayer.rates, isEmpty);
        expect(platformPlayer.state.playing, isFalse);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
        await tester.pump();
        expect(platformPlayer.state.playing, isTrue);
      });

      testWidgets('held as the window loses the focus goes back to speed', (
        tester,
      ) async {
        final platformPlayer = await playing(tester);

        await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
        await tester.pump(PlayerImmersiveControls.spaceHoldDelay);
        expect(platformPlayer.rates, [2]);

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        await tester.pump();
        expect(platformPlayer.rates, [2, 1]);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
        expect(platformPlayer.state.playing, isTrue);
        expect(platformPlayer.volumes, isEmpty);
      });
    });

    testWidgets('switch the window to full screen and back, also when the '
        'player goes away', (tester) async {
      var entered = 0;
      var exited = 0;
      await tester.pumpWidget(
        _wrapViewport(
          chrome: chrome(),
          enterNativeFullscreen: () async => entered++,
          exitNativeFullscreen: () async => exited++,
        ),
      );
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.pump();
      expect(entered, 1);
      expect(find.bySemanticsLabel('Exit full screen'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(exited, 1);

      await tester.tap(find.byKey(const Key('player_fullscreen_button')));
      await tester.pump();
      expect(entered, 2);

      await tester.pumpWidget(const SizedBox());
      expect(exited, 2);
    });

    testWidgets('hide with the cursor during playback until the pointer '
        'moves', (tester) async {
      final platformPlayer = _FakePlatformPlayer(
        configuration: const PlayerConfiguration(),
      );
      await tester.pumpWidget(
        _wrapViewport(platformPlayer: platformPlayer, chrome: chrome()),
      );
      await tester.pump();
      double opacity() => tester
          .widget<AnimatedOpacity>(
            find.byKey(const Key('player_immersive_controls')),
          )
          .opacity;

      await tester.pump(const Duration(seconds: 4));
      expect(opacity(), 1, reason: 'paused playback keeps the controls');

      platformPlayer.emitPlaying(true);
      await _deliverPlayerEvent(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(opacity(), 0);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(400, 300));
      await mouse.moveTo(const Offset(410, 300));
      await tester.pump();
      expect(opacity(), 1);
      await mouse.removePointer();
    });

    testWidgets('open the episodes in a drawer that Escape closes', (
      tester,
    ) async {
      setTestWindowSize(tester, TestWindowSizes.landscape);
      VoidCallback? closeDrawer;

      await tester.pumpWidget(
        _wrapViewport(
          chrome: chrome(
            episodes: (context, close) {
              closeDrawer = close;
              return const Text('Episode list');
            },
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.byKey(const Key('player_episodes_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('player_episodes_drawer')), findsOneWidget);
      expect(find.text('Episode list'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('player_episodes_drawer')), findsNothing);

      await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
      await tester.pumpAndSettle();
      expect(find.text('Episode list'), findsOneWidget);
      closeDrawer!();
      await tester.pumpAndSettle();
      expect(find.text('Episode list'), findsNothing);
    });

    testWidgets('keep focus and screen readers inside the open episodes', (
      tester,
    ) async {
      setTestWindowSize(tester, TestWindowSizes.landscape);
      final semantics = tester.ensureSemantics();

      await tester.pumpWidget(
        _wrapViewport(
          chrome: chrome(
            episodes: (context, close) => Column(
              children: [
                TextButton(onPressed: () {}, child: const Text('Episode 1')),
                TextButton(onPressed: () {}, child: const Text('Episode 2')),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      // What a screen reader can move through.
      Iterable<String> readable() => tester.semantics
          .simulatedAccessibilityTraversal()
          .map((node) => node.label);
      expect(readable(), contains('Audio & subtitles'));

      await tester.tap(find.byKey(const Key('player_episodes_button')));
      await tester.pumpAndSettle();
      final drawer = find.byKey(const Key('player_episodes_drawer'));
      bool focusInDrawer() {
        final focused = FocusManager.instance.primaryFocus?.context;
        return focused != null &&
            find
                .ancestor(of: find.byWidget(focused.widget), matching: drawer)
                .evaluate()
                .isNotEmpty;
      }

      expect(readable(), isNot(contains('Audio & subtitles')));
      expect(readable(), contains('Episode 1'));
      for (var press = 0; press < 6; press++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        expect(focusInDrawer(), isTrue, reason: 'Tab press ${press + 1}');
      }

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(drawer, findsNothing);
      expect(readable(), contains('Audio & subtitles'));
      semantics.dispose();
    });

    testWidgets('offer to skip the opening above the timeline', (tester) async {
      setTestWindowSize(tester, TestWindowSizes.landscape);
      final platformPlayer = _FakePlatformPlayer(
        configuration: const PlayerConfiguration(),
      );
      platformPlayer.nativeProperties.addAll({
        'chapter-list/count': '2',
        'chapter-list/0/title': 'Opening',
        'chapter-list/0/time': '0.000000',
        'chapter-list/1/title': 'Part A',
        'chapter-list/1/time': '90.000000',
      });
      await tester.pumpWidget(
        _wrapViewport(platformPlayer: platformPlayer, chrome: chrome()),
      );
      await tester.pump();
      platformPlayer.emitDuration(const Duration(minutes: 24));
      platformPlayer.emitPlaying(true);
      platformPlayer.emitPosition(const Duration(seconds: 10));
      await _deliverPlayerEvent(tester);

      expect(find.text('Skip opening'), findsOneWidget);
      await tester.tap(find.byKey(_skipSegmentButton));
      await tester.pump();
      expect(platformPlayer.seeks.last, const Duration(seconds: 90));
    });

    testWidgets('put the startup spinner in place of the play button', (
      tester,
    ) async {
      setTestWindowSize(tester, TestWindowSizes.landscape);
      final firstFrame = Completer<void>();
      await tester.pumpWidget(
        _wrapViewport(firstFrameFuture: firstFrame.future, chrome: chrome()),
      );
      await tester.pump();

      expect(find.text('Buffering'), findsOneWidget);
      expect(find.byKey(const Key('player_play_pause_button')), findsNothing);

      firstFrame.complete();
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('player_buffering_spinner')), findsNothing);
      expect(find.byKey(const Key('player_play_pause_button')), findsOneWidget);
    });

    testWidgets('show a notice with its action above the timeline', (
      tester,
    ) async {
      setTestWindowSize(tester, TestWindowSizes.landscape);
      var actions = 0;
      await tester.pumpWidget(
        _wrapViewport(
          chrome: chrome(
            notice: PlayerNotice(
              message: 'Resumed from 2:22',
              actionLabel: 'Start over',
              onAction: () => actions++,
              onTimeout: () {},
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Resumed from 2:22'), findsOneWidget);
      await tester.tap(find.byKey(const Key('player_notice_action')));
      expect(actions, 1);
    });

    testWidgets('count a notice put in place of one that ran out afresh', (
      tester,
    ) async {
      setTestWindowSize(tester, TestWindowSizes.landscape);
      final timedOut = <String>[];
      PlayerNotice notice(String name) => PlayerNotice(
        message: name,
        actionLabel: 'Undo',
        onAction: () {},
        timeout: const Duration(seconds: 4),
        onTimeout: () => timedOut.add(name),
      );
      final resume = notice('Resumed from 2:22');
      await tester.pumpWidget(_wrapViewport(chrome: chrome(notice: resume)));
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));
      expect(timedOut, ['Resumed from 2:22']);

      // The mark notice waited behind it, and takes its place.
      final mark = notice('Episode 11 marked');
      await tester.pumpWidget(_wrapViewport(chrome: chrome(notice: mark)));
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));

      expect(timedOut, ['Resumed from 2:22', 'Episode 11 marked']);
    });

    for (final (platform, input, size, textScale) in const [
      (TargetPlatform.windows, PlayerInputMode.pointer, Size(1280, 720), 1.0),
      (TargetPlatform.android, PlayerInputMode.touch, Size(844, 390), 1.0),
      (TargetPlatform.iOS, PlayerInputMode.touch, Size(844, 390), 1.0),
      (TargetPlatform.iOS, PlayerInputMode.touch, Size(480, 320), 2.0),
    ]) {
      testWidgets(
        'keeps the notice clear of controls and title on $platform at $textScale',
        (tester) async {
          setTestWindowSize(tester, size);
          tester.platformDispatcher.textScaleFactorTestValue = textScale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final platformPlayer = _FakePlatformPlayer(
            configuration: const PlayerConfiguration(),
          );
          await tester.pumpWidget(
            _wrapViewport(
              platformPlayer: platformPlayer,
              input: input,
              theme: buildAppTheme(
                brightness: Brightness.dark,
              ).copyWith(platform: platform),
              chrome: chrome(
                notice: PlayerNotice(
                  message: 'Resumed from 2:22',
                  actionLabel: 'Start over',
                  onAction: () {},
                  onTimeout: () {},
                ),
              ),
              next: PlayerNextFile(title: 'Episode 12', play: () {}),
            ),
          );
          await tester.pump();
          platformPlayer.emitDuration(const Duration(minutes: 24));
          platformPlayer.emitPosition(const Duration(seconds: 40));
          platformPlayer.emitPlaying(true);
          await _deliverPlayerEvent(tester);
          await tester.pump(const Duration(milliseconds: 300));

          Rect noticeRect() =>
              tester.getRect(find.byKey(const Key('player_notice')));
          Rect playRect() =>
              tester.getRect(find.byKey(const Key('player_play_pause_button')));
          expect(
            noticeRect().overlaps(
              tester.getRect(
                find.byKey(const Key('player_skip_forward_button')),
              ),
            ),
            isFalse,
          );

          platformPlayer.emitPosition(const Duration(minutes: 22));
          await _deliverPlayerEvent(tester);
          await tester.pump(const Duration(milliseconds: 300));
          final next = tester.getRect(
            find.byKey(const Key('player_next_file_button')),
          );
          expect(noticeRect().overlaps(next), isFalse);
          expect(
            noticeRect().overlaps(playRect()),
            isFalse,
            reason: 'Playing: notice ${noticeRect()}, play ${playRect()}',
          );

          platformPlayer.emitPlaying(false);
          await _deliverPlayerEvent(tester);
          await tester.pump(const Duration(milliseconds: 300));
          await tester.pump();
          expect(
            noticeRect().overlaps(
              tester.getRect(find.byKey(const Key('player_title_block'))),
            ),
            isFalse,
          );
          expect(
            noticeRect().overlaps(playRect()),
            isFalse,
            reason: 'Paused: notice ${noticeRect()}, play ${playRect()}',
          );
          final action = find.byKey(const Key('player_notice_action'));
          expect(
            action.hitTestable(),
            findsOneWidget,
            reason:
                'Paused: notice ${noticeRect()}, action ${tester.getRect(action)}',
          );
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets('open the tracks and keep the controls '
        'while open', (tester) async {
      setTestWindowSize(tester, TestWindowSizes.landscape);
      final platformPlayer = _FakePlatformPlayer(
        configuration: const PlayerConfiguration(),
      );
      await tester.pumpWidget(
        _wrapViewport(platformPlayer: platformPlayer, chrome: chrome()),
      );
      await tester.pump();
      platformPlayer.emitPlaying(true);
      await _deliverPlayerEvent(tester);
      final semantics = tester.ensureSemantics();
      double opacity() => tester
          .widget<AnimatedOpacity>(
            find.byKey(const Key('player_immersive_controls')),
          )
          .opacity;
      // The open panel hides the button from screen readers, so this asks
      // what the button says of itself.
      bool shownOpen() =>
          tester
              .widget<Semantics>(
                find.descendant(
                  of: find.byKey(const Key('player_tracks_button')),
                  matching: find.byWidgetPredicate(
                    (widget) =>
                        widget is Semantics && widget.properties.button == true,
                  ),
                ),
              )
              .properties
              .selected ??
          false;

      await tester.tap(find.byKey(const Key('player_tracks_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byKey(const Key('player_popover')), findsOneWidget);
      expect(shownOpen(), isTrue, reason: 'its button shows it is open');

      // Long past the controls' idle time, they stay with the popover.
      await tester.pump(const Duration(seconds: 5));
      expect(opacity(), 1);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('player_popover')), findsNothing);
      expect(shownOpen(), isFalse);
      // Back in reach of screen readers, no longer selected.
      final readable = find.semantics.byLabel('Audio & subtitles').evaluate();
      expect(readable, contains(isSemantics(isButton: true)));
      expect(readable, everyElement(isNot(isSemantics(isSelected: true))));
      await tester.pump(const Duration(seconds: 3));
      expect(opacity(), 0);
      semantics.dispose();
    });

    testWidgets('keyboard shortcuts still work after clicking a control', (
      tester,
    ) async {
      setTestWindowSize(tester, TestWindowSizes.landscape);
      late _FakePlatformPlayer platformPlayer;
      await tester.pumpWidget(
        _wrapViewport(
          playerBuilder: (configuration) {
            platformPlayer = _FakePlatformPlayer(configuration: configuration);
            return Player(platformPlayer: platformPlayer);
          },
          chrome: chrome(),
        ),
      );
      await tester.pump();
      platformPlayer.emitDuration(const Duration(minutes: 24));
      await _deliverPlayerEvent(tester);

      final mute = find.byKey(const Key('player_mute_button'));
      await tester.tap(mute);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(platformPlayer.state.playing, isTrue);
    });

    testWidgets('Z toggles fit with a brief HUD and is ignored in the drawer', (
      tester,
    ) async {
      setTestWindowSize(tester, const Size(1280, 600));
      await tester.pumpWidget(
        _wrapViewport(
          chrome: chrome(episodes: (_, _) => const Text('Episode list')),
        ),
      );
      await tester.pumpAndSettle();
      expect(_videoZoom(tester), 1);

      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      await tester.pumpAndSettle();
      expect(_videoZoom(tester), moreOrLessEquals(1.2));
      expect(
        tester.getCenter(find.text('Fill screen')),
        const Offset(640, 300),
      );
      await tester.pump(const Duration(milliseconds: 900));
      expect(find.text('Fill screen'), findsNothing);

      await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
      await tester.pumpAndSettle();
      expect(find.text('Episode list'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      await tester.pumpAndSettle();
      expect(_videoZoom(tester), moreOrLessEquals(1.2));
      expect(find.byKey(const Key('player_fit_plate')), findsNothing);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      await tester.pumpAndSettle();
      expect(_videoZoom(tester), 1);
      expect(find.text('Fit to screen'), findsOneWidget);
    });

    testWidgets('keep waiting on screen until the first frame, also when '
        'the file header already made playback ready', (tester) async {
      final firstFrameCompleter = Completer<void>();
      final platformPlayer = _FakePlatformPlayer(
        configuration: const PlayerConfiguration(),
      );
      await tester.pumpWidget(
        _wrapViewport(
          platformPlayer: platformPlayer,
          firstFrameFuture: firstFrameCompleter.future,
          chrome: chrome(),
        ),
      );
      await tester.pump();

      platformPlayer.emitDuration(const Duration(minutes: 24));
      platformPlayer.emitTracks(
        const Tracks(
          video: [
            VideoTrack('auto', null, null),
            VideoTrack('no', null, null),
            VideoTrack('1', 'Main Video', 'jpn'),
          ],
        ),
      );
      await tester.pump();

      expect(find.byKey(const Key('player_startup_label')), findsOneWidget);
      expect(find.byKey(const Key('player_buffering_spinner')), findsOneWidget);
      expect(find.byKey(const Key('player_play_pause_button')), findsNothing);

      firstFrameCompleter.complete();
      await tester.pump();
      await tester.pump();

      expect(find.byKey(const Key('player_startup_label')), findsNothing);
      expect(find.byKey(const Key('player_play_pause_button')), findsOneWidget);
    });

    testWidgets('switch the time left to the position and length on a '
        'click', (tester) async {
      setTestWindowSize(tester, TestWindowSizes.landscape);
      late _FakePlatformPlayer platformPlayer;
      await tester.pumpWidget(
        _wrapViewport(
          playerBuilder: (configuration) {
            platformPlayer = _FakePlatformPlayer(configuration: configuration);
            return Player(platformPlayer: platformPlayer);
          },
          chrome: chrome(),
        ),
      );
      await tester.pump();
      String timeText() =>
          tester.widget<Text>(find.byKey(const Key('player_time_left'))).data!;

      // Before duration arrives, placeholders replace 0:00 in both modes.
      expect(timeText(), '--:--');
      await tester.tap(find.byKey(const Key('player_time_toggle')));
      await tester.pump();
      expect(timeText(), '--:-- / --:--');
      await tester.tap(find.byKey(const Key('player_time_toggle')));
      await tester.pump();
      expect(timeText(), '--:--');

      platformPlayer.emitDuration(const Duration(minutes: 24));
      platformPlayer.emitPosition(const Duration(minutes: 4));
      await _deliverPlayerEvent(tester);

      expect(timeText(), '−20:00');

      await tester.tap(find.byKey(const Key('player_time_toggle')));
      await tester.pump();
      expect(timeText(), '4:00 / 24:00');

      await tester.tap(find.byKey(const Key('player_time_toggle')));
      await tester.pump();
      expect(timeText(), '−20:00');
    });

    testWidgets('show the stats only when asked for or when they explain '
        'a problem', (tester) async {
      setTestWindowSize(tester, TestWindowSizes.landscape);
      final repository = _LateStatsPlayerRepository();
      await tester.pumpWidget(
        _wrapViewport(
          platformPlayer: _FakePlatformPlayer(
            configuration: const PlayerConfiguration(),
          ),
          firstFrameFuture: Future<void>.value(),
          repository: repository,
          chrome: chrome(),
        ),
      );
      await tester.pump();

      repository.emitStat(
        const PlayerPlaybackStats(
          downloadRateBytesPerSecond: 3 * 1024 * 1024,
          appMemoryBytes: null,
          activePeers: 8,
          bufferSeconds: 30,
          bufferPieces: 30,
          readaheadWindow: 30,
          isTorrent: true,
        ),
      );
      await tester.pump();
      expect(find.text('3.0 MB/s'), findsNothing);

      playerDetailedStatsEnabled.value = true;
      addTearDown(() => playerDetailedStatsEnabled.value = false);
      await tester.pump();
      expect(find.text('3.0 MB/s'), findsOneWidget);

      repository.finishCancel();
    });

    testWidgets('raise subtitles before the titles show and lower them '
        'after the titles hide', (tester) async {
      setTestWindowSize(tester, TestWindowSizes.landscape);
      final platformPlayer = _FakePlatformPlayer(
        configuration: const PlayerConfiguration(),
      );
      await tester.pumpWidget(
        _wrapViewport(platformPlayer: platformPlayer, chrome: chrome()),
      );
      await tester.pumpAndSettle();
      int subtitlePosition() =>
          int.parse(platformPlayer.nativeProperties['sub-pos']!);

      platformPlayer.emitPlaying(true);
      await _deliverPlayerEvent(tester);
      await tester.pump(const Duration(milliseconds: 300));
      final aboveBar = subtitlePosition();

      platformPlayer.emitPlaying(false);
      await _deliverPlayerEvent(tester);
      final aboveTitles = subtitlePosition();
      expect(aboveTitles, lessThan(aboveBar), reason: 'rises at once');

      platformPlayer.emitPlaying(true);
      await _deliverPlayerEvent(tester);
      await tester.pump(const Duration(milliseconds: 100));
      expect(subtitlePosition(), aboveTitles, reason: 'titles still shown');
      await tester.pump(const Duration(milliseconds: 150));
      expect(subtitlePosition(), aboveBar);
    });

    testWidgets('keeps the mute label accessible while hovered', (
      tester,
    ) async {
      setTestWindowSize(tester, TestWindowSizes.landscape);
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(_wrapViewport(chrome: chrome()));
      await tester.pump();

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(
        tester.getCenter(find.byKey(const Key('player_mute_button'))),
      );
      await tester.pump(const Duration(seconds: 2));

      expect(
        find.bySemanticsLabel('Mute'),
        findsOneWidget,
        reason: 'screen readers keep the label',
      );
      await mouse.removePointer();
      semantics.dispose();
    });

    testWidgets('show the titles only while paused', (tester) async {
      final platformPlayer = _FakePlatformPlayer(
        configuration: const PlayerConfiguration(),
      );
      await tester.pumpWidget(
        _wrapViewport(platformPlayer: platformPlayer, chrome: chrome()),
      );
      await tester.pump();
      expect(find.byKey(const Key('player_title_block')), findsOneWidget);

      platformPlayer.emitPlaying(true);
      await _deliverPlayerEvent(tester);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('player_title_block')), findsNothing);
      expect(find.byKey(const Key('player_seek_bar')), findsOneWidget);

      platformPlayer.emitPlaying(false);
      await _deliverPlayerEvent(tester);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('player_title_block')), findsOneWidget);
    });

    testWidgets('move subtitles drawn by mpv above the visible controls', (
      tester,
    ) async {
      setTestWindowSize(tester, TestWindowSizes.landscape);
      final platformPlayer = _FakePlatformPlayer(
        configuration: const PlayerConfiguration(),
      );
      await tester.pumpWidget(
        _wrapViewport(platformPlayer: platformPlayer, chrome: chrome()),
      );
      await tester.pump();
      // The height settles before the subtitles move.
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();

      final lifted = int.parse(platformPlayer.nativeProperties['sub-pos']!);
      expect(lifted, lessThan(100));
      expect(lifted, greaterThan(50));

      platformPlayer.emitPlaying(true);
      await _deliverPlayerEvent(tester);
      await tester.pump(const Duration(seconds: 3));
      // They come down once the controls have faded.
      await tester.pump(const Duration(milliseconds: 250));
      expect(platformPlayer.nativeProperties['sub-pos'], '100');
    });

    testWidgets('move subtitles drawn by Flutter above the visible controls '
        'too', (tester) async {
      setTestWindowSize(tester, TestWindowSizes.landscape);
      // Without libass, media_kit draws the subtitles in a SubtitleView.
      final platformPlayer = _FakePlatformPlayer(
        configuration: const PlayerConfiguration(libass: false),
      );
      await tester.pumpWidget(
        _wrapViewport(
          platformPlayer: platformPlayer,
          chrome: chrome(),
          realVideoSurface: true,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();

      double subtitleBottom() => tester
          .state<SubtitleViewState>(find.byType(SubtitleView))
          .padding
          .bottom;
      final seekBar = tester.getRect(find.byKey(const Key('player_seek_bar')));
      final view = tester.getRect(find.byType(SubtitleView));
      expect(
        view.bottom - subtitleBottom(),
        lessThanOrEqualTo(seekBar.top),
        reason: 'the subtitles stand above the timeline',
      );

      platformPlayer.emitPlaying(true);
      await _deliverPlayerEvent(tester);
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 250));
      expect(
        subtitleBottom(),
        tester
            .widget<SubtitleView>(find.byType(SubtitleView))
            .configuration
            .padding
            .bottom,
        reason: 'they come down once the controls have faded',
      );
    });

    testWidgets('retry a failed start over visible controls, with no centre '
        'buttons, and the back button still works', (tester) async {
      setTestWindowSize(tester, TestWindowSizes.landscape);
      final firstFrame = Completer<void>();
      late _FakePlatformPlayer platformPlayer;
      var backs = 0;
      await tester.pumpWidget(
        _wrapViewport(
          playerBuilder: (configuration) {
            platformPlayer = _FakePlatformPlayer(configuration: configuration);
            return Player(platformPlayer: platformPlayer);
          },
          firstFrameFuture: firstFrame.future,
          chrome: chrome(onBack: () => backs++),
        ),
      );
      await tester.pump();
      // Playing hides the controls after a few seconds; the pointer brings
      // them back over the failure.
      platformPlayer.emitPlaying(true);
      await _deliverPlayerEvent(tester);
      await tester.pump(const Duration(seconds: 4));
      firstFrame.completeError(StateError('no first frame'));
      await tester.pump();

      double controlsOpacity() => tester
          .widget<AnimatedOpacity>(
            find.byKey(const Key('player_immersive_controls')),
          )
          .opacity;
      expect(find.text('Unable to start playback.'), findsOneWidget);
      // mpv is paused behind the failure, so the controls come up with it.
      await _deliverPlayerEvent(tester);
      expect(controlsOpacity(), 1);

      expect(find.byKey(const Key('player_play_pause_button')), findsNothing);
      expect(find.byKey(const Key('player_immersive_tap_layer')), findsNothing);
      expect(find.byKey(const Key('player_buffering_spinner')), findsNothing);

      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'player_immersive_controls',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      expect(platformPlayer.state.playing, isFalse);
      expect(platformPlayer.volumes, isEmpty);

      expect(platformPlayer.openCount, 1);
      await tester.tap(find.widgetWithText(FilledButton, 'Try again'));
      await tester.pump();
      expect(platformPlayer.openCount, 2, reason: 'retry opens the stream');

      await tester.tap(find.byKey(const Key('player_back_button')));
      expect(backs, 1);
    });
  });

  group('touch controls', () {
    const phone = Size(844, 390);
    PlayerChrome chrome({PlayerEpisodesBuilder? episodes}) => PlayerChrome(
      title: 'Episode 11',
      overline: 'Frieren',
      details: '[SubsPlease] Frieren · 11 of 28',
      onBack: () {},
      episodes: episodes,
    );
    double opacity(WidgetTester tester) => tester
        .widget<AnimatedOpacity>(
          find.byKey(const Key('player_immersive_controls')),
        )
        .opacity;
    // Clear of the play button, in the middle third.
    final middle = Offset(phone.width / 2, 120);
    final left = Offset(phone.width * 0.2, 120);
    final right = Offset(phone.width * 0.8, 120);

    for (final size in const [phone, Size(1280, 800)]) {
      testWidgets('fit a ${size.width.toInt()}x${size.height.toInt()} screen '
          'with finger-sized buttons', (tester) async {
        setTestWindowSize(tester, size);
        await tester.pumpWidget(
          _wrapViewport(
            input: PlayerInputMode.touch,
            chrome: chrome(episodes: (context, close) => const SizedBox()),
            next: PlayerNextFile(title: 'Episode 12', play: () {}),
            brightness: _FakeScreenBrightness(0.5),
          ),
        );
        await tester.pump();

        expect(tester.takeException(), isNull);
        for (final key in const [
          'player_back_button',
          'player_play_pause_button',
          'player_next_file_button',
          'player_episodes_button',
          'player_tracks_button',
          'player_settings_button',
          'player_lock_button',
          'player_brightness_slider',
        ]) {
          final button = tester.getRect(find.byKey(Key(key)));
          expect(button.width, greaterThanOrEqualTo(48), reason: key);
          expect(button.height, greaterThanOrEqualTo(48), reason: key);
          expect(button.left, greaterThanOrEqualTo(0), reason: key);
          expect(button.right, lessThanOrEqualTo(size.width), reason: key);
          expect(button.bottom, lessThanOrEqualTo(size.height), reason: key);
        }
        // The phone's own buttons and screen do these.
        expect(find.byKey(const Key('player_mute_button')), findsNothing);
        expect(find.byKey(const Key('player_fullscreen_button')), findsNothing);
      });
    }

    testWidgets('show and hide on a tap on the video, also while paused', (
      tester,
    ) async {
      setTestWindowSize(tester, phone);
      final platformPlayer = _FakePlatformPlayer(
        configuration: const PlayerConfiguration(),
      );
      await tester.pumpWidget(
        _wrapViewport(
          platformPlayer: platformPlayer,
          input: PlayerInputMode.touch,
          chrome: chrome(),
        ),
      );
      await tester.pump();
      expect(opacity(tester), 1, reason: 'paused');

      await tester.tapAt(middle);
      await tester.pump();
      expect(opacity(tester), 0, reason: 'hidden at once, though paused');
      expect(platformPlayer.state.playing, isFalse, reason: 'a tap only shows');

      await tester.tapAt(middle);
      await tester.pump();
      expect(opacity(tester), 1);

      platformPlayer.emitPlaying(true);
      await _deliverPlayerEvent(tester);
      await tester.pump(PlayerImmersiveControls.hideAfter);
      expect(opacity(tester), 0, reason: 'playing hides them');
      await tester.tapAt(middle);
      await tester.pump();
      expect(opacity(tester), 1);
    });

    testWidgets('stay a while longer after a touch on them', (tester) async {
      setTestWindowSize(tester, phone);
      final platformPlayer = _FakePlatformPlayer(
        configuration: const PlayerConfiguration(),
      );
      await tester.pumpWidget(
        _wrapViewport(
          platformPlayer: platformPlayer,
          input: PlayerInputMode.touch,
          chrome: chrome(),
        ),
      );
      await tester.pump();
      platformPlayer.emitPlaying(true);
      await _deliverPlayerEvent(tester);

      await tester.pump(const Duration(seconds: 2));
      await tester.tap(find.byKey(const Key('player_time_toggle')));
      await tester.pump(const Duration(seconds: 2));
      expect(opacity(tester), 1, reason: 'the touch restarted the wait');

      await tester.pump(const Duration(milliseconds: 1100));
      expect(opacity(tester), 0);
    });

    testWidgets('stay while a finger drags along the timeline', (tester) async {
      setTestWindowSize(tester, phone);
      final platformPlayer = _FakePlatformPlayer(
        configuration: const PlayerConfiguration(),
      );
      await tester.pumpWidget(
        _wrapViewport(
          platformPlayer: platformPlayer,
          input: PlayerInputMode.touch,
          chrome: chrome(),
        ),
      );
      await tester.pump();
      platformPlayer.emitDuration(const Duration(minutes: 24));
      platformPlayer.emitPlaying(true);
      await _deliverPlayerEvent(tester);

      final drag = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('player_seek_bar'))),
      );
      await drag.moveBy(const Offset(40, 0));
      await tester.pump(const Duration(seconds: 5));
      expect(opacity(tester), 1);

      await drag.up();
      await tester.pump(PlayerImmersiveControls.hideAfter);
      await tester.pump();
      expect(opacity(tester), 0);
    });

    testWidgets('leave full screen to the phone: no double tap, no F key', (
      tester,
    ) async {
      setTestWindowSize(tester, phone);
      var entered = 0;
      await tester.pumpWidget(
        _wrapViewport(
          input: PlayerInputMode.touch,
          chrome: chrome(),
          enterNativeFullscreen: () async => entered++,
        ),
      );
      await tester.pump();

      await tester.tapAt(middle);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(middle);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.pump();

      expect(entered, 0);
    });

    testWidgets('keep clear of a camera cutout at the side', (tester) async {
      setTestWindowSize(tester, phone);
      tester.view.padding = const FakeViewPadding(left: 60, right: 30);
      await tester.pumpWidget(
        _wrapViewport(input: PlayerInputMode.touch, chrome: chrome()),
      );
      await tester.pump();

      expect(
        tester.getRect(find.byKey(const Key('player_back_button'))).left,
        greaterThanOrEqualTo(60),
      );
      expect(
        tester.getRect(find.byKey(const Key('player_seek_bar'))).left,
        greaterThanOrEqualTo(60 + 24),
      );
      expect(
        tester.getRect(find.byKey(const Key('player_settings_button'))).right,
        lessThanOrEqualTo(phone.width - 30),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('open the tracks as a popover of their button on a phone '
        'held sideways', (tester) async {
      setTestWindowSize(tester, phone);
      await tester.pumpWidget(
        _wrapViewport(input: PlayerInputMode.touch, chrome: chrome()),
      );
      await tester.pump();

      await tester.tap(find.byKey(const Key('player_tracks_button')));
      await tester.pumpAndSettle();

      final popover = find.byKey(const Key('player_popover'));
      expect(
        find.descendant(
          of: popover,
          matching: find.byType(PlayerTrackSelectorSheet),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('change the speed from the settings', (tester) async {
      setTestWindowSize(tester, phone);
      final platformPlayer = _FakePlatformPlayer(
        configuration: const PlayerConfiguration(),
      );
      await tester.pumpWidget(
        _wrapViewport(
          platformPlayer: platformPlayer,
          input: PlayerInputMode.touch,
          chrome: chrome(),
        ),
      );
      await tester.pump();

      await tester.tap(find.byKey(const Key('player_settings_button')));
      await tester.pumpAndSettle();
      expect(find.text('Playback speed'), findsOneWidget);
      expect(find.text('Subtitle appearance'), findsOneWidget);

      await tester.tap(find.text('1.5×'));
      await tester.pump();
      expect(platformPlayer.rates, [1.5]);
    });

    testWidgets('close the open episodes on back before leaving', (
      tester,
    ) async {
      setTestWindowSize(tester, phone);
      var leaves = 0;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'SystemNavigator.pop') leaves++;
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await tester.pumpWidget(
        _wrapViewport(
          input: PlayerInputMode.touch,
          chrome: chrome(
            episodes: (context, close) => const Text('Episode list'),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.byKey(const Key('player_episodes_button')));
      await tester.pumpAndSettle();
      expect(find.text('Episode list'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Episode list'), findsNothing);
      expect(leaves, 0, reason: 'the player stays');

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(leaves, 1);
    });

    Future<_FakePlatformPlayer> playerAt(
      WidgetTester tester, {
      bool playing = false,
    }) async {
      setTestWindowSize(tester, phone);
      final platformPlayer = _FakePlatformPlayer(
        configuration: const PlayerConfiguration(),
      );
      await tester.pumpWidget(
        _wrapViewport(
          platformPlayer: platformPlayer,
          input: PlayerInputMode.touch,
          chrome: chrome(),
        ),
      );
      await tester.pump();
      platformPlayer
        ..emitDuration(const Duration(minutes: 24))
        ..emitPosition(const Duration(minutes: 5));
      if (playing) platformPlayer.emitPlaying(true);
      await _deliverPlayerEvent(tester);
      return platformPlayer;
    }

    Finder plate(String key) => find.byKey(Key(key));

    testWidgets('seek 10 s on a double tap at a side and 10 s more on each '
        'tap after, from where the taps began', (tester) async {
      final effects = recordHaptics();
      final platformPlayer = await playerAt(tester);

      await tester.tapAt(right);
      await tester.pump(const Duration(milliseconds: 100));
      expect(platformPlayer.seeks, isEmpty, reason: 'waits for a second tap');
      expect(effects, isEmpty);
      await tester.tapAt(right);
      await tester.pump();
      expect(platformPlayer.seeks, [const Duration(minutes: 5, seconds: 10)]);
      expect(
        find.descendant(
          of: plate('player_seek_streak_plate'),
          matching: find.text('+10'),
        ),
        findsOneWidget,
      );

      // The player has not caught up; the row still counts from 5:00.
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tapAt(right);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tapAt(right);
      await tester.pump();
      expect(
        platformPlayer.seeks.last,
        const Duration(minutes: 5, seconds: 30),
      );
      expect(find.text('+30'), findsOneWidget);
      expect(effects, List.filled(3, HapticsType.light));

      await tester.pump(const Duration(milliseconds: 700));
      expect(plate('player_seek_streak_plate'), findsNothing);
      expect(opacity(tester), 1, reason: 'seeking left the controls alone');

      await tester.tapAt(left);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tapAt(left);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tapAt(left);
      await tester.pump();
      expect(
        platformPlayer.seeks.last,
        const Duration(minutes: 4, seconds: 40),
      );
      expect(find.text('−20'), findsOneWidget);
      expect(effects, List.filled(5, HapticsType.light));
      await tester.pump(const Duration(milliseconds: 700));

      platformPlayer.emitPosition(const Duration(seconds: 5));
      await _deliverPlayerEvent(tester);
      await tester.tapAt(left);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tapAt(left);
      await tester.pump();
      expect(platformPlayer.seeks.last, Duration.zero);
      expect(effects, List.filled(6, HapticsType.light));
      await tester.tapAt(left);
      await tester.pump(const Duration(milliseconds: 700));
      expect(effects, List.filled(6, HapticsType.light));
    });

    testWidgets('answer a tap in the middle at once and one at a side after '
        'the wait for a second', (tester) async {
      final platformPlayer = await playerAt(tester);

      await tester.tapAt(middle);
      await tester.pump();
      expect(opacity(tester), 0, reason: 'the middle never waits');

      await tester.tapAt(right);
      await tester.pump();
      expect(opacity(tester), 0, reason: 'a side waits for a second tap');
      await tester.pump(kDoubleTapTimeout);
      await tester.pump();
      expect(opacity(tester), 1);

      // Two taps in the middle show and hide; they never seek.
      await tester.tapAt(middle);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tapAt(middle);
      await tester.pump(const Duration(milliseconds: 400));
      expect(opacity(tester), 1);
      expect(platformPlayer.seeks, isEmpty);
    });

    testWidgets('leave the screen edges to the system', (tester) async {
      final platformPlayer = await playerAt(tester, playing: true);
      tester.view.systemGestureInsets = const FakeViewPadding(
        left: 30,
        right: 30,
      );
      await tester.pump();
      final edge = Offset(phone.width - 10, 120);

      await tester.tapAt(edge);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tapAt(edge);
      await tester.pump(const Duration(milliseconds: 400));
      expect(platformPlayer.seeks, isEmpty);
      expect(opacity(tester), 1, reason: 'not even shown or hidden');

      final press = await tester.startGesture(edge);
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 100));
      await press.up();
      await tester.pump();
      expect(platformPlayer.rates, isEmpty);
    });

    testWidgets('play at 2x while a long press holds, only during playback', (
      tester,
    ) async {
      final effects = recordHaptics();
      final platformPlayer = await playerAt(tester);

      var press = await tester.startGesture(middle);
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 100));
      expect(platformPlayer.rates, isEmpty, reason: 'paused');
      expect(plate('player_fast_forward_plate'), findsNothing);
      expect(effects, isEmpty);
      await press.up();
      await tester.pump();

      platformPlayer.emitPlaying(true);
      await _deliverPlayerEvent(tester);
      press = await tester.startGesture(middle);
      await tester.pump(const Duration(milliseconds: 299));
      expect(effects, isEmpty);
      expect(platformPlayer.rates, isEmpty);
      await tester.pump(const Duration(milliseconds: 1));
      expect(platformPlayer.rates, [2]);
      expect(effects, [HapticsType.medium]);
      expect(
        find.descendant(
          of: plate('player_fast_forward_plate'),
          matching: find.text('2×'),
        ),
        findsOneWidget,
      );

      await press.up();
      await tester.pump();
      expect(platformPlayer.rates, [2, 1]);
      expect(plate('player_fast_forward_plate'), findsNothing);
      expect(platformPlayer.seeks, isEmpty);
      expect(effects, [HapticsType.medium]);
    });

    testWidgets('fill the screen on a pinch out and fit the video back on a '
        'pinch in', (tester) async {
      final effects = recordHaptics();
      double zoom() => _videoZoom(tester);
      // A 16:9 video on a wider phone grows by the shapes' ratio to fill it.
      const filled = (844 / 390) / (1920 / 1080);
      await playerAt(tester);
      expect(zoom(), 1);

      await _pinch(tester, middle, from: 40, to: 90);
      expect(find.text('Fill screen'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 125));
      expect(zoom(), inExclusiveRange(1, filled), reason: 'on its way');
      await tester.pump(const Duration(milliseconds: 150));
      expect(zoom(), moreOrLessEquals(filled));
      expect(
        tester.getRect(find.byType(SubtitleView)),
        Offset.zero & phone,
        reason: 'the subtitles stay whole on the screen',
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('player_video_zoom')),
          matching: find.byType(SubtitleView),
        ),
        findsNothing,
      );
      await tester.pump(const Duration(seconds: 1));
      expect(plate('player_fit_plate'), findsNothing);
      expect(effects, [HapticsType.light]);

      await _pinch(tester, middle, from: 40, to: 90);
      expect(effects, [HapticsType.light]);

      await _pinch(tester, middle, from: 100, to: 40);
      expect(find.text('Fit to screen'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 300));
      expect(zoom(), moreOrLessEquals(1));
      await tester.pump(const Duration(seconds: 1));
      expect(effects, [HapticsType.light, HapticsType.light]);
    });

    testWidgets('keep mpv subtitles on screen when a filled screen crops the '
        "video's bottom", (tester) async {
      final platformPlayer = await playerAt(tester, playing: true);
      platformPlayer.emitVideoSize(1920, 1080);
      await _deliverPlayerEvent(tester);
      await tester.pump(PlayerImmersiveControls.hideAfter);
      await tester.pump(const Duration(milliseconds: 250));
      expect(platformPlayer.nativeProperties['sub-pos'], '100');

      await _pinch(tester, middle, from: 40, to: 90);
      await tester.pump();
      // 16:9 across 844 dp is 475 dp tall: 42 dp of it below the screen.
      expect(platformPlayer.nativeProperties['sub-pos'], '91');

      await _pinch(tester, middle, from: 100, to: 40);
      await tester.pump();
      expect(platformPlayer.nativeProperties['sub-pos'], '100');
      await tester.pump(const Duration(seconds: 1));
    });

    Finder unlockPlate() => find.byKey(const Key('player_unlock_button'));

    testWidgets('lock the screen: no touch gets through and playback goes on '
        'until unlocked', (tester) async {
      final effects = recordHaptics();
      setTestWindowSize(tester, phone);
      final platformPlayer = _FakePlatformPlayer(
        configuration: const PlayerConfiguration(),
      );
      var restarts = 0;
      await tester.pumpWidget(
        _wrapViewport(
          platformPlayer: platformPlayer,
          input: PlayerInputMode.touch,
          chrome: PlayerChrome(
            title: 'Episode 11',
            onBack: () {},
            notice: PlayerNotice(
              message: 'Resuming from 5:00',
              actionLabel: 'Start over',
              onAction: () => restarts++,
              onTimeout: () {},
            ),
          ),
        ),
      );
      await tester.pump();
      platformPlayer
        ..emitDuration(const Duration(minutes: 24))
        ..emitPosition(const Duration(minutes: 5))
        ..emitPlaying(true);
      await _deliverPlayerEvent(tester);

      await tester.tap(find.byKey(const Key('player_lock_button')));
      await tester.pump();
      expect(opacity(tester), 0);
      expect(find.byKey(const Key('player_notice')), findsNothing);
      expect(unlockPlate(), findsNothing);
      expect(effects, [HapticsType.light]);

      await tester.tapAt(right);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tapAt(right);
      await tester.pump(const Duration(milliseconds: 400));
      final press = await tester.startGesture(middle);
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 100));
      await press.up();
      await tester.pump();
      expect(platformPlayer.seeks, isEmpty);
      expect(platformPlayer.rates, isEmpty);
      expect(platformPlayer.volumes, isEmpty);
      expect(platformPlayer.state.playing, isTrue, reason: 'it plays on');
      expect(opacity(tester), 0);
      expect(unlockPlate(), findsOneWidget, reason: 'a tap shows the way out');
      expect(effects, [HapticsType.light, HapticsType.warning]);

      await tester.pump(const Duration(seconds: 3));
      expect(unlockPlate(), findsNothing);

      await tester.tapAt(middle);
      await tester.pump();
      await tester.tap(unlockPlate());
      await tester.pump();
      expect(unlockPlate(), findsNothing);
      expect(opacity(tester), 1);
      await tester.tap(find.byKey(const Key('player_notice_action')));
      expect(restarts, 1);
      expect(effects, [
        HapticsType.light,
        HapticsType.warning,
        HapticsType.warning,
        HapticsType.light,
      ]);
    });

    testWidgets('only show the way to unlock on Back while locked', (
      tester,
    ) async {
      final effects = recordHaptics();
      setTestWindowSize(tester, phone);
      var leaves = 0;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'SystemNavigator.pop') leaves++;
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await tester.pumpWidget(
        _wrapViewport(input: PlayerInputMode.touch, chrome: chrome()),
      );
      await tester.pump();

      await tester.tap(find.byKey(const Key('player_lock_button')));
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(leaves, 0, reason: 'the player stays');
      expect(unlockPlate(), findsOneWidget);
      expect(effects, [HapticsType.light]);

      await tester.tap(unlockPlate());
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(leaves, 1);
    });

    testWidgets('let go of 2x when the screen locks', (tester) async {
      final platformPlayer = await playerAt(tester, playing: true);

      final press = await tester.startGesture(middle);
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 100));
      expect(platformPlayer.rates, [2]);

      await tester.tap(find.byKey(const Key('player_lock_button')));
      await tester.pump();
      expect(platformPlayer.rates, [2, 1]);
      await press.up();
      await tester.pump();
      expect(platformPlayer.rates, [2, 1]);
    });

    testWidgets('set the brightness from a slider at the left that keeps the '
        'controls while dragged, and give it back on leaving', (tester) async {
      setTestWindowSize(tester, phone);
      final brightness = _FakeScreenBrightness(0.5);
      final platformPlayer = _FakePlatformPlayer(
        configuration: const PlayerConfiguration(),
      );
      await tester.pumpWidget(
        _wrapViewport(
          platformPlayer: platformPlayer,
          input: PlayerInputMode.touch,
          chrome: chrome(),
          brightness: brightness,
        ),
      );
      await tester.pump();
      platformPlayer.emitPlaying(true);
      await _deliverPlayerEvent(tester);

      final slider = find.byKey(const Key('player_brightness_slider'));
      final track = tester.getRect(slider);
      expect(track.left, greaterThanOrEqualTo(0));
      expect(track.center.dx, lessThan(phone.width * 0.2), reason: 'at left');
      expect(
        track.bottom,
        lessThanOrEqualTo(
          tester.getRect(find.byKey(const Key('player_seek_bar'))).top,
        ),
      );
      expect(track.height, greaterThanOrEqualTo(48));

      final drag = await tester.startGesture(track.center);
      await drag.moveBy(const Offset(0, -20));
      await drag.moveBy(Offset(0, -track.height / 8));
      await tester.pump(const Duration(seconds: 5));
      expect(opacity(tester), 1, reason: 'the drag holds the controls');
      expect(
        brightness.values.last,
        closeTo(0.5 + (20 + track.height / 8) / (track.height - 14), 0.01),
      );
      await drag.up();
      await tester.pump(PlayerImmersiveControls.hideAfter);
      await tester.pump();
      expect(opacity(tester), 0);
      expect(brightness.resets, 0);

      await tester.pumpWidget(const SizedBox());
      expect(brightness.resets, 1);
    });

    testWidgets('brightness thumb stays in place at both ends', (tester) async {
      setTestWindowSize(tester, phone);
      final brightness = _FakeScreenBrightness(0);
      await tester.pumpWidget(
        _wrapViewport(
          input: PlayerInputMode.touch,
          chrome: chrome(),
          brightness: brightness,
        ),
      );
      await tester.pump();
      final track = tester.getRect(
        find.byKey(const Key('player_brightness_slider')),
      );

      for (final offset in [1.0, 7.0, 13.0]) {
        await tester.tapAt(Offset(track.center.dx, track.bottom - offset));
        await tester.pump();
      }
      expect(brightness.values, isEmpty);

      await tester.tapAt(Offset(track.center.dx, track.top + 7));
      await tester.pump();
      expect(brightness.values, [1]);
      for (final offset in [1.0, 7.0, 13.0]) {
        await tester.tapAt(Offset(track.center.dx, track.top + offset));
        await tester.pump();
      }
      expect(brightness.values, [1]);

      await tester.tapAt(Offset(track.center.dx, track.bottom - 7));
      await tester.pump();
      expect(brightness.values, [1, 0]);

      final drag = await tester.startGesture(
        Offset(track.center.dx, track.bottom - 1),
      );
      await drag.moveBy(const Offset(0, -20));
      await tester.pump();
      expect(brightness.values.last, closeTo(20 / (track.height - 14), 0.001));
      await drag.moveTo(Offset(track.center.dx, track.top - 10));
      await tester.pump();
      expect(brightness.values.last, 1);
      await drag.up();

      final reverse = await tester.startGesture(
        Offset(track.center.dx, track.top + 1),
      );
      await reverse.moveBy(const Offset(0, 20));
      await tester.pump();
      expect(
        brightness.values.last,
        closeTo(1 - 20 / (track.height - 14), 0.001),
      );
      await reverse.moveTo(Offset(track.center.dx, track.bottom + 10));
      await tester.pump();
      expect(brightness.values.last, 0);
      await reverse.up();
    });

    testWidgets('show no brightness slider without a control for it or with '
        'a pointer', (tester) async {
      setTestWindowSize(tester, phone);
      await tester.pumpWidget(
        _wrapViewport(input: PlayerInputMode.touch, chrome: chrome()),
      );
      await tester.pump();
      expect(find.byKey(const Key('player_brightness_slider')), findsNothing);

      await tester.pumpWidget(
        _wrapViewport(chrome: chrome(), brightness: _FakeScreenBrightness(1)),
      );
      await tester.pump();
      expect(find.byKey(const Key('player_brightness_slider')), findsNothing);
    });

    testWidgets('lock only by touch', (tester) async {
      setTestWindowSize(tester, TestWindowSizes.landscape);
      await tester.pumpWidget(_wrapViewport(chrome: chrome()));
      await tester.pump();
      expect(find.byKey(const Key('player_lock_button')), findsNothing);
    });
  });

  group('picture in picture', () {
    const button = Key('player_picture_in_picture_button');

    const iosChannel = MethodChannel('iris/test/ios_picture_in_picture');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    Future<void> iosEvent(String method, Map<String, Object?> values) =>
        messenger.handlePlatformMessage(
          iosChannel.name,
          iosChannel.codec.encodeMethodCall(
            MethodCall(method, {'handle': '42', ...values}),
          ),
          (_) {},
        );

    Future<
      ({
        IOSPictureInPicture window,
        _FakePlatformPlayer player,
        List<MethodCall> calls,
        MediaKitPlayerEngine engine,
      })
    >
    openIOS(
      WidgetTester tester, {
      bool refuses = false,
      Completer<bool>? entry,
      bool ready = true,
      Object? entryError,
      PlayerChrome chrome = _plainChrome,
    }) async {
      setTestWindowSize(tester, TestWindowSizes.landscape);
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(iosChannel, (call) async {
        calls.add(call);
        if (call.method == 'enter' && entryError != null) throw entryError;
        return switch (call.method) {
          'isSupported' || 'attachPlayer' => true,
          'enter' => entry?.future ?? !refuses,
          _ => null,
        };
      });
      addTearDown(() => messenger.setMockMethodCallHandler(iosChannel, null));
      final window = IOSPictureInPicture(channel: iosChannel);
      final player = _FakePlatformPlayer(
        configuration: const PlayerConfiguration(libass: false),
      );
      late MediaKitPlayerEngine engine;
      await tester.pumpWidget(
        _wrapViewport(
          platformPlayer: player,
          input: PlayerInputMode.touch,
          pictureInPicture: window,
          chrome: chrome,
          onEngine: (value) => engine = value,
          videoControllerBuilder: (player, configuration) =>
              _FakeVideoController(
                player: player,
                firstFrameFuture: Future.value(),
                ready: ready,
              ),
        ),
      );
      await tester.pump();
      player.emitDuration(const Duration(minutes: 24));
      player.emitPosition(const Duration(seconds: 24));
      player.emitPlaying(true);
      await _deliverPlayerEvent(tester);
      return (window: window, player: player, calls: calls, engine: engine);
    }

    testWidgets(
      'iOS uses the existing decoder, timeline and temporary native subtitles',
      (tester) async {
        final fixture = await openIOS(tester);
        final opens = fixture.player.openCount;
        await tester.tap(find.byKey(button));
        await tester.pump();
        expect(
          fixture.calls
              .firstWhere((call) => call.method == 'attachPlayer')
              .arguments,
          {'handle': '42'},
        );
        expect(
          fixture.calls
              .lastWhere((call) => call.method == 'setPlayback')
              .arguments,
          {'handle': '42', 'position': 24000, 'duration': 1440000, 'rate': 1.0},
        );
        expect(fixture.player.openCount, opens);
        expect(fixture.engine.pictureInPictureSubtitles, isTrue);
        expect(fixture.player.nativeProperties['sub-visibility'], 'yes');
        await iosEvent('modeChanged', {'active': true});
        await tester.pump();
        expect(find.byType(SubtitleView), findsNothing);
        await iosEvent('modeChanged', {'active': false, 'dismissed': false});
        await tester.pump();
        expect(fixture.engine.pictureInPictureSubtitles, isFalse);
        expect(fixture.player.nativeProperties['sub-visibility'], 'no');
        expect(fixture.player.pauseCount, 0);
        expect(find.byType(SubtitleView), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        expect(fixture.calls.last.method, 'clearPlayer');
      },
    );

    testWidgets(
      'iOS commands are absolute and seeks clamp before acknowledgement',
      (tester) async {
        final fixture = await openIOS(tester);
        await tester.tap(find.byKey(button));
        await tester.pump();
        await iosEvent('modeChanged', {'active': true});
        await iosEvent('setPlaying', {'playing': false});
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        await iosEvent('setPlaying', {'playing': false});
        await tester.pump();
        expect(fixture.player.pauseCount, 1);
        await iosEvent('setPlaying', {'playing': true});
        await tester.pump();
        expect(fixture.player.state.playing, isTrue);
        await iosEvent('seek', {'id': 1, 'milliseconds': -30000});
        await tester.pump();
        expect(fixture.player.seeks.last, Duration.zero);
        expect(fixture.calls.last.method, 'seekCompleted');
        expect(
          fixture.calls[fixture.calls.length - 2].arguments,
          containsPair('position', 0),
        );
        fixture.player.emitPosition(const Duration(minutes: 23, seconds: 55));
        await tester.pump();
        await iosEvent('seek', {'id': 2, 'milliseconds': 15000});
        await tester.pump();
        expect(fixture.player.seeks.last, const Duration(minutes: 24));
        expect(fixture.calls.last.arguments, {'handle': '42', 'id': 2});
        await fixture.player.setRate(1.5);
        await tester.pump();
        expect(fixture.calls.last.arguments, containsPair('rate', 1.5));
      },
    );

    testWidgets(
      'iOS rapid PiP skips accumulate and ignore stale pre-seek ticks',
      (tester) async {
        final fixture = await openIOS(tester);
        await tester.tap(find.byKey(button));
        await tester.pump();
        await iosEvent('modeChanged', {'active': true});

        // Two rapid +10 s taps while mpv still reports 0:24 accumulate to 0:44.
        await iosEvent('seek', {'id': 1, 'milliseconds': 10000});
        await tester.pump();
        expect(fixture.player.seeks.last, const Duration(seconds: 34));

        // A stale mpv tick near the pre-seek position must not snap PiP back.
        fixture.calls.clear();
        fixture.player.emitPosition(const Duration(seconds: 25));
        await tester.pump();
        expect(
          fixture.calls.where((call) => call.method == 'setPlayback'),
          isEmpty,
        );

        await iosEvent('seek', {'id': 2, 'milliseconds': 10000});
        await tester.pump();
        expect(fixture.player.seeks.last, const Duration(seconds: 44));
        expect(fixture.calls.last.arguments, {'handle': '42', 'id': 2});

        // Once mpv lands near the target, normal position ticks resume.
        fixture.calls.clear();
        fixture.player.emitPosition(const Duration(seconds: 45));
        await tester.pump();
        expect(
          fixture.calls
              .lastWhere((call) => call.method == 'setPlayback')
              .arguments,
          containsPair('position', 45000),
        );
      },
    );

    testWidgets('iOS keeps playing when hidden in PiP and pauses on Close', (
      tester,
    ) async {
      final fixture = await openIOS(tester);
      await tester.tap(find.byKey(button));
      await tester.pump();
      await iosEvent('modeChanged', {'active': true});
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump();
      expect(fixture.player.pauseCount, 0);
      await iosEvent('modeChanged', {'active': false, 'dismissed': true});
      await tester.pump();
      expect(fixture.player.pauseCount, 1);
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(fixture.player.state.playing, isFalse);
    });

    testWidgets(
      'iOS entry failure restores subtitles and shows the generic error',
      (tester) async {
        final fixture = await openIOS(tester, refuses: true);
        await tester.tap(find.byKey(button));
        await tester.pump();
        expect(fixture.engine.pictureInPictureSubtitles, isFalse);
        expect(fixture.player.nativeProperties['sub-visibility'], 'no');
        expect(find.text("Couldn’t open the mini player."), findsOneWidget);
      },
    );

    testWidgets('iOS disposal during entry clears the native session', (
      tester,
    ) async {
      final entry = Completer<bool>();
      final fixture = await openIOS(tester, entry: entry);
      await tester.tap(find.byKey(button));
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      entry.complete(true);
      await tester.pump();
      await iosEvent('modeChanged', {'active': true});
      await tester.pump();
      expect(fixture.window.active.value, isFalse);
      expect(fixture.calls.last.method, 'clearPlayer');
      expect(tester.takeException(), isNull);
    });

    testWidgets('iOS native errors restore the normal subtitle renderer', (
      tester,
    ) async {
      final fixture = await openIOS(
        tester,
        entryError: PlatformException(code: 'pip_audio_session'),
      );
      await tester.tap(find.byKey(button));
      await tester.pump();
      expect(fixture.engine.pictureInPictureSubtitles, isFalse);
      expect(fixture.player.nativeProperties['sub-visibility'], 'no');
      expect(find.text("Couldn’t open the mini player."), findsOneWidget);
    });

    testWidgets(
      'iOS acknowledges a failed seek so system controls do not hang',
      (tester) async {
        final fixture = await openIOS(tester);
        await tester.tap(find.byKey(button));
        await tester.pump();
        fixture.player.seekError = StateError('seek failed');
        await iosEvent('seek', {'id': 1, 'milliseconds': 15000});
        await tester.pump();
        expect(fixture.calls.last.method, 'seekCompleted');
        expect(fixture.calls.last.arguments, {'handle': '42', 'id': 1});
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('iOS entry times out cleanly before the native output exists', (
      tester,
    ) async {
      final fixture = await openIOS(tester, ready: false);
      await tester.tap(find.byKey(button));
      await tester.pump(const Duration(seconds: 4));
      expect(
        fixture.calls.where((call) => call.method == 'attachPlayer'),
        isEmpty,
      );
      expect(find.text("Couldn’t open the mini player."), findsOneWidget);
    });

    testWidgets(
      'iOS PiP hides the video surface and restores the player from the placeholder',
      (tester) async {
        var backs = 0;
        final fixture = await openIOS(
          tester,
          chrome: PlayerChrome(
            title: 'Episode 11',
            overline: 'Frieren',
            onBack: () => backs++,
          ),
        );

        await tester.tap(find.byKey(button));
        await tester.pump();
        await iosEvent('modeChanged', {'active': true});
        await tester.pump();

        expect(find.byKey(const Key('player_video_surface')), findsNothing);
        expect(
          find.byKey(const Key('player_video_surface'), skipOffstage: false),
          findsOneWidget,
        );
        expect(find.text('Playing in picture in picture'), findsOneWidget);
        expect(find.text('Frieren'), findsOneWidget);
        expect(find.text('Episode 11'), findsOneWidget);
        expect(find.byKey(const Key('player_seek_bar')), findsNothing);

        await tester.tap(
          find.byKey(const Key('player_picture_in_picture_restore')),
        );
        await tester.pump();
        expect(
          fixture.calls.lastWhere((call) => call.method == 'restore').arguments,
          {'handle': '42'},
        );

        await tester.tap(find.byKey(const Key('player_back_button')));
        await tester.pump();
        expect(backs, 1);

        await iosEvent('modeChanged', {'active': false, 'dismissed': false});
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byKey(const Key('player_video_surface')), findsOneWidget);
        expect(find.text('Playing in picture in picture'), findsNothing);
        expect(find.byKey(const Key('player_seek_bar')), findsOneWidget);
        expect(fixture.player.pauseCount, 0);
      },
    );

    testWidgets(
      'iOS PiP shows the failure card and Back instead of the placeholder',
      (tester) async {
        final fixture = await openIOS(tester);
        await tester.tap(find.byKey(button));
        await tester.pump();
        await iosEvent('modeChanged', {'active': true});
        await tester.pump();

        fixture.player
          ..emitError('tcp: Connection reset by peer')
          ..nativeProperties['idle-active'] = 'yes';
        await tester.pump(const Duration(seconds: 3));

        expect(
          find.text(
            'Couldn’t connect to the video server. Check your network or VPN.',
          ),
          findsOneWidget,
        );
        expect(find.text('Playing in picture in picture'), findsNothing);
        expect(find.byKey(const Key('player_back_button')), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'iOS PiP placeholder fits a compact landscape phone at large text',
      (tester) async {
        await openIOS(
          tester,
          chrome: PlayerChrome(
            title: 'Episode 11',
            overline: 'Frieren: Beyond Journey’s End',
            onBack: () {},
          ),
        );
        await tester.tap(find.byKey(button));
        await tester.pump();
        await iosEvent('modeChanged', {'active': true});
        await tester.pump();

        setTestWindowSize(tester, const Size(568, 320));
        tester.view.padding = const FakeViewPadding(
          left: 44,
          right: 44,
          bottom: 21,
        );
        tester.view.viewPadding = const FakeViewPadding(
          left: 44,
          right: 44,
          bottom: 21,
        );
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        addTearDown(tester.view.resetPadding);
        addTearDown(tester.view.resetViewPadding);
        await tester.pump();

        expect(find.text('Playing in picture in picture'), findsOneWidget);
        expect(
          find.byKey(const Key('player_picture_in_picture_restore')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('player_back_button')), findsOneWidget);
        final restore = tester.getRect(
          find.byKey(const Key('player_picture_in_picture_restore')),
        );
        final back = tester.getRect(
          find.byKey(const Key('player_back_button')),
        );
        expect(restore.overlaps(back), isFalse);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'iOS PiP keyboard ignores player shortcuts, keeps Tab traversal and restores on Escape',
      (tester) async {
        var backs = 0;
        final fixture = await openIOS(
          tester,
          chrome: PlayerChrome(
            title: 'Episode 11',
            onBack: () => backs++,
            episodes: (_, _) => const Text('Episodes list'),
          ),
        );
        await tester.tap(find.byKey(button));
        await tester.pump();
        await iosEvent('modeChanged', {'active': true});
        await tester.pump();

        await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
        await tester.pump();
        expect(find.text('Episodes list', skipOffstage: false), findsNothing);
        expect(fixture.player.pauseCount, 0);

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(backs, 1);
        expect(
          fixture.calls.where((call) => call.method == 'restore'),
          hasLength(1),
        );

        await tester.sendKeyDownEvent(LogicalKeyboardKey.escape);
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.escape);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.escape);
        await tester.pump();
        expect(
          fixture.calls.where((call) => call.method == 'restore'),
          hasLength(2),
        );
      },
    );

    Future<_FakePlatformPlayer> open(
      WidgetTester tester,
      PictureInPicture window, {
      ValueChanged<MediaKitPlayerEngine>? onEngine,
    }) async {
      setTestWindowSize(tester, TestWindowSizes.landscape);
      final platformPlayer = _FakePlatformPlayer(
        configuration: const PlayerConfiguration(),
      );
      await tester.pumpWidget(
        _wrapViewport(
          platformPlayer: platformPlayer,
          input: PlayerInputMode.touch,
          pictureInPicture: window,
          onEngine: onEngine,
        ),
      );
      await tester.pump();
      platformPlayer.emitPlaying(true);
      await _deliverPlayerEvent(tester);
      return platformPlayer;
    }

    testWidgets('go in from a button where the device has it', (tester) async {
      final window = _FakePictureInPicture();
      await open(tester, window);

      await tester.tap(find.byKey(button));
      await tester.pump();

      expect(window.enters, 1);
    });

    testWidgets('show no button without it', (tester) async {
      await open(tester, _FakePictureInPicture(supported: false));
      expect(find.byKey(button), findsNothing);

      await tester.pumpWidget(_wrapViewport(input: PlayerInputMode.touch));
      await tester.pump();
      expect(find.byKey(button), findsNothing);
    });

    testWidgets('say so when the system has it turned off', (tester) async {
      final window = _FakePictureInPicture(refuses: true);
      await open(tester, window);

      await tester.tap(find.byKey(button));
      await tester.pump();

      expect(
        find.text(
          'Picture in picture is turned off for Iris in system settings.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('show a Windows-specific error when compact mode is refused', (
      tester,
    ) async {
      final window = _FakeWindowsPictureInPicture(refuses: true);
      await open(tester, window);

      await tester.tap(find.byKey(button));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text("Couldn’t open the mini player."), findsOneWidget);
      expect(
        find.text(
          'Picture in picture is turned off for Iris in system settings.',
        ),
        findsNothing,
      );
    });

    testWidgets('show a Windows-specific error when compact mode throws', (
      tester,
    ) async {
      final window = _FakeWindowsPictureInPicture(
        enterError: PlatformException(code: 'native-failure'),
      );
      await open(tester, window);

      await tester.tap(find.byKey(button));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text("Couldn’t open the mini player."), findsOneWidget);
    });

    testWidgets('tell the window what plays and in what shape, and let go '
        'on leaving', (tester) async {
      final window = _FakePictureInPicture();
      final platformPlayer = await open(tester, window);
      expect(window.reports.last, (
        playing: true,
        aspectRatio: 1920 / 1080,
        playLabel: 'Play',
        pauseLabel: 'Pause',
      ));

      platformPlayer.emitVideoSize(1920, 800);
      await _deliverPlayerEvent(tester);
      expect(window.reports.last.aspectRatio, 2.4);

      platformPlayer.emitPlaying(false);
      await _deliverPlayerEvent(tester);
      expect(window.reports.last.playing, isFalse);

      await tester.pumpWidget(const SizedBox());
      expect(window.clears, 1);
    });

    testWidgets(
      'pause a phone left without the window, not one in it',
      (tester) async {
        final window = _FakePictureInPicture();
        late MediaKitPlayerEngine engine;
        final platformPlayer = await open(
          tester,
          window,
          onEngine: (value) => engine = value,
        );
        void leaveApp() {
          tester.binding
            ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
            ..handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        }

        void comeBack() {
          tester.binding
            ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
            ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        }

        window.active.value = true;
        leaveApp();
        expect(platformPlayer.pauseCount, 0);
        expect(engine.allowsStartingMediaPlayback, isTrue);
        comeBack();

        window.active.value = false;
        leaveApp();
        await tester.pump();
        expect(platformPlayer.pauseCount, 1);
        expect(engine.allowsStartingMediaPlayback, isFalse);
        comeBack();
        expect(engine.allowsStartingMediaPlayback, isTrue);
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.android,
        TargetPlatform.iOS,
      }),
    );

    testWidgets('play and pause from the window, and pause when it is '
        'closed', (tester) async {
      final window = _FakePictureInPicture();
      final platformPlayer = await open(tester, window);

      window.pressPlayPause();
      await _deliverPlayerEvent(tester);
      await tester.pump(const Duration(milliseconds: 60));
      expect(platformPlayer.state.playing, isFalse);

      window.pressPlayPause();
      await _deliverPlayerEvent(tester);
      expect(platformPlayer.state.playing, isTrue);
      window.dismiss();
      await _deliverPlayerEvent(tester);
      expect(platformPlayer.pauseCount, 2);
      expect(platformPlayer.state.volume, 100);
    });

    testWidgets('show only the video in the window, and the controls on '
        'return', (tester) async {
      final window = _FakePictureInPicture();
      await open(tester, window);
      expect(_controlsOpacity(tester), 1);

      window.active.value = true;
      await tester.pump();
      expect(find.byKey(const Key('player_seek_bar')), findsNothing);
      expect(find.byKey(const Key('player_video_surface')), findsOneWidget);
      expect(find.text('Playing in picture in picture'), findsNothing);

      window.active.value = false;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('player_seek_bar')), findsOneWidget);
      expect(_controlsOpacity(tester), 1);
    });

    testWidgets('Windows keeps the player alive and shows compact controls', (
      tester,
    ) async {
      setTestWindowSize(tester, TestWindowSizes.landscape);
      final window = _FakeWindowsPictureInPicture();
      final platformPlayer = _FakePlatformPlayer(
        configuration: const PlayerConfiguration(),
      );
      late MediaKitPlayerEngine engine;

      await tester.pumpWidget(
        _wrapViewport(
          platformPlayer: platformPlayer,
          pictureInPicture: window,
          onEngine: (value) => engine = value,
          chrome: PlayerChrome(
            title: 'Episode 11',
            onBack: _stayOnPage,
            episodes: (context, close) => const Text('Episode list'),
          ),
          next: PlayerNextFile(title: 'Episode 12', play: () {}),
        ),
      );
      await tester.pump();
      platformPlayer
        ..emitDuration(const Duration(minutes: 24))
        ..emitTracks(
          const Tracks(
            video: [
              VideoTrack('auto', null, null),
              VideoTrack('no', null, null),
              VideoTrack('1', 'Main Video', 'jpn'),
            ],
          ),
        );
      await _deliverPlayerEvent(tester);

      final player = engine.player;
      final controller = engine.videoController;
      window.enterCompact();
      await tester.pump();

      expect(
        find.byKey(const Key('player_picture_in_picture_restore')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('player_picture_in_picture_dismiss')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('player_play_pause_button')), findsOneWidget);
      expect(find.byKey(const Key('player_seek_bar')), findsNothing);
      expect(find.byKey(const Key('player_title_block')), findsNothing);
      expect(find.byKey(const Key('player_tracks_button')), findsNothing);
      expect(find.byKey(const Key('player_settings_button')), findsNothing);
      expect(find.byKey(const Key('player_episodes_button')), findsNothing);
      expect(platformPlayer.pauseCount, 0);

      setTestWindowSize(tester, const Size(420, 236));
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pump();
      for (final size in const [
        Size(240, 135),
        Size(320, 180),
        Size(420, 236),
        Size(240, 430),
        Size(560, 236),
      ]) {
        setTestWindowSize(tester, size);
        await tester.pump();
        final restore = tester.getRect(
          find.byKey(const Key('player_picture_in_picture_restore')),
        );
        final dismiss = tester.getRect(
          find.byKey(const Key('player_picture_in_picture_dismiss')),
        );
        final playPause = tester.getRect(
          find.byKey(const Key('player_play_pause_button')),
        );
        final bounds = Offset.zero & size;
        for (final button in [restore, dismiss, playPause]) {
          expect(bounds.contains(button.topLeft), isTrue);
          expect(bounds.contains(button.bottomRight), isTrue);
        }
        expect(restore.overlaps(dismiss), isFalse);
        expect(restore.overlaps(playPause), isFalse);
        expect(dismiss.overlaps(playPause), isFalse);
        expect(tester.takeException(), isNull);
      }
      platformPlayer.emitPlaying(true);
      await _deliverPlayerEvent(tester);
      await tester.pump(PlayerImmersiveControls.hideAfter);
      expect(_controlsOpacity(tester), 0);

      expect(tester.takeException(), isNull);

      await tester.dragFrom(const Offset(100, 180), const Offset(48, 0));
      await tester.pump(const Duration(milliseconds: 50));
      expect(window.dragStarts, 1);
      expect(platformPlayer.volumes, isEmpty);

      setTestWindowSize(tester, TestWindowSizes.landscape);
      await tester.pump();
      await tester.tap(
        find.byKey(const Key('player_picture_in_picture_restore')),
      );
      await tester.pump();
      expect(window.restores, 1);
      expect(engine.player, same(player));
      expect(engine.videoController, same(controller));
      expect(platformPlayer.pauseCount, 0);
      expect(find.byKey(const Key('player_seek_bar')), findsOneWidget);

      window.enterCompact();
      await tester.pump();
      await tester.tap(
        find.byKey(const Key('player_picture_in_picture_dismiss')),
      );
      await _deliverPlayerEvent(tester);
      expect(window.dismissals, 1);
      expect(platformPlayer.pauseCount, 1);
      expect(find.byKey(const Key('player_video_surface')), findsOneWidget);
      expect(
        find.byKey(const Key('player_picture_in_picture_restore')),
        findsNothing,
      );
    });

    testWidgets(
      'Windows picture in picture keeps the resume notice countdown running instead of resetting it on return',
      (tester) async {
        setTestWindowSize(tester, TestWindowSizes.landscape);
        final window = _FakeWindowsPictureInPicture();
        final platformPlayer = _FakePlatformPlayer(
          configuration: const PlayerConfiguration(),
        );
        var timeouts = 0;
        late StateSetter setNotice;
        PlayerNotice? notice;
        notice = PlayerNotice(
          message: 'Resumed from 0:39',
          actionLabel: 'Start over',
          onAction: () {},
          timeout: const Duration(seconds: 8),
          onTimeout: () {
            timeouts++;
            setNotice(() => notice = null);
          },
        );

        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) {
              setNotice = setState;
              return _wrapViewport(
                platformPlayer: platformPlayer,
                pictureInPicture: window,
                chrome: PlayerChrome(
                  title: 'Episode 1',
                  onBack: _stayOnPage,
                  notice: notice,
                ),
              );
            },
          ),
        );
        await tester.pump();
        platformPlayer
          ..emitDuration(const Duration(minutes: 24))
          ..emitPlaying(true);
        await _deliverPlayerEvent(tester);

        expect(find.byKey(const Key('player_notice')), findsOneWidget);

        // 3s elapsed in full player, 2s in Windows PiP -> 3s left on return.
        await tester.pump(const Duration(seconds: 3));
        window.enterCompact();
        await tester.pump();
        expect(find.byKey(const Key('player_notice')), findsNothing);

        await tester.pump(const Duration(seconds: 2));
        expect(timeouts, 0);

        window.active.value = false;
        await tester.pump();
        expect(find.byKey(const Key('player_notice')), findsOneWidget);

        // Expires after the remaining 3s, not a fresh 8s countdown.
        await tester.pump(const Duration(seconds: 3));
        await tester.pump();
        expect(timeouts, 1);
        expect(find.byKey(const Key('player_notice')), findsNothing);

        // Re-entering and leaving PiP never brings the dismissed notice back.
        window.enterCompact();
        await tester.pump();
        window.active.value = false;
        await tester.pump();
        expect(find.byKey(const Key('player_notice')), findsNothing);
      },
    );

    testWidgets(
      'Windows compact keyboard skips large actions and Escape restores',
      (tester) async {
        setTestWindowSize(tester, TestWindowSizes.landscape);
        final window = _FakeWindowsPictureInPicture();
        final platformPlayer = _FakePlatformPlayer(
          configuration: const PlayerConfiguration(),
        );
        var fullscreenChanges = 0;
        var nextPlays = 0;

        await tester.pumpWidget(
          _wrapViewport(
            platformPlayer: platformPlayer,
            pictureInPicture: window,
            next: PlayerNextFile(title: 'Episode 12', play: () => nextPlays++),
            chrome: PlayerChrome(
              title: 'Episode 11',
              onBack: _stayOnPage,
              episodes: (context, close) => const Text('Episode list'),
            ),
            enterNativeFullscreen: () async {
              fullscreenChanges++;
            },
            exitNativeFullscreen: () async {
              fullscreenChanges++;
            },
          ),
        );
        await tester.pump();
        platformPlayer
          ..emitDuration(const Duration(minutes: 24))
          ..emitPosition(const Duration(minutes: 5))
          ..emitTracks(
            const Tracks(
              video: [
                VideoTrack('auto', null, null),
                VideoTrack('no', null, null),
                VideoTrack('1', 'Main Video', 'jpn'),
              ],
            ),
          );
        await _deliverPlayerEvent(tester);
        window.enterCompact();
        await tester.pump();

        for (final key in const [
          LogicalKeyboardKey.keyF,
          LogicalKeyboardKey.keyZ,
          LogicalKeyboardKey.keyE,
          LogicalKeyboardKey.keyN,
          LogicalKeyboardKey.keyS,
        ]) {
          await tester.sendKeyEvent(key);
        }
        expect(fullscreenChanges, 0);
        expect(
          tester
              .widget<PlayerImmersiveControls>(
                find.byType(PlayerImmersiveControls),
              )
              .videoFit!
              .value,
          BoxFit.contain,
        );
        expect(nextPlays, 0);
        expect(find.text('Episode list'), findsNothing);
        expect(window.restores, 0);

        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        expect(
          platformPlayer.seeks.last,
          const Duration(minutes: 5, seconds: 10),
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
        await tester.pump();
        expect(platformPlayer.state.playing, isTrue);

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump();
        expect(window.restores, 1);
        expect(platformPlayer.pauseCount, 0);
        expect(find.byKey(const Key('player_seek_bar')), findsOneWidget);
      },
    );

    testWidgets(
      'Windows compact controls hide, show on hover/focus, and stay while paused',
      (tester) async {
        setTestWindowSize(tester, TestWindowSizes.landscape);
        final window = _FakeWindowsPictureInPicture();
        final platformPlayer = _FakePlatformPlayer(
          configuration: const PlayerConfiguration(),
        );

        await tester.pumpWidget(
          _wrapViewport(
            platformPlayer: platformPlayer,
            pictureInPicture: window,
          ),
        );
        await tester.pump();
        window.enterCompact();
        await tester.pump();
        platformPlayer.emitPlaying(true);
        await _deliverPlayerEvent(tester);
        await tester.pump(PlayerImmersiveControls.hideAfter);
        expect(_controlsOpacity(tester), 0);

        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        addTearDown(mouse.removePointer);
        await mouse.addPointer(location: const Offset(300, 300));
        await mouse.moveTo(const Offset(310, 300));
        await tester.pump();
        expect(_controlsOpacity(tester), 1);
        await tester.pump(PlayerImmersiveControls.hideAfter);
        expect(_controlsOpacity(tester), 0);

        await mouse.moveTo(
          tester.getCenter(find.byKey(const Key('player_play_pause_button'))),
        );
        await tester.pump();
        await tester.pump(const Duration(seconds: 5));
        expect(_controlsOpacity(tester), 1);

        await mouse.moveTo(const Offset(300, 300));
        await tester.pump(PlayerImmersiveControls.hideAfter);
        expect(_controlsOpacity(tester), 0);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        await tester.pump(const Duration(seconds: 5));
        expect(_controlsOpacity(tester), 1);

        platformPlayer.emitPlaying(false);
        await _deliverPlayerEvent(tester);
        await tester.pump(const Duration(seconds: 5));
        expect(_controlsOpacity(tester), 1);
      },
    );

    testWidgets('Windows controls still auto-hide after entering and leaving '
        'PiP with the mouse', (tester) async {
      setTestWindowSize(tester, TestWindowSizes.landscape);
      final window = _FakeWindowsPictureInPicture();
      final platformPlayer = _FakePlatformPlayer(
        configuration: const PlayerConfiguration(),
      );
      await tester.pumpWidget(
        _wrapViewport(platformPlayer: platformPlayer, pictureInPicture: window),
      );
      await tester.pump();
      platformPlayer.emitPlaying(true);
      await _deliverPlayerEvent(tester);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: const Offset(300, 300));
      await mouse.moveTo(tester.getCenter(find.byKey(button)));
      await tester.pump();
      await mouse.down(tester.getCenter(find.byKey(button)));
      await mouse.up();
      await tester.pump();
      expect(window.active.value, isTrue);

      await mouse.moveTo(const Offset(300, 300));
      await tester.pump(PlayerImmersiveControls.hideAfter);
      expect(_controlsOpacity(tester), 0, reason: 'PiP controls hide too');

      final restore = find.byKey(
        const Key('player_picture_in_picture_restore'),
      );
      await mouse.moveTo(tester.getCenter(restore));
      await tester.pump();
      await mouse.down(tester.getCenter(restore));
      await mouse.up();
      await tester.pump();
      expect(window.active.value, isFalse);
      expect(_controlsOpacity(tester), 1);

      await mouse.moveTo(const Offset(300, 300));
      await tester.pump(PlayerImmersiveControls.hideAfter);
      expect(
        _controlsOpacity(tester),
        0,
        reason: 'restored controls hide again',
      );
      expect(platformPlayer.pauseCount, 0);
    });

    testWidgets('Windows PiP failure fits its minimum window at large text', (
      tester,
    ) async {
      setTestWindowSize(tester, TestWindowSizes.landscape);
      final firstFrame = Completer<void>();
      final window = _FakeWindowsPictureInPicture();
      final platformPlayer = _FakePlatformPlayer(
        configuration: const PlayerConfiguration(),
      );

      await tester.pumpWidget(
        _wrapViewport(
          platformPlayer: platformPlayer,
          firstFrameFuture: firstFrame.future,
          pictureInPicture: window,
        ),
      );
      await tester.pump();
      window.enterCompact();
      await tester.pump();
      setTestWindowSize(tester, const Size(240, 135));
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      platformPlayer
        ..emitError('Failed to recognize file format.')
        ..nativeProperties['idle-active'] = 'yes';
      await tester.pump(const Duration(seconds: 3));

      expect(find.text('Couldn’t recognize the video stream.'), findsOneWidget);
      final compactError = tester.widget<Text>(
        find.byKey(const Key('player_picture_in_picture_failure')),
      );
      expect(compactError.maxLines, 2);
      expect(compactError.overflow, TextOverflow.ellipsis);
      expect(
        find.byKey(const Key('player_picture_in_picture_restore')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('player_picture_in_picture_dismiss')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('player_picture_in_picture_drag_surface')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('player_play_pause_button')), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.dragFrom(const Offset(100, 122), const Offset(48, 0));
      await tester.pump(const Duration(milliseconds: 50));
      expect(window.dragStarts, 1);
      expect(platformPlayer.volumes, isEmpty);

      setTestWindowSize(tester, TestWindowSizes.landscape);
      await tester.pump();
      await tester.tap(
        find.byKey(const Key('player_picture_in_picture_restore')),
      );
      await tester.pump();
      expect(window.restores, 1);
      expect(find.text('Couldn’t recognize the video stream.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('playback compatibility and HLS startup', () {
    testWidgets(
      'disables HLS http_multiple once per native player without overwriting demuxer-lavf-o',
      (tester) async {
        late MediaKitPlayerEngine engine;
        final platformPlayer = _FakePlatformPlayer(
          configuration: const PlayerConfiguration(),
        );
        await tester.pumpWidget(
          _wrapViewport(
            platformPlayer: platformPlayer,
            onEngine: (created) => engine = created,
          ),
        );
        await tester.pump();

        expect(platformPlayer.nativeProperties['cache-on-disk'], 'no');
        expect(
          platformPlayer.nativeProperties,
          isNot(contains('demuxer-lavf-o')),
        );
        expect(platformPlayer.commands, [
          ['change-list', 'demuxer-lavf-o', 'append', 'http_multiple=0'],
        ]);

        await _waitForPlayer(
          tester,
          engine.open(
            const PlayerSession(
              sessionId: 'session-2',
              streamUrl: 'https://example.com/ep2.m3u8',
            ),
          ),
        );

        expect(platformPlayer.commands, hasLength(1));
      },
    );

    testWidgets(
      'falls back to software decoding on hardware texture failure and restores hwdec on next file',
      (tester) async {
        late MediaKitPlayerEngine engine;
        final platformPlayer = _FakePlatformPlayer(
          configuration: const PlayerConfiguration(),
        );
        await tester.pumpWidget(
          _wrapViewport(
            platformPlayer: platformPlayer,
            onEngine: (created) => engine = created,
          ),
        );
        await tester.pump();

        expect(platformPlayer.nativeProperties, isNot(contains('hwdec')));

        const textureFailure = PlayerLog(
          prefix: 'libmpv_render',
          level: 'error',
          text: 'Initializing texture for hardware decoding failed.',
        );
        platformPlayer
          ..emitLog(textureFailure)
          ..emitLog(textureFailure);
        await _deliverPlayerEvent(tester);

        expect(platformPlayer.hwdecWrites, ['no']);
        expect(platformPlayer.nativeProperties['hwdec'], 'no');

        // A stray texture error emitted while preparing/restoring hwdec before
        // the next file opens must not force the next file onto software
        // decoding, and the previous file is stopped before hwdec is restored.
        final propertyGate = Completer<void>();
        platformPlayer.nextPropertyGate = propertyGate;
        final openingNext = engine.open(
          const PlayerSession(
            sessionId: 'session-next',
            streamUrl: 'https://example.com/ep2.mp4',
          ),
        );
        await tester.pump();
        platformPlayer.emitLog(textureFailure);
        await _deliverPlayerEvent(tester);
        propertyGate.complete();
        await _waitForPlayer(tester, openingNext);

        expect(platformPlayer.hwdecWrites, ['no', 'auto-safe']);
        expect(platformPlayer.hwdecIdleOnWrite, [false, true]);
        expect(platformPlayer.nativeProperties['hwdec'], 'auto-safe');

        // A fast/local file that fails hardware texture init while player.open
        // is still completing must still fall back to software decoding.
        platformPlayer.onOpen = (_) {
          platformPlayer.emitLog(textureFailure);
        };
        await _waitForPlayer(
          tester,
          engine.open(
            const PlayerSession(
              sessionId: 'session-fast-incompatible',
              streamUrl: 'file:///downloads/ep3-10bit444.mp4',
            ),
          ),
        );
        await _deliverPlayerEvent(tester);

        expect(platformPlayer.hwdecWrites, ['no', 'auto-safe', 'no']);
        expect(platformPlayer.nativeProperties['hwdec'], 'no');
      },
    );

    testWidgets(
      'does not override hwdec on texture failure when software decoding is already configured',
      (tester) async {
        final platformPlayer = _FakePlatformPlayer(
          configuration: const PlayerConfiguration(),
        );
        final decodingCubit = PlayerDecodingPreferencesCubit(
          repository: MemoryDecodingPreferencesRepository(
            const PlayerDecodingPreferences(
              hwdecMode: PlayerHwdecModePreset.softwareOnly,
            ),
          ),
        );
        await decodingCubit.loadPreferences();
        addTearDown(decodingCubit.close);

        await tester.pumpWidget(
          _wrapViewport(
            platformPlayer: platformPlayer,
            decodingCubit: decodingCubit,
          ),
        );
        await tester.pump();

        platformPlayer.emitLog(
          const PlayerLog(
            prefix: 'libmpv_render',
            level: 'error',
            text: 'Initializing texture for hardware decoding failed.',
          ),
        );
        await _deliverPlayerEvent(tester);

        expect(platformPlayer.hwdecWrites, isEmpty);
      },
    );
  });
}

const _videoSurface = ColoredBox(
  key: Key('player_video_surface'),
  color: Colors.black,
  child: SizedBox.expand(),
);

Widget _blackSurface({required VideoController controller}) {
  return _videoSurface;
}

const _skipSegmentButton = Key('player_skip_segment_button');

/// Plays to 2:00, then the stream fails and mpv goes idle.
Future<_FakePlatformPlayer> _failMidStream(
  WidgetTester tester, {
  PlayerRepository? repository,
}) async {
  final platformPlayer = _FakePlatformPlayer(
    configuration: const PlayerConfiguration(),
  );
  await tester.pumpWidget(
    _wrapViewport(platformPlayer: platformPlayer, repository: repository),
  );
  await tester.pump();
  platformPlayer.emitPosition(const Duration(minutes: 2));
  await _deliverPlayerEvent(tester);
  platformPlayer
    ..emitError('tcp: Connection reset by peer')
    ..nativeProperties['idle-active'] = 'yes';
  await tester.pump(const Duration(seconds: 3));
  return platformPlayer;
}

/// Two fingers [from] dp either side of [centre] move to [to] dp.
double _videoZoom(WidgetTester tester) => tester
    .widget<Transform>(
      find
          .descendant(
            of: find.byKey(const Key('player_video_zoom')),
            matching: find.byType(Transform),
          )
          .first,
    )
    .transform
    .getMaxScaleOnAxis();

Future<void> _pinch(
  WidgetTester tester,
  Offset centre, {
  required double from,
  required double to,
}) async {
  final first = await tester.startGesture(centre - Offset(from, 0));
  final second = await tester.startGesture(centre + Offset(from, 0));
  const steps = 5;
  final step = (to - from) / steps;
  for (var i = 0; i < steps; i++) {
    await first.moveBy(Offset(-step, 0));
    await second.moveBy(Offset(step, 0));
    await tester.pump();
  }
  await first.up();
  await second.up();
  await tester.pump();
}

/// The player's streams deliver after the next frame starts; the rebuild
/// they cause lands in the frame after.
Future<void> _deliverPlayerEvent(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
}

Future<void> _waitForPlayer(WidgetTester tester, Future<dynamic> work) async {
  var done = false;
  Object? failure;
  StackTrace? trace;
  unawaited(
    work.then<void>(
      (_) => done = true,
      onError: (Object error, StackTrace stackTrace) {
        failure = error;
        trace = stackTrace;
        done = true;
      },
    ),
  );
  for (var turn = 0; turn < 100 && !done; turn++) {
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  }
  if (failure != null) Error.throwWithStackTrace(failure!, trace!);
  expect(done, isTrue, reason: 'player operation did not complete');
}

double _controlsOpacity(WidgetTester tester) => tester
    .widget<AnimatedOpacity>(find.byKey(const Key('player_immersive_controls')))
    .opacity;

Widget _wrapViewport({
  _FakePlatformPlayer? platformPlayer,
  Future<void>? firstFrameFuture,
  PlayerRepository? repository,
  PlayerSubtitlePreferencesCubit? subtitleCubit,
  PlayerDecodingPreferencesCubit? decodingCubit,
  MediaKitPlayerBuilder? playerBuilder,
  MediaKitVideoControllerBuilder? videoControllerBuilder,
  MediaKitVideoSurfaceBuilder? videoSurfaceBuilder,
  bool realVideoSurface = false,
  ValueChanged<MediaKitPlayerEngine>? onEngine,
  PlayerNextFile? next,
  PlayerChrome chrome = _plainChrome,
  PlayerInputMode input = PlayerInputMode.pointer,
  NativeFullscreenToggle? enterNativeFullscreen,
  NativeFullscreenToggle? exitNativeFullscreen,
  PlayerSession session = _session,
  ScreenBrightnessControl? brightness,
  PictureInPicture? pictureInPicture,
  OnlineQualityPreferences? onlineQuality,
  Duration? startPosition,
  PlayerTrackPreferences? preferredTracks,
  ThemeData? theme,
}) {
  final effectivePlatformPlayer =
      platformPlayer ??
      _FakePlatformPlayer(configuration: const PlayerConfiguration());
  final effectiveFirstFrameFuture = firstFrameFuture ?? Future<void>.value();
  final effectiveSubtitleCubit =
      subtitleCubit ??
      PlayerSubtitlePreferencesCubit(
        repository: MemorySubtitlePreferencesRepository(),
      );
  final effectiveDecodingCubit =
      decodingCubit ??
      PlayerDecodingPreferencesCubit(
        repository: MemoryDecodingPreferencesRepository(),
      );
  final factory = MediaKitPlayerViewportFactory(
    repository: repository ?? StubPlayerRepository(),
    enterNativeFullscreen: enterNativeFullscreen ?? () async {},
    exitNativeFullscreen: exitNativeFullscreen ?? () async {},
    brightness: brightness,
    pictureInPicture: pictureInPicture,
    onlineQuality: onlineQuality,
    playerBuilder:
        playerBuilder ??
        (configuration) => Player(platformPlayer: effectivePlatformPlayer),
    videoControllerBuilder:
        videoControllerBuilder ??
        (player, configuration) => _FakeVideoController(
          player: player,
          firstFrameFuture: effectiveFirstFrameFuture,
        ),
    // The app's own surface: media_kit's Video.
    videoSurfaceBuilder: realVideoSurface
        ? null
        : videoSurfaceBuilder ?? _blackSurface,
  );

  return testApp(
    MultiBlocProvider(
      providers: [
        BlocProvider<PlayerSubtitlePreferencesCubit>.value(
          value: effectiveSubtitleCubit,
        ),
        BlocProvider<PlayerDecodingPreferencesCubit>.value(
          value: effectiveDecodingCubit,
        ),
      ],
      child: Scaffold(
        body: _EngineHost(
          factory: factory,
          subtitleCubit: effectiveSubtitleCubit,
          decodingCubit: effectiveDecodingCubit,
          session: session,
          onEngine: onEngine,
          next: next,
          chrome: chrome,
          input: input,
          startPosition: startPosition,
          preferredTracks: preferredTracks,
        ),
      ),
    ),
    theme: theme,
  );
}

void _testAudioTransport(
  String name,
  void Function(
    FakeAsync clock,
    MediaKitPlayerEngine engine,
    _FakePlatformPlayer player,
  )
  verify,
) {
  test(name, () {
    fakeAsync((clock) {
      final subtitles = PlayerSubtitlePreferencesCubit(
        repository: MemorySubtitlePreferencesRepository(),
      );
      final decoding = PlayerDecodingPreferencesCubit(
        repository: MemoryDecodingPreferencesRepository(),
      );
      final player = _FakePlatformPlayer(
        configuration: const PlayerConfiguration(),
      );
      final engine = MediaKitPlayerEngine(
        repository: StubPlayerRepository(),
        subtitlePreferences: subtitles,
        decodingPreferences: decoding,
        playerBuilder: (_) => Player(platformPlayer: player),
        videoControllerBuilder: (player, _) => _FakeVideoController(
          player: player,
          firstFrameFuture: Future<void>.value(),
        ),
      );
      unawaited(engine.open(_session));
      clock.flushMicrotasks();
      player.emitPlaying(true);
      unawaited(engine.setUserVolume(80));
      clock.flushMicrotasks();
      player.audioCommands.clear();
      try {
        verify(clock, engine, player);
      } finally {
        unawaited(engine.close());
        unawaited(subtitles.close());
        unawaited(decoding.close());
        clock.flushMicrotasks();
      }
    });
  });
}

void _stayOnPage() {}

const _plainChrome = PlayerChrome(title: 'Episode 11', onBack: _stayOnPage);

const _session = PlayerSession(
  sessionId: '42',
  streamUrl: 'http://127.0.0.1:8080/stream/2',
);

/// An online episode, offered in two qualities and playing the best.
const _onlineSession = PlayerSession(
  sessionId: 'online:anilibria/9542',
  streamUrl: 'https://video.example/1080.m3u8',
  qualities: [1080, 720],
  quality: 1080,
);

const _online720Session = PlayerSession(
  sessionId: 'online:anilibria/9542',
  streamUrl: 'https://video.example/720.m3u8',
  qualities: [1080, 720],
  quality: 720,
);

/// The link a video server issues afresh for [_session]'s file.
const _renewedUrl = 'https://video.example/fresh.m3u8';

/// Owns the engine the way PlayerCubit does: opens it for [session] and
/// closes it when the page goes away.
class _EngineHost extends StatefulWidget {
  const _EngineHost({
    required this.factory,
    required this.subtitleCubit,
    required this.decodingCubit,
    this.session = _session,
    required this.chrome,
    required this.input,
    this.onEngine,
    this.next,
    this.startPosition,
    this.preferredTracks,
  });

  final MediaKitPlayerViewportFactory factory;
  final Duration? startPosition;
  final PlayerTrackPreferences? preferredTracks;
  final PlayerSession session;
  final PlayerSubtitlePreferencesCubit subtitleCubit;
  final PlayerDecodingPreferencesCubit decodingCubit;
  final ValueChanged<MediaKitPlayerEngine>? onEngine;
  final PlayerNextFile? next;
  final PlayerChrome chrome;
  final PlayerInputMode input;

  @override
  State<_EngineHost> createState() => _EngineHostState();
}

class _EngineHostState extends State<_EngineHost> {
  late final MediaKitPlayerEngine _engine = widget.factory.createEngine(
    subtitlePreferences: widget.subtitleCubit,
    decodingPreferences: widget.decodingCubit,
  );

  @override
  void initState() {
    super.initState();
    unawaited(
      _engine.open(
        widget.session,
        startPosition: widget.startPosition,
        preferredTracks: widget.preferredTracks,
      ),
    );
    widget.onEngine?.call(_engine);
  }

  @override
  void dispose() {
    unawaited(_engine.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return widget.factory.build(
      engine: _engine,
      next: widget.next,
      chrome: widget.chrome,
      input: widget.input,
    );
  }
}

class _LateStatsPlayerRepository extends StubPlayerRepository {
  late final StreamController<PlayerPlaybackStats> _controller =
      StreamController<PlayerPlaybackStats>.broadcast(
        onCancel: () async {
          await _cancelCompleter.future;
        },
      );
  final _cancelCompleter = Completer<void>();

  void emitStat(PlayerPlaybackStats stats) {
    _controller.add(stats);
  }

  void finishCancel() {
    if (!_cancelCompleter.isCompleted) {
      _cancelCompleter.complete();
    }
  }

  @override
  Stream<PlayerPlaybackStats> watchPlaybackStats({required String sessionId}) {
    return _controller.stream;
  }
}

PlayerPlaybackStats _playbackStats({required int downloadRate}) {
  return PlayerPlaybackStats(
    downloadRateBytesPerSecond: downloadRate,
    appMemoryBytes: null,
    activePeers: 4,
    bufferSeconds: 10,
    bufferPieces: 12,
    readaheadWindow: 30,
    isTorrent: true,
  );
}

/// Hands out one stats stream per watch, as the data source does per stream
/// of a session.
class _SwitchingStatsPlayerRepository extends StubPlayerRepository {
  final watchedSessionIds = <String>[];
  final _streams = <StreamController<PlayerPlaybackStats>>[];

  void emit(int watch, PlayerPlaybackStats stats) {
    _streams[watch].add(stats);
  }

  Future<void> close() async {
    for (final stream in _streams) {
      await stream.close();
    }
  }

  @override
  Stream<PlayerPlaybackStats> watchPlaybackStats({required String sessionId}) {
    watchedSessionIds.add(sessionId);
    final controller = StreamController<PlayerPlaybackStats>();
    _streams.add(controller);
    return controller.stream;
  }
}

class _FakePlatformPlayer extends PlatformPlayer {
  /// [startsLater]: mpv is not there until [finishStarting].
  _FakePlatformPlayer({
    required super.configuration,
    bool startsLater = false,
    Tracks initialTracks = _availableTracks,
  }) {
    state = state.copyWith(tracks: initialTracks);
    if (!startsLater) completer.complete();
    videoControllerCompleter.complete();
  }

  void finishStarting() => completer.complete();

  @override
  Future<int> get handle async => 42;

  /// Properties read while mpv was not there yet: a crash for the real one.
  final readsBeforeStart = <String>[];

  final Map<String, String> nativeProperties = {};
  final List<String> hwdecWrites = [];
  final List<bool> hwdecIdleOnWrite = [];
  final List<List<String>> commands = [];
  final subtitles = <SubtitleTrack>[];

  @override
  Future<void> setAudioTrack(AudioTrack track) async {
    emitTrack(Track(audio: track, subtitle: state.track.subtitle));
  }

  @override
  Future<void> setSubtitleTrack(SubtitleTrack track) async {
    subtitles.add(track);
    emitTrack(Track(audio: state.track.audio, subtitle: track));
  }

  Completer<void>? nextPropertyGate;

  int openCount = 0;
  Playable? lastOpened;
  void Function(Playable)? onOpen;
  final audioCommands = <(String, double)>[];

  @override
  Future<void> open(Playable playable, {bool play = true}) async {
    audioCommands.add(('open', state.volume));
    openCount++;
    lastOpened = playable;
    onOpen?.call(playable);
    nativeProperties['idle-active'] = 'no';
    // mpv sizes the video output of each file it opens.
    emitVideoSize(1920, 1080);
    emitTracks(state.tracks);
  }

  @override
  Future<void> stop() async {
    nativeProperties['idle-active'] = 'yes';
  }

  Future<void> setProperty(
    String key,
    String value, {
    bool waitForInitialization = true,
  }) async {
    final gate = nextPropertyGate;
    nextPropertyGate = null;
    if (gate != null) await gate.future;
    nativeProperties[key] = value;
    if (key == 'hwdec') {
      hwdecWrites.add(value);
      hwdecIdleOnWrite.add(nativeProperties['idle-active'] == 'yes');
    }
  }

  Future<void> command(
    List<String> command, {
    bool waitForInitialization = true,
  }) async {
    commands.add(List.unmodifiable(command));
  }

  void emitLog(PlayerLog log) => logController.add(log);

  Future<String> getProperty(
    String property, {
    bool waitForInitialization = true,
  }) async {
    if (!completer.isCompleted && !waitForInitialization) {
      readsBeforeStart.add(property);
    }
    return nativeProperties[property] ?? '0';
  }

  void emitDuration(Duration duration) {
    state = state.copyWith(duration: duration);
    durationController.add(duration);
  }

  final seeks = <Duration>[];
  Object? seekError;

  @override
  Future<void> seek(Duration duration) async {
    if (seekError case final error?) throw error;
    seeks.add(duration);
  }

  void emitPosition(Duration position) {
    state = state.copyWith(position: position);
    positionController.add(position);
  }

  void emitCompleted([bool completed = true]) {
    state = state.copyWith(completed: completed);
    completedController.add(completed);
  }

  /// An error line of mpv's log, as media_kit passes it on.
  void emitError(String text) => errorController.add(text);

  int pauseCount = 0;

  @override
  Future<void> play() async {
    audioCommands.add(('play', state.volume));
    emitPlaying(true);
  }

  @override
  Future<void> pause() async {
    audioCommands.add(('pause', state.volume));
    pauseCount++;
    emitPlaying(false);
  }

  void emitTracks(Tracks tracks) {
    state = state.copyWith(tracks: tracks);
    tracksController.add(tracks);
  }

  void emitTrack(Track track) {
    state = state.copyWith(track: track);
    trackController.add(track);
  }

  void emitVideoSize(int width, int height) {
    state = state.copyWith(width: width, height: height);
    widthController.add(width);
    heightController.add(height);
  }

  void emitBuffering(bool buffering) {
    state = state.copyWith(buffering: buffering);
    bufferingController.add(buffering);
  }

  void emitPlaying(bool playing) {
    state = state.copyWith(playing: playing);
    playingController.add(playing);
  }

  final rates = <double>[];

  @override
  Future<void> setRate(double rate) async {
    rates.add(rate);
    state = state.copyWith(rate: rate);
    rateController.add(rate);
  }

  final volumes = <double>[];
  Completer<void>? nextVolumeWrite;

  @override
  Future<void> setVolume(double volume) async {
    final pendingWrite = nextVolumeWrite;
    nextVolumeWrite = null;
    if (pendingWrite != null) await pendingWrite.future;
    audioCommands.add(('volume', volume));
    volumes.add(volume);
    state = state.copyWith(volume: volume);
    volumeController.add(volume);
  }
}

class _FakeScreenBrightness implements ScreenBrightnessControl {
  _FakeScreenBrightness(this.initial);

  final double initial;
  final values = <double>[];
  int resets = 0;

  @override
  Future<double> current() async => values.isEmpty ? initial : values.last;

  @override
  Future<void> set(double brightness) async => values.add(brightness);

  @override
  Future<void> reset() async => resets++;
}

typedef _PictureInPictureReport = ({
  bool playing,
  double? aspectRatio,
  String playLabel,
  String pauseLabel,
});

class _FakePictureInPicture implements PictureInPicture {
  _FakePictureInPicture({this.supported = true, this.refuses = false});

  final bool supported;
  final bool refuses;
  final reports = <_PictureInPictureReport>[];
  int enters = 0;
  int clears = 0;
  final _playPause = StreamController<void>.broadcast();
  final _dismissed = StreamController<void>.broadcast();

  @override
  final ValueNotifier<bool> active = ValueNotifier(false);

  void pressPlayPause() => _playPause.add(null);

  void dismiss() => _dismissed.add(null);

  @override
  Future<bool> isSupported() async => supported;

  @override
  Stream<void> get playPausePressed => _playPause.stream;

  @override
  Stream<void> get dismissed => _dismissed.stream;

  @override
  Future<void> setPlayer({
    required bool playing,
    required double? aspectRatio,
    required String playLabel,
    required String pauseLabel,
  }) async => reports.add((
    playing: playing,
    aspectRatio: aspectRatio,
    playLabel: playLabel,
    pauseLabel: pauseLabel,
  ));

  @override
  Future<void> clearPlayer() async => clears++;

  @override
  Future<bool> enter() async {
    enters++;
    return !refuses;
  }
}

class _FakeWindowsPictureInPicture extends WindowsPictureInPicture {
  _FakeWindowsPictureInPicture({this.refuses = false, this.enterError})
    : super(
        channel: const MethodChannel('iris/test/windows_picture_in_picture'),
      );

  final bool refuses;
  final Object? enterError;
  final _active = ValueNotifier<bool>(false);
  final _playPause = StreamController<void>.broadcast();
  final _dismissed = StreamController<void>.broadcast();
  final reports = <_PictureInPictureReport>[];
  int enters = 0;
  int clears = 0;
  int restores = 0;
  int dismissals = 0;
  int dragStarts = 0;

  void enterCompact() => _active.value = true;

  @override
  ValueNotifier<bool> get active => _active;

  @override
  Stream<void> get playPausePressed => _playPause.stream;

  @override
  Stream<void> get dismissed => _dismissed.stream;

  @override
  Future<bool> isSupported() async => true;

  @override
  Future<void> setPlayer({
    required bool playing,
    required double? aspectRatio,
    required String playLabel,
    required String pauseLabel,
  }) async => reports.add((
    playing: playing,
    aspectRatio: aspectRatio,
    playLabel: playLabel,
    pauseLabel: pauseLabel,
  ));

  @override
  Future<void> clearPlayer() async => clears++;

  @override
  Future<bool> enter() async {
    enters++;
    if (enterError case final error?) throw error;
    if (refuses) return false;
    enterCompact();
    return true;
  }

  @override
  Future<void> restore() async {
    restores++;
    _active.value = false;
  }

  @override
  Future<void> dismiss() async {
    dismissals++;
    _active.value = false;
    _dismissed.add(null);
  }

  @override
  Future<void> startDragging() async => dragStarts++;
}

class _ControllablePlatformPlayer extends _FakePlatformPlayer {
  _ControllablePlatformPlayer({
    required super.configuration,
    required this.openFuture,
  });

  final Future<void> openFuture;

  @override
  Future<void> open(Playable playable, {bool play = true}) async {
    await openFuture;
    await super.open(playable, play: play);
  }
}

class _DelayedDisposePlatformPlayer extends _FakePlatformPlayer {
  _DelayedDisposePlatformPlayer({
    required super.configuration,
    required this.gate,
  });

  final Future<void> gate;
  bool disposing = false;
  final disposeStarted = Completer<void>();

  @override
  Future<void> dispose() async {
    disposing = true;
    disposeStarted.complete();
    await gate;
    await super.dispose();
  }
}

class _FakeVideoController implements VideoController {
  _FakeVideoController({
    required this.player,
    required this.firstFrameFuture,
    bool ready = false,
  }) {
    if (ready) platform.complete(_ReadyPlatformVideoController(player));
  }

  @override
  final Player player;

  final Future<void> firstFrameFuture;

  @override
  final platform = Completer<PlatformVideoController>();

  @override
  final notifier = ValueNotifier<PlatformVideoController?>(null);

  @override
  final ValueNotifier<int?> id = ValueNotifier<int?>(null);

  @override
  final ValueNotifier<Rect?> rect = ValueNotifier<Rect?>(null);

  @override
  Future<void> setSize({int? width, int? height}) async {}

  @override
  Future<void> get waitUntilFirstFrameRendered async => firstFrameFuture;
}

class _ReadyPlatformVideoController extends PlatformVideoController {
  _ReadyPlatformVideoController(Player player)
    : super(player, const VideoControllerConfiguration());

  @override
  Future<void> setSize({int? width, int? height}) async {}
}

/// mpv that never reports idle after a stop.
class _StuckPlatformPlayer extends _FakePlatformPlayer {
  _StuckPlatformPlayer({required super.configuration});

  bool disposed = false;

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {
    disposed = true;
    await super.dispose();
  }
}
