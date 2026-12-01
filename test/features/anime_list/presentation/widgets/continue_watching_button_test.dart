import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:iris/app/theme/app_theme.dart';
import 'package:iris/entities/anime/domain/anime_summary.dart';
import 'package:iris/entities/watch_progress/domain/watch_progress.dart';
import 'package:iris/entities/watch_progress/domain/watch_progress_repository.dart';
import 'package:iris/entities/watch_progress/presentation/watch_progress_cubit.dart';
import 'package:iris/features/anime_list/domain/entities/anime_list_item.dart';
import 'package:iris/features/anime_list/domain/entities/anime_list_page_result.dart';
import 'package:iris/features/anime_list/domain/entities/anime_list_query.dart';
import 'package:iris/features/anime_list/domain/repositories/anime_list_repository.dart';
import 'package:iris/features/anime_list/presentation/bloc/anime_list_bloc.dart';
import 'package:iris/features/anime_list/presentation/bloc/anime_list_event.dart';
import 'package:iris/features/anime_list/presentation/bloc/anime_search_bloc.dart';
import 'package:iris/features/anime_list/presentation/pages/anime_list_page.dart';
import 'package:iris/features/anime_list/presentation/widgets/continue_watching_button.dart';
import 'package:iris/features/anime_list/presentation/widgets/continue_watching_row.dart';
import 'package:iris/features/player/presentation/models/anime_player_args.dart';
import 'package:iris/features/player/presentation/models/anime_player_source_args.dart';
import 'package:iris/l10n/generated/app_localizations.dart';
import 'package:iris/shared/widgets/search_field.dart';
import 'package:iris/shared/widgets/search_toolbar.dart';

import '../../../../helpers/test_window.dart';

