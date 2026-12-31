import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:iris/shared/logging/app_log.dart';

import 'package:iris/features/player/domain/entities/anime_player_source.dart';
import 'package:iris/features/player/domain/entities/player_launch_update.dart';
import 'package:iris/features/player/domain/entities/player_session.dart';
import 'package:iris/features/player/presentation/cubit/player_cubit.dart';
import 'package:iris/features/player/presentation/cubit/player_state.dart';
import 'package:iris/features/player/presentation/widgets/player_view.dart';
import 'package:iris/features/player/presentation/widgets/player_viewport_factory.dart';
import 'package:iris/features/player/presentation/widgets/player_wait_indicator.dart';

import '../../../../helpers/test_app.dart';
import '../../player_test_doubles.dart';

void main() {
  testWidgets('shows preparation until the player is ready', (tester) async {
    final cubit = FakePlayerCubit(
      const PlayerPreparing(),
      source: fmaPlayerSource,
    );

    await tester.pumpWidget(_wrap(cubit: cubit));

    expect(find.text('Preparing video'), findsOneWidget);
    // Nothing reports progress before the player opens: no zero figures.
    expect(find.textContaining('%'), findsNothing);
    expect(find.textContaining('/s'), findsNothing);
    cubit.push(
      const PlayerReady(
        PlayerSession(
          sessionId: '42',
          streamUrl: 'http://127.0.0.1:8080/stream/2',
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Preparing video'), findsNothing);
    expect(find.byKey(const Key('player_video_surface')), findsOneWidget);
  });

  testWidgets('keeps the player on screen while the next file starts', (
    tester,
  ) async {
    final cubit = FakePlayerCubit(
      const PlayerPreparing(keepsPlayer: true),
      source: fmaPlayerSource,
    );

    await tester.pumpWidget(_wrap(cubit: cubit));

    expect(find.byKey(const Key('player_video_surface')), findsOneWidget);
    expect(find.text('Preparing video'), findsNothing);
  });

  testWidgets('shows retry action on generic failure', (tester) async {
    final cubit = FakePlayerCubit(
      const PlayerFailure(),
      source: fmaPlayerSource,
    );

    await tester.pumpWidget(_wrap(cubit: cubit));

    expect(find.text('Unable to start playback.'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);

    await tester.tap(find.text('Try again'));
    expect(cubit.loadCalls, 1);
  });

  testWidgets('copies diagnostic logs from the launch failure screen', (
    tester,
  ) async {
    appLog.clear();
    addTearDown(appLog.clear);
    appLog.record('Alloha returned 429', name: 'iris.alloha', level: 'WARN');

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

    final cubit = FakePlayerCubit(
      const PlayerFailure(reason: PlayerLaunchFailureReason.blocked),
      source: fmaPlayerSource,
    );

    await tester.pumpWidget(_wrap(cubit: cubit));
    await tester.tap(find.byKey(const Key('player_copy_logs_button')));
    await tester.pumpAndSettle();

    expect(find.text('Logs copied'), findsOneWidget);
    expect(copied, contains('Iris diagnostic log'));
    expect(copied, contains('[WARN] [iris.alloha] Alloha returned 429'));
  });

  testWidgets(
    'offers Choose episode alongside Retry on direct-resume failure',
    (tester) async {
      var chosen = 0;
      final cubit = FakePlayerCubit(
        const PlayerFailure(),
        source: fmaPlayerSource,
      );

      await tester.pumpWidget(
        _wrap(cubit: cubit, onChooseEpisode: () => chosen++),
      );

      expect(find.text('Unable to start playback.'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
      expect(find.text('Choose episode'), findsOneWidget);

      await tester.tap(find.text('Choose episode'));
      expect(chosen, 1);
    },
  );

  testWidgets('shows Choose episode without Retry when episode is missing', (
    tester,
  ) async {
    var chosen = 0;
    final cubit = FakePlayerCubit(
      const PlayerFailure(reason: PlayerLaunchFailureReason.episodeNotFound),
      source: fmaPlayerSource,
    );

    await tester.pumpWidget(
      _wrap(cubit: cubit, onChooseEpisode: () => chosen++),
    );

    expect(find.text('Episode not found in this release.'), findsOneWidget);
    expect(find.text('Try again'), findsNothing);
    expect(find.text('Choose episode'), findsOneWidget);

    await tester.tap(find.text('Choose episode'));
    expect(chosen, 1);
  });

  for (final state in const [PlayerPreparing(), PlayerFailure()]) {
    testWidgets('keeps a way back while ${state.runtimeType} has no player', (
      tester,
    ) async {
      var backs = 0;
      final cubit = FakePlayerCubit(state, source: fmaPlayerSource);

      await tester.pumpWidget(_wrap(cubit: cubit, onBack: () => backs++));
      await tester.tap(find.byKey(const Key('player_back_button')));

      expect(backs, 1);
    });
  }

  testWidgets('passes the input on to the viewport', (tester) async {
    final cubit = FakePlayerCubit(
      const PlayerReady(
        PlayerSession(
          sessionId: '42',
          streamUrl: 'http://127.0.0.1:8080/stream/2',
        ),
      ),
      source: fmaPlayerSource,
    );

    await tester.pumpWidget(_wrap(cubit: cubit, input: PlayerInputMode.touch));

    expect(find.text('input: touch'), findsOneWidget);
  });

  testWidgets('shows specific failure messages for typed launch failures', (
    tester,
  ) async {
    final cases = <(PlayerLaunchFailureReason, String)>[
      (
        PlayerLaunchFailureReason.blocked,
        'The video server refused access. Try another server or VPN.',
      ),
      (
        PlayerLaunchFailureReason.timeout,
        'The video server took too long to respond.',
      ),
      (
        PlayerLaunchFailureReason.noStreams,
        'No video streams are available for this episode right now.',
      ),
    ];

    for (final (reason, expected) in cases) {
      final cubit = FakePlayerCubit(
        PlayerFailure(reason: reason),
        source: fmaPlayerSource,
      );
      await tester.pumpWidget(_wrap(cubit: cubit));
      expect(find.text(expected), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
    }
  });

  testWidgets('shows a slow-server hint while an online episode prepares', (
    tester,
  ) async {
    const onlineSource = AnimePlayerSource(
      animeId: '5114',
      animeTitle: 'Fullmetal Alchemist',
      sourceTitle: 'AniLibria',
      sessionId: 'release',
      fileIndex: 1,
      fileName: 'Episode 1',
      magnet: 'online:anilibria/9542',
    );
    final cubit = FakePlayerCubit(
      const PlayerPreparing(),
      source: onlineSource,
    );

    await tester.pumpWidget(_wrap(cubit: cubit));
    expect(find.text('Server is responding slowly'), findsNothing);

    await tester.pump(PlayerWaitLabel.slowHintDelay);
    expect(find.text('Server is responding slowly'), findsOneWidget);
  });
}

Widget _wrap({
  required FakePlayerCubit cubit,
  PlayerViewportFactory factory = const FakePlayerViewportFactory(),
  PlayerInputMode input = PlayerInputMode.pointer,
  VoidCallback? onBack,
  VoidCallback? onChooseEpisode,
}) {
  return testApp(
    BlocProvider<PlayerCubit>.value(
      value: cubit,
      child: Scaffold(
        body: PlayerView(
          viewportFactory: factory,
          input: input,
          chrome: PlayerChrome(title: 'Episode 2', onBack: onBack ?? () {}),
          onChooseEpisode: onChooseEpisode,
        ),
      ),
    ),
  );
}
