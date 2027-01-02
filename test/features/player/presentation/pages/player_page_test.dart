import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:iris/features/player/domain/entities/anime_player_source.dart';
import 'package:iris/features/player/domain/entities/player_launch_update.dart';
import 'package:iris/features/player/domain/entities/player_session.dart';
import 'package:iris/features/player/domain/entities/player_video_file.dart';
import 'package:iris/features/player/domain/player_media_controls.dart';
import 'package:iris/entities/user_rate/data/mock_user_rate_repository.dart';
import 'package:iris/entities/user_rate/domain/mark_episode_watched.dart';
import 'package:iris/entities/user_rate/domain/user_rate.dart';
import 'package:iris/features/player/presentation/cubit/episode_mark_cubit.dart';
import 'package:iris/features/player/presentation/cubit/player_cubit.dart';
import 'package:iris/features/player/presentation/cubit/player_state.dart';
import 'package:iris/features/player/presentation/pages/player_page.dart';
import 'package:iris/features/player/presentation/playback/player_engine.dart';
import 'package:iris/features/settings/domain/entities/app_settings.dart';
import 'package:iris/features/settings/presentation/cubit/app_settings_cubit.dart';
import 'package:iris/shared/utils/desktop_platform.dart';
import 'package:iris/shared/window/player_screen_mode.dart';

import '../../../../helpers/fake_player_engine.dart';
import '../../../../helpers/fake_player_repository.dart';
import '../../../../helpers/test_app.dart';
import '../../../../helpers/test_window.dart';
import '../../../settings/settings_test_doubles.dart';
import '../../player_test_doubles.dart';

