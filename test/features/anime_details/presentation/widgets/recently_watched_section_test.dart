import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:iris/app/theme/app_theme.dart';
import 'package:iris/entities/watch_progress/domain/watch_progress.dart';
import 'package:iris/entities/watch_progress/presentation/watch_progress_cubit.dart';
import 'package:iris/features/anime_details/presentation/widgets/recently_watched_section.dart';
import 'package:iris/features/player/presentation/models/anime_player_args.dart';
import 'package:iris/features/player/presentation/models/anime_player_source_args.dart';
import 'package:iris/l10n/generated/app_localizations.dart';

import '../../../../helpers/fake_watch_progress_repository.dart';
import '../../../../helpers/test_app.dart';
import '../../../../helpers/test_window.dart';

WatchProgress _progress(
  String torrentKey, {
  String animeId = '5114',
  int fileIndex = 0,
  int minute = 0,
  int seconds = 300,
}) {
  return WatchProgress(
    torrentKey: torrentKey,
    fileIndex: fileIndex,
    fileName: 'ep-0${fileIndex + 1}.mkv',
    magnet: 'magnet:?xt=urn:btih:$torrentKey',
    sourceTitle: 'Release $torrentKey',
    position: Duration(seconds: seconds),
    duration: const Duration(minutes: 24),
    updatedAt: DateTime.utc(2026, 10, 4, 12, minute),
    animeId: animeId,
    animeTitle: 'Anime $animeId',
  );
}

void main() {
  Future<WatchProgressCubit> pump(
    WidgetTester tester,
    List<WatchProgress> items,
  ) async {
    final cubit = WatchProgressCubit(
      repository: FixedWatchProgressRepository(items),
    )..load();
    addTearDown(cubit.close);
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(
          value: cubit,
          child: const Scaffold(
            body: SingleChildScrollView(
              child: RecentlyWatchedSection(animeId: '5114'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return cubit;
  }

  testWidgets('lists the latest file of each source used for this anime', (
    tester,
  ) async {
    await pump(tester, [
      _progress('aaa', fileIndex: 0, minute: 1),
      _progress('aaa', fileIndex: 1, minute: 3),
      _progress('bbb', minute: 2),
      _progress('ccc', animeId: '999', minute: 4),
    ]);

    expect(find.text('Recently watched'), findsOneWidget);
    expect(find.text('Release aaa'), findsOneWidget);
    expect(find.text('Last watched: ep-02'), findsOneWidget);
    expect(find.text('Release bbb'), findsOneWidget);
    expect(find.text('Release ccc'), findsNothing);
  });

  testWidgets('the button says what it will do', (tester) async {
    await pump(tester, [
      _progress('aaa', minute: 3),
      // Opened for a few seconds: playback starts from the beginning.
      _progress('bbb', minute: 2, seconds: 4),
      _progress('ccc', minute: 1, seconds: 23 * 60),
    ]);

    String label(String torrent) => tester
        .widget<Text>(
          find.descendant(
            of: find.byKey(ValueKey('recently_watched_$torrent')),
            matching: find.descendant(
              of: find.byType(OutlinedButton),
              matching: find.byType(Text),
            ),
          ),
        )
        .data!;
    expect(label('aaa'), 'Continue');
    expect(label('bbb'), 'Watch');
    expect(label('ccc'), 'Play next');
  });

  testWidgets('the watched label keeps its leading edge as progress shrinks', (
    tester,
  ) async {
    setTestWindowSize(tester, TestWindowSizes.phone);
    final cubit = await pump(tester, [_progress('aaa')]);
    cubit.emit([_progress('aaa', seconds: 23 * 60)]);
    await tester.pump();
    await tester.pump();

    final watched = find.text('Watched');
    final start = tester.getTopLeft(watched).dx;
    for (var frame = 0; frame < 18; frame++) {
      await tester.pump(const Duration(milliseconds: 20));
      expect(tester.getTopLeft(watched).dx, closeTo(start, 0.01));
    }
  });

  testWidgets(
    'Continue and Watch open player directly (guarded against double-tap) while Play next uses onOpenSource',
    (tester) async {
      final cubit = WatchProgressCubit(
        repository: FixedWatchProgressRepository([
          _progress('unfinished', fileIndex: 1, minute: 3, seconds: 300),
          _progress('barely_started', fileIndex: 0, minute: 2, seconds: 4),
          _progress('finished', fileIndex: 2, minute: 1, seconds: 23 * 60),
        ]),
      )..load();
      addTearDown(cubit.close);

      final openedInline = <AnimePlayerSourceArgs>[];
      final openedPlayer = <AnimePlayerArgs>[];
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => Scaffold(
              body: SingleChildScrollView(
                child: RecentlyWatchedSection(
                  animeId: '5114',
                  onOpenSource: openedInline.add,
                ),
              ),
            ),
          ),
          GoRoute(
            path: '/player',
            name: 'player',
            builder: (_, state) {
              openedPlayer.add(state.extra! as AnimePlayerArgs);
              return const Scaffold(body: Text('Player route'));
            },
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        BlocProvider.value(
          value: cubit,
          child: MaterialApp.router(
            routerConfig: router,
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            theme: buildAppTheme(brightness: Brightness.dark),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('recently_watched_finished')),
          matching: find.text('Play next'),
        ),
      );
      await tester.pumpAndSettle();
      expect(openedInline, hasLength(1));
      expect(openedInline.single.magnet, 'magnet:?xt=urn:btih:finished');
      expect(openedPlayer, isEmpty);

      // Watch (!isFinished && resumePosition == null) also opens player directly.
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('recently_watched_barely_started')),
          matching: find.text('Watch'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Player route'), findsOneWidget);
      expect(openedInline, hasLength(1));
      expect(openedPlayer, hasLength(1));
      expect(openedPlayer.single.source.fileIndex, 0);

      router.pop();
      await tester.pumpAndSettle();

      // Rapid double-tap on Continue must push /player only once.
      final continueButton = find.descendant(
        of: find.byKey(const ValueKey('recently_watched_unfinished')),
        matching: find.text('Continue'),
      );
      await tester.tap(continueButton);
      await tester.tap(continueButton, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('Player route'), findsOneWidget);
      expect(openedInline, hasLength(1));
      expect(openedPlayer, hasLength(2));
      expect(openedPlayer.last.playFromRelease, isTrue);
      expect(openedPlayer.last.preferLocalRelease, isTrue);
      expect(openedPlayer.last.source.fileIndex, 1);

      // One pop returns directly to the overview.
      router.pop();
      await tester.pumpAndSettle();
      expect(find.text('Recently watched'), findsOneWidget);
    },
  );
}