void main() {
  for (final size in [const Size(1280, 900), const Size(390, 844)]) {
    for (final finished in [false, true]) {
      testWidgets('opens the same resume target at $size, finished=$finished', (
        tester,
      ) async {
        final harness = await _pump(
          tester,
          size,
          items: [_progress(finished: finished)],
        );
        await tester.tap(find.byKey(ContinueWatchingButton.buttonKey));
        await tester.pumpAndSettle();
        expect(
          find.text(finished ? 'Watched' : '12:00 / 24:00'),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('continue_watching_anime:source')),
        );
        await tester.pumpAndSettle();
        expect(find.byType(ContinueWatchingRow), findsNothing);
        if (finished) {
          expect(find.text('Source destination'), findsOneWidget);
          expect(harness.openedPlayer, isEmpty);
          final args = harness.openedSource.single;
          expect(args.magnet, 'magnet:source');
        } else {
          expect(find.text('Player destination'), findsOneWidget);
          expect(harness.openedSource, isEmpty);
          final args = harness.openedPlayer.single;
          expect(args.playFromRelease, isTrue);
          expect(args.preferLocalRelease, isTrue);
          expect(args.source.magnet, 'magnet:source');
          expect(args.source.fileIndex, 2);
          expect(args.source.sessionId, 'release');
        }
      });
    }

    testWidgets('opens the anime page from the history menu at $size', (
      tester,
    ) async {
      final harness = await _pump(
        tester,
        size,
        items: [_progress(animeId: '52991')],
      );
      await tester.tap(find.byKey(ContinueWatchingButton.buttonKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('More actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open anime'));
      await tester.pumpAndSettle();

      final destination = find.text('Anime destination 52991');
      expect(destination, findsOneWidget);
      expect(harness.openedSource, isEmpty);
      expect(harness.openedPlayer, isEmpty);
      expect(harness.history.items, hasLength(1));
      GoRouter.of(tester.element(destination)).pop();
      await tester.pumpAndSettle();
      expect(find.byType(ContinueWatchingRow), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('removing the last entry closes its overlay at $size', (
      tester,
    ) async {
      final harness = await _pump(tester, size);
      await tester.tap(find.byKey(ContinueWatchingButton.buttonKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('More actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove from list'));
      await tester.pumpAndSettle();
      expect(
        harness.history.items.single.hiddenFromContinueWatching,
        isTrue,
        reason: 'dismissal preserves saved resume progress',
      );
      expect(find.byType(ContinueWatchingRow), findsNothing);
      expect(find.byKey(ContinueWatchingButton.buttonKey), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'dismissing one title keeps other titles and unlinked files of its torrent',
    (tester) async {
      final harness = await _pump(
        tester,
        const Size(1280, 900),
        items: [
          _progress(source: 'pack', animeId: '52991', minute: 20),
          _progress(source: 'older', animeId: '52991', minute: 10),
          _progress(source: 'pack', animeId: '99999', fileIndex: 3),
          _progress(source: 'pack', animeId: '', fileIndex: 4),
        ],
      );
      await tester.tap(find.byKey(ContinueWatchingButton.buttonKey));
      await tester.pumpAndSettle();
      final first = find.byKey(const ValueKey('continue_watching_anime:52991'));
      final second = find.byKey(
        const ValueKey('continue_watching_anime:99999'),
      );
      final unlinked = find.byKey(const ValueKey('continue_watching_pack'));
      expect(first, findsOneWidget);
      expect(second, findsOneWidget);
      expect(unlinked, findsOneWidget);
      await tester.tap(
        find.descendant(of: first, matching: find.byTooltip('More actions')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove from list'));
      await tester.pumpAndSettle();

      expect(first, findsNothing);
      expect(second, findsOneWidget);
      expect(unlinked, findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(
        harness.history.items
            .where((item) => item.hiddenFromContinueWatching)
            .map((item) => item.torrentKey),
        ['pack', 'older'],
      );
    },
  );

  for (final size in [const Size(390, 844), const Size(1280, 900)]) {
    testWidgets('search and history remain usable together at $size', (
      tester,
    ) async {
      await _pump(tester, size);
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      expect(find.byKey(ContinueWatchingButton.buttonKey), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'test');
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pumpAndSettle();
      final query = tester
          .widget<TextField>(find.byType(TextField))
          .controller!;
      expect(find.byKey(SearchToolbar.cancelButtonKey), findsOneWidget);
      expect(find.byKey(SearchField.clearButtonKey), findsOneWidget);
      await tester.tap(find.byKey(SearchField.clearButtonKey));
      await tester.pumpAndSettle();
      expect(query.text, isEmpty);
      expect(find.byKey(SearchToolbar.cancelButtonKey), findsOneWidget);
      expect(find.byKey(ContinueWatchingButton.buttonKey), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'test');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(SearchToolbar.cancelButtonKey));
      await tester.pumpAndSettle();
      expect(query.text, isEmpty);
      expect(
        tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
        isFalse,
      );
      expect(find.text('Popular'), findsOneWidget);
      expect(find.byKey(SearchToolbar.cancelButtonKey), findsNothing);
      expect(find.byKey(ContinueWatchingButton.buttonKey), findsOneWidget);
      await tester.tap(find.byKey(ContinueWatchingButton.buttonKey));
      await tester.pumpAndSettle();
      expect(find.byType(ContinueWatchingRow), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Escape closes history and still exits desktop search', (
    tester,
  ) async {
    await _pump(tester, const Size(1280, 900));
    await tester.tap(find.byKey(ContinueWatchingButton.buttonKey));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(ContinueWatchingRow), findsNothing);
    await tester.enterText(find.byType(TextField), 'test');
    await tester.pump(const Duration(milliseconds: 450));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
    expect(find.byKey(ContinueWatchingButton.buttonKey), findsOneWidget);
  });

  testWidgets('the disappearing history button releases keyboard focus', (
    tester,
  ) async {
    final harness = await _pump(tester, const Size(1280, 900));
    final historyButton = find.byKey(ContinueWatchingButton.buttonKey);
    final label = find.descendant(
      of: historyButton,
      matching: find.text('Continue watching'),
    );
    final focus = Focus.of(tester.element(label));
    focus.requestFocus();
    await tester.pump();
    expect(focus.hasFocus, isTrue);

    await harness.history.removeTorrent(torrentKey: 'source');
    await tester.pump();
    expect(historyButton, findsOneWidget);
    expect(focus.canRequestFocus, isFalse);
    expect(focus.hasFocus, isFalse);
    await tester.pumpAndSettle();
  });

  testWidgets('a narrow large-text phone can search and scroll all history', (
    tester,
  ) async {
    await _pump(
      tester,
      const Size(320, 640),
      textScale: 2,
      items: [for (var i = 0; i < 5; i++) _progress(source: 'source$i')],
    );
    await tester.enterText(find.byType(TextField), 'test');
    await tester.pump(const Duration(milliseconds: 450));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(SearchToolbar.cancelButtonKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ContinueWatchingButton.buttonKey));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey('continue_watching_anime:source4')),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('search still has Close when history is empty', (tester) async {
    await _pump(tester, const Size(390, 844), items: []);
    expect(find.byKey(ContinueWatchingButton.buttonKey), findsNothing);
    await tester.enterText(find.byType(TextField), 'test');
    await tester.pump(const Duration(milliseconds: 450));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(SearchToolbar.cancelButtonKey));
    await tester.pumpAndSettle();
    expect(find.byKey(SearchToolbar.cancelButtonKey), findsNothing);
    expect(find.byKey(ContinueWatchingButton.buttonKey), findsNothing);
    expect(find.text('Popular'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Future<
  ({
    List<AnimePlayerSourceArgs> openedSource,
    List<AnimePlayerArgs> openedPlayer,
    _History history,
  })
>
_pump(
  WidgetTester tester,
  Size size, {
  List<WatchProgress>? items,
  double textScale = 1,
}) async {
  setTestWindowSize(tester, size);
  final history = _History(items ?? [_progress()]);
  final cubit = WatchProgressCubit(repository: history)..load();
  final catalog = AnimeListBloc(repository: _Catalog())
    ..add(const AnimeListStarted());
  final search = AnimeSearchBloc(repository: _Catalog());
  final openedSource = <AnimePlayerSourceArgs>[];
  final openedPlayer = <AnimePlayerArgs>[];
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const AnimeListPage()),
      GoRoute(
        path: '/animes/:id',
        name: 'anime-details',
        builder: (_, state) => Scaffold(
          body: Text('Anime destination ${state.pathParameters['id']}'),
        ),
      ),
      GoRoute(
        path: '/play',
        name: 'torrent-stream-files',
        builder: (_, state) {
          openedSource.add(state.extra! as AnimePlayerSourceArgs);
          return const Scaffold(body: Text('Source destination'));
        },
      ),
      GoRoute(
        path: '/player',
        name: 'player',
        builder: (_, state) {
          openedPlayer.add(state.extra! as AnimePlayerArgs);
          return const Scaffold(body: Text('Player destination'));
        },
      ),
    ],
  );
  await tester.pumpWidget(
    MultiBlocProvider(
      providers: [
        BlocProvider.value(value: cubit),
        BlocProvider.value(value: catalog),
        BlocProvider.value(value: search),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: buildAppTheme(brightness: Brightness.dark),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    router.dispose();
    await Future.wait([cubit.close(), catalog.close(), search.close()]);
    await history.changes.close();
  });
  return (
    openedSource: openedSource,
    openedPlayer: openedPlayer,
    history: history,
  );
}

WatchProgress _progress({
  bool finished = false,
  String source = 'source',
  String? animeId,
  int minute = 0,
  int fileIndex = 2,
}) => WatchProgress(
  torrentKey: source,
  fileIndex: fileIndex,
  fileName: 'Episode 3.mkv',
  magnet: 'magnet:$source',
  sourceTitle: 'Release',
  animeId: animeId ?? source,
  animeTitle: 'An exceptionally long anime title to check wrapping',
  position: Duration(minutes: finished ? 24 : 12),
  duration: const Duration(minutes: 24),
  updatedAt: DateTime.utc(2026, 1, 1, 12, minute),
);

class _History implements WatchProgressRepository {
  _History(this.items);
  List<WatchProgress> items;
  late final StreamController<List<WatchProgress>> changes =
      StreamController<List<WatchProgress>>.broadcast(
        onListen: () => changes.add(items),
      );
  @override
  Stream<List<WatchProgress>> watchAll() => changes.stream;

  @override
  Future<void> dismissFromContinueWatching(WatchProgress progress) async {
    items = [
      for (final item in items)
        if (item.matchesContinueWatchingTarget(progress))
          item.copyWith(hiddenFromContinueWatching: true)
        else
          item,
    ];
    changes.add(items);
  }

  @override
  Future<void> removeTorrent({required String torrentKey}) async {
    items = items.where((item) => item.torrentKey != torrentKey).toList();
    changes.add(items);
  }

  @override
  Future<void> save(WatchProgress progress) async {}
  @override
  Future<WatchProgress?> find({
    required String torrentKey,
    required int fileIndex,
    String animeId = '',
  }) async => null;
}

class _Catalog implements AnimeListRepository {
  @override
  Future<AnimeListPageResult> fetchAnimePage({
    required AnimeListQuery query,
  }) async => AnimeListPageResult(
    page: query.page,
    query: query.search,
    hasMore: false,
    items: [
      for (var i = 0; i < 12; i++)
        AnimeListItem(
          anime: AnimeSummary(
            id: '$i',
            name: 'Catalog $i',
            russian: '',
            kind: 'tv',
            score: 8,
            status: 'released',
            episodes: 12,
            episodesAired: 12,
            airedOn: '2024',
            posterUrl: '',
          ),
        ),
    ],
  );
}