void main() {
  testWidgets(
    'takes touch input on phones and a pointer on desktop',
    (tester) async {
      setTestWindowSize(tester, TestWindowSizes.landscape);

      await tester.pumpWidget(_wrap());

      expect(
        find.text(isDesktopPlatform ? 'input: pointer' : 'input: touch'),
        findsOneWidget,
      );
    },
    variant: TargetPlatformVariant(const {
      TargetPlatform.android,
      TargetPlatform.windows,
    }),
  );

  testWidgets('puts the screen in the player mode while open', (tester) async {
    final screen = _FakeScreenMode();
    await tester.pumpWidget(
      testApp(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => _page(fmaPlayerSource, screenMode: screen),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(screen.calls, ['enter']);

    // Back from the background, where the system may have shown its bars.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(screen.calls, ['enter', 'enter']);

    await tester.tap(find.text('back'));
    await tester.pump();
    expect(screen.calls, [
      'enter',
      'enter',
      'leave',
    ], reason: 'the page below turns back while this one goes');
    await tester.pumpAndSettle();
    expect(find.byType(PlayerPage), findsNothing);
    expect(screen.calls.last, 'leave');
  });

  testWidgets('keeps the video alive when the screen turns', (tester) async {
    setTestWindowSize(tester, TestWindowSizes.landscape);
    await tester.pumpWidget(_wrap(source: _seriesSource));
    final before = tester.state(find.byKey(const Key('player_video_surface')));

    setTestWindowSize(tester, const Size(400, 800));
    await tester.pump();

    expect(
      tester.state(find.byKey(const Key('player_video_surface'))),
      same(before),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a torrent episode watched to its ending is offered for the '
      'list, inside the player', (tester) async {
    setTestWindowSize(tester, TestWindowSizes.landscape);
    final rates = MockUserRateRepository();
    await tester.pumpWidget(_wrap(rates: rates));
    final cubit =
        tester.element(find.byType(PlayerPage)).read<PlayerCubit>()
            as FakePlayerCubit;

    cubit.push((cubit.state as PlayerReady).copyWith(watched: true));
    await tester.pump();
    await tester.pump();

    expect(find.byType(SnackBar), findsNothing);
    expect(find.text('Mark episode 2 on Shikimori?'), findsOneWidget);
    await tester.tap(find.text('Mark'));
    await tester.pump();
    await tester.pump();

    expect(rates.rates['5114']?.episodes, 2);
    expect(rates.rates['5114']?.status, UserRateStatus.watching);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Undo'));
    await tester.pump();
    await tester.pump();
    expect(rates.rates['5114'], isNull);
  });

  testWidgets('an online episode is marked at once, inside the player', (
    tester,
  ) async {
    setTestWindowSize(tester, TestWindowSizes.landscape);
    final rates = MockUserRateRepository();
    await tester.pumpWidget(_wrap(source: _onlineSource, rates: rates));
    final cubit =
        tester.element(find.byType(PlayerPage)).read<PlayerCubit>()
            as FakePlayerCubit;

    cubit.push((cubit.state as PlayerReady).copyWith(watched: true));
    await tester.pump();
    await tester.pump();

    expect(rates.rates['5114']?.episodes, 3);
    expect(find.byType(SnackBar), findsNothing);
    expect(find.text('Episode 3 marked'), findsOneWidget);

    await tester.pump();
    await tester.pump(const Duration(seconds: 6));
    await tester.pump();
    expect(find.text('Episode 3 marked'), findsOneWidget);
    expect(find.text('Undo'), findsNothing);
  });

  testWidgets('passes episode details to the player', (tester) async {
    setTestWindowSize(tester, TestWindowSizes.landscape);

    await tester.pumpWidget(_wrap(source: _seriesSource));

    expect(
      find.text('overline: Fullmetal Alchemist: Brotherhood'),
      findsOneWidget,
    );
    expect(find.text('title: Episode 2'), findsOneWidget);
    expect(
      find.text('titleDetail: of 3'),
      findsOneWidget,
      reason: 'the file is the second of three, as its number says',
    );
    expect(find.text('details: null'), findsOneWidget);
    expect(
      find.text(
        'episodes: [Mock] Fullmetal Alchemist: Brotherhood Batch · 3 episodes',
      ),
      findsOneWidget,
      reason: 'the full release name heads the drawer',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('the player and system titles update while paused', (
    tester,
  ) async {
    setTestWindowSize(tester, TestWindowSizes.landscape);
    final settings = AppSettingsCubit(
      repository: MemoryAppSettingsRepository(const AppSettings()),
    );
    final engine = FakePlayerEngine();
    final media = _RecordingMediaControls();
    final player = PlayerCubit(
      source: const AnimePlayerSource(
        animeId: '52991',
        animeTitle: 'Sousou no Frieren',
        animeRussian: 'Фрирен',
        animeEnglish: 'Frieren Beyond Journey’s End',
        sourceTitle: '[Group] Frieren',
        sessionId: '1',
        fileIndex: 1,
        fileName: 'episode-02.mkv',
      ),
      engine: engine,
      repository: StubPlayerRepository(
        launches: (_) => Stream.value(
          const PlayerLaunchReadyUpdate(
            PlayerSession(sessionId: '1', streamUrl: 'http://localhost/2'),
          ),
        ),
      ),
      mediaControls: media,
    );
    addTearDown(settings.close);
    addTearDown(player.close);
    await tester.runAsync(player.loadPlayback);
    engine.mediaPlayback = (
      position: const Duration(minutes: 5),
      duration: const Duration(minutes: 24),
      playing: false,
      buffering: false,
      rate: 1,
    );

    Future<void> pumpPlayer(Locale locale) async {
      await tester.pumpWidget(
        testApp(
          MultiBlocProvider(
            providers: [
              BlocProvider.value(value: settings),
              BlocProvider.value(value: player),
            ],
            child: const PlayerPage(
              viewportFactory: FakePlayerViewportFactory(),
            ),
          ),
          locale: locale,
        ),
      );
      await tester.pump();
    }

    await pumpPlayer(const Locale('en'));
    expect(find.text('overline: Frieren Beyond Journey’s End'), findsOneWidget);
    expect(media.titles.last, (
      title: 'Frieren Beyond Journey’s End',
      episode: 'Episode 2',
    ));

    await pumpPlayer(const Locale('ru'));
    expect(find.text('overline: Фрирен'), findsOneWidget);
    expect(media.titles.last, (title: 'Фрирен', episode: 'Серия 2'));

    await settings.setAnimeTitleLanguage(AnimeTitleLanguage.romaji);
    await tester.pump();
    expect(find.text('overline: Sousou no Frieren'), findsOneWidget);
    expect(media.titles.last, (title: 'Sousou no Frieren', episode: 'Серия 2'));
    expect(
      engine.calls.where((call) => call.startsWith('open ')),
      hasLength(1),
    );
  });

  testWidgets('a queued mark is shown as waiting to sync', (tester) async {
    setTestWindowSize(tester, TestWindowSizes.landscape);
    await tester.pumpWidget(
      _wrap(source: _onlineSource, marker: _DeferredMarker()),
    );
    final cubit =
        tester.element(find.byType(PlayerPage)).read<PlayerCubit>()
            as FakePlayerCubit;
    cubit.push((cubit.state as PlayerReady).copyWith(watched: true));
    await tester.pump();
    await tester.pump();
    expect(
      tester.element(find.byType(PlayerPage)).read<EpisodeMarkCubit>().state,
      isA<EpisodeMarkQueued>(),
    );
    expect(find.text('Episode 3 waiting to sync'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('switching episodes clears the previous episode mark badge', (
    tester,
  ) async {
    setTestWindowSize(tester, TestWindowSizes.landscape);
    final engine = FakePlayerEngine();
    const files = [
      PlayerVideoFile(
        index: 0,
        name: 'Episode 1',
        size: 0,
        extension: '',
        episodeNumber: 1,
      ),
      PlayerVideoFile(
        index: 1,
        name: 'Episode 2',
        size: 0,
        extension: '',
        episodeNumber: 2,
      ),
    ];
    final player = PlayerCubit(
      source: const AnimePlayerSource(
        animeId: '1',
        animeTitle: 'Anime',
        sourceTitle: 'AniLibria',
        sessionId: '1',
        fileIndex: 0,
        fileName: 'Episode 1',
        files: files,
      ),
      engine: engine,
      repository: StubPlayerRepository(
        launches: (fileIndex) => Stream.value(
          PlayerLaunchReadyUpdate(
            PlayerSession(
              sessionId: '1',
              streamUrl: 'http://localhost/$fileIndex',
            ),
          ),
        ),
      ),
    );
    final marks = EpisodeMarkCubit(
      markEpisode: MarkEpisodeWatched(MockUserRateRepository()),
      userId: '42',
      animeId: '1',
      sessionGeneration: () => 0,
    );
    addTearDown(player.close);
    addTearDown(marks.close);
    await tester.runAsync(player.loadPlayback);

    await tester.pumpWidget(
      testApp(
        MultiBlocProvider(
          providers: [
            BlocProvider.value(value: player),
            BlocProvider.value(value: marks),
          ],
          child: const PlayerPage(viewportFactory: FakePlayerViewportFactory()),
        ),
      ),
    );
    await tester.pump();

    engine.emit(const PlayerEngineWatched());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(marks.state, isA<EpisodeMarkDone>());
    expect(find.text('Episode 1 marked'), findsOneWidget);

    await tester.runAsync(() => player.playFile(files[1]));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(marks.state, isA<EpisodeMarkIdle>());
    expect(find.text('Episode 1 marked'), findsNothing);
  });

  testWidgets('plays an episode picked in the drawer', (tester) async {
    setTestWindowSize(tester, TestWindowSizes.landscape);

    await tester.pumpWidget(_wrap(source: _seriesSource));

    expect(find.text('Now playing'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('player_episode_card_3')));
    await tester.pump();
    final cubit =
        tester.element(find.byType(PlayerPage)).read<PlayerCubit>()
            as FakePlayerCubit;
    expect(cubit.playedFiles, [3]);

    await tester.tap(find.byKey(const ValueKey('player_episode_card_2')));
    expect(cubit.playedFiles, [3], reason: 'the current file plays');
  });

  testWidgets('announces the resume inside the player instead of a '
      'snackbar', (tester) async {
    setTestWindowSize(tester, TestWindowSizes.landscape);
    await tester.pumpWidget(_wrap());
    final cubit =
        tester.element(find.byType(PlayerPage)).read<PlayerCubit>()
            as FakePlayerCubit;

    cubit.push(
      const PlayerReady(
        PlayerSession(sessionId: '42', streamUrl: 'http://127.0.0.1/2'),
        startPosition: Duration(minutes: 2, seconds: 22),
        showResumeNotice: true,
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byType(SnackBar), findsNothing);
    expect(
      find.text('notice: Picking up at 2:22 / Start over'),
      findsOneWidget,
    );

    // Pinned while the file starts, with a choice that can be undone.
    await tester.pump(const Duration(seconds: 20));
    cubit.restartFromBeginning();
    await tester.pump();
    await tester.pump();
    expect(
      find.text('notice: Starting from the beginning / From 2:22'),
      findsOneWidget,
    );

    // Counted down from the first frame.
    cubit.push((cubit.state as PlayerReady).copyWith(started: true));
    await tester.pump();
    await tester.pump();
    expect(
      find.text('notice: Playing from the beginning / From 2:22'),
      findsOneWidget,
    );
    // The count starts with the next frame.
    await tester.pump();
    await tester.pump(const Duration(seconds: 7));
    expect(find.textContaining('notice:'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    // The dismissal reaches the page after that frame.
    await tester.pump();
    expect(find.textContaining('notice:'), findsNothing);
  });

  testWidgets('closes the resume notice when the file changes', (tester) async {
    setTestWindowSize(tester, TestWindowSizes.landscape);
    await tester.pumpWidget(_wrap());
    final cubit =
        tester.element(find.byType(PlayerPage)).read<PlayerCubit>()
            as FakePlayerCubit;
    cubit.push(
      const PlayerReady(
        PlayerSession(sessionId: '42', streamUrl: 'http://127.0.0.1/2'),
        startPosition: Duration(minutes: 12, seconds: 34),
        showResumeNotice: true,
        started: true,
      ),
    );
    await tester.pump();
    expect(
      find.text('notice: Resumed from 12:34 / Start over'),
      findsOneWidget,
    );

    // Its action belongs to that file; the player stays for the next one.
    cubit.push(const PlayerPreparing(keepsPlayer: true));
    await tester.pump();
    expect(find.byKey(const Key('player_video_surface')), findsOneWidget);
    expect(find.textContaining('notice:'), findsNothing);
  });

  testWidgets('goes back from the player', (tester) async {
    setTestWindowSize(tester, TestWindowSizes.landscape);

    await tester.pumpWidget(
      testApp(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => _page(fmaPlayerSource)),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byType(PlayerPage), findsOneWidget);

    await tester.tap(find.text('back'));
    await tester.pumpAndSettle();
    expect(find.byType(PlayerPage), findsNothing);
  });
}

Widget _wrap({
  AnimePlayerSource source = fmaPlayerSource,
  PlayerState state = const PlayerReady(
    PlayerSession(sessionId: '42', streamUrl: 'http://127.0.0.1:8080/stream/2'),
  ),
  MockUserRateRepository? rates,
  EpisodeMarker? marker,
}) {
  final page = _page(source, state: state);
  return testApp(
    rates == null && marker == null
        ? page
        : BlocProvider(
            create: (_) => EpisodeMarkCubit(
              markEpisode: marker ?? MarkEpisodeWatched(rates!),
              userId: '42',
              sessionGeneration: () => 0,
            ),
            child: page,
          ),
  );
}

class _DeferredMarker implements EpisodeMarker {
  @override
  Future<EpisodeMarkResult> call({
    required String userId,
    required String animeId,
    required int episode,
    bool Function()? isCurrent,
  }) async => const EpisodeMarkDeferred();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _page(
  AnimePlayerSource source, {
  PlayerState state = const PlayerReady(
    PlayerSession(sessionId: '42', streamUrl: 'http://127.0.0.1:8080/stream/2'),
  ),
  PlayerScreenMode screenMode = const NoPlayerScreenMode(),
}) {
  return BlocProvider<PlayerCubit>(
    create: (_) => FakePlayerCubit(state, source: source),
    child: PlayerPage(
      viewportFactory: const FakePlayerViewportFactory(),
      screenMode: screenMode,
    ),
  );
}

/// Records what the page asks of the screen.
class _FakeScreenMode implements PlayerScreenMode {
  final calls = <String>[];

  @override
  Future<void> enter() async => calls.add('enter');

  @override
  Future<void> leave() async => calls.add('leave');
}

class _RecordingMediaControls extends NoPlayerMediaControls {
  final titles = <PlayerMediaTitles>[];

  @override
  Future<void> update({
    required PlayerMediaTitles titles,
    required PlayerMediaPlayback playback,
    required bool canNext,
    required PlayerMediaCommandHandler onCommand,
  }) async => this.titles.add(titles);
}

/// An online release: its episodes come numbered.
const _onlineSource = AnimePlayerSource(
  animeId: '5114',
  animeTitle: 'Fullmetal Alchemist: Brotherhood',
  sourceTitle: 'AniLibria',
  sessionId: '42',
  fileIndex: 3,
  fileName: 'Episode 3',
  files: [
    PlayerVideoFile(
      index: 3,
      name: 'Episode 3',
      size: 0,
      extension: '',
      episodeNumber: 3,
    ),
  ],
);

const _seriesSource = AnimePlayerSource(
  animeId: '5114',
  animeTitle: 'Fullmetal Alchemist: Brotherhood',
  sourceTitle: '[Mock] Fullmetal Alchemist: Brotherhood Batch',
  sessionId: '42',
  fileIndex: 2,
  fileName: 'episode-02.mkv',
  files: [
    PlayerVideoFile(
      index: 1,
      name: 'episode-01.mkv',
      size: 1,
      extension: 'mkv',
    ),
    PlayerVideoFile(
      index: 2,
      name: 'episode-02.mkv',
      size: 1,
      extension: 'mkv',
    ),
    PlayerVideoFile(
      index: 3,
      name: 'episode-03.mkv',
      size: 1,
      extension: 'mkv',
    ),
  ],
);
