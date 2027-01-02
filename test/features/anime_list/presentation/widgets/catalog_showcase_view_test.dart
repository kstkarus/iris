import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:iris/entities/anime/domain/anime_summary.dart';
import 'package:iris/entities/anime/domain/anime_titles.dart';
import 'package:iris/entities/friend/domain/friend.dart';
import 'package:iris/entities/user_rate/domain/user_rate.dart';
import 'package:iris/features/anime_list/domain/entities/anime_list_item.dart';
import 'package:iris/features/anime_list/domain/entities/anime_list_page_result.dart';
import 'package:iris/features/anime_list/domain/entities/anime_list_query.dart';
import 'package:iris/features/anime_list/domain/entities/catalog_showcase.dart';
import 'package:iris/features/anime_list/domain/entities/season_filter.dart';
import 'package:iris/features/anime_list/domain/repositories/anime_list_repository.dart';
import 'package:iris/features/anime_list/domain/repositories/catalog_showcase_repository.dart';
import 'package:iris/features/anime_list/domain/repositories/search_history_repository.dart';
import 'package:iris/features/anime_list/presentation/bloc/anime_search_bloc.dart';
import 'package:iris/features/anime_list/presentation/cubit/catalog_showcase_cubit.dart';
import 'package:iris/features/anime_list/presentation/cubit/search_history_cubit.dart';
import 'package:iris/features/anime_list/presentation/pages/catalog_showcase_page.dart';
import 'package:iris/features/anime_list/presentation/widgets/horizontal_anime_carousel.dart';
import 'package:iris/shared/widgets/app_skeleton.dart';
import 'package:iris/shared/widgets/poster_image.dart';
import 'package:iris/shared/widgets/search_toolbar.dart';

import '../../../../helpers/test_app.dart';
import '../../../../helpers/test_window.dart';

void main() {
  AnimeListItem item(String id, String name) => AnimeListItem(
    anime: AnimeSummary(
      id: id,
      name: name,
      russian: name,
      kind: 'tv',
      score: 8.7,
      status: 'released',
      episodes: 12,
      episodesAired: 12,
      airedOn: '2026-10-01',
      posterUrl: '',
    ),
  );

  for (final entry in TestWindowSizes.all.entries) {
    testWidgets('lays out the showcase without overflow on ${entry.key}', (
      tester,
    ) async {
      setTestWindowSize(tester, entry.value);
      final repository = _FakeShowcaseRepository(
        shelves: [
          CatalogShelf(
            id: CatalogShelfId.lastSeason,
            season: const SeasonFilter.season(AnimeSeason.fall, 2026),
            items: [item('1', 'Frieren'), item('2', 'Dandadan')],
            browsePreset: const CatalogBrowsePreset(
              sort: AnimeListSortOption.score,
              filters: AnimeListFilters(minScore: 7),
            ),
          ),
          CatalogShelf(
            id: CatalogShelfId.discover,
            items: [item('3', 'Odd Taxi')],
            canShuffle: true,
          ),
        ],
        shuffled: [item('4', 'Ping Pong')],
      );
      final cubit = CatalogShowcaseCubit(repository: repository)..load();
      addTearDown(cubit.close);

      await tester.pumpWidget(_wrap(cubit));
      await tester.pumpAndSettle();

      expect(find.textContaining('Last season'), findsOneWidget);
      expect(find.text('Frieren'), findsOneWidget);
      expect(find.text('Odd Taxi'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'lays out in Russian at 320 dp and 2.0 text scale without overflow',
    (tester) async {
      setTestWindowSize(tester, const Size(320, 720));
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final repository = _FakeShowcaseRepository(
        shelves: [
          CatalogShelf(
            id: CatalogShelfId.fromPlanned,
            items: [item('0', 'Monster')],
          ),
          CatalogShelf(
            id: CatalogShelfId.lastSeason,
            season: const SeasonFilter.season(AnimeSeason.fall, 2026),
            items: [item('1', 'Frieren'), item('2', 'Dandadan')],
            browsePreset: const CatalogBrowsePreset(
              sort: AnimeListSortOption.score,
              filters: AnimeListFilters(minScore: 7),
            ),
          ),
          CatalogShelf(
            id: CatalogShelfId.friends,
            items: [item('5', 'Vinland Saga')],
            friendRates: const {
              '5': FriendRate(
                friend: Friend(
                  id: 'f1',
                  nickname: 'ОченьДлинныйНикДруга',
                  avatarUrl: '',
                ),
                rate: UserRate(
                  id: 'fr1',
                  status: UserRateStatus.watching,
                  episodes: 10,
                  score: 10,
                ),
              ),
            },
          ),
          CatalogShelf(
            id: CatalogShelfId.similarTo,
            items: [item('6', 'Mushishi')],
            anchor: const CatalogShelfAnchor(
              id: 'a1',
              titles: AnimeTitles(
                name: 'Sousou no Frieren',
                russian: 'Провожающая в последний путь Фрирен (очень длинное)',
              ),
            ),
            canSwitchAnchor: true,
          ),
          CatalogShelf(
            id: CatalogShelfId.discover,
            items: [item('3', 'Odd Taxi')],
            canShuffle: true,
          ),
        ],
        shuffled: [item('4', 'Ping Pong')],
      );
      final cubit = CatalogShowcaseCubit(repository: repository)..load();
      addTearDown(cubit.close);

      await tester.pumpWidget(
        testApp(
          MultiBlocProvider(
            providers: [
              BlocProvider.value(value: cubit),
              BlocProvider(
                create: (_) => AnimeSearchBloc(repository: _EmptyListRepo()),
              ),
              BlocProvider(
                create: (_) =>
                    SearchHistoryCubit(repository: _MemorySearchHistory()),
              ),
            ],
            child: const CatalogShowcasePage(),
          ),
          locale: const Locale('ru'),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Shuffle shows busy state without overflow and shelf header opens browse',
    (tester) async {
      setTestWindowSize(tester, TestWindowSizes.desktop);
      CatalogBrowsePreset? openedPreset;
      final shuffleGate = Completer<List<AnimeListItem>>();
      final repository = _FakeShowcaseRepository(
        shelves: [
          CatalogShelf(
            id: CatalogShelfId.lastSeason,
            items: [item('1', 'Frieren')],
            browsePreset: const CatalogBrowsePreset(
              sort: AnimeListSortOption.score,
              filters: AnimeListFilters(minScore: 7),
            ),
          ),
          CatalogShelf(
            id: CatalogShelfId.discover,
            items: [item('3', 'Odd Taxi')],
            canShuffle: true,
          ),
        ],
        shuffled: [item('4', 'Ping Pong')],
        shuffleCompleter: shuffleGate,
      );
      final cubit = CatalogShowcaseCubit(repository: repository)..load();
      addTearDown(cubit.close);

      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => MultiBlocProvider(
              providers: [
                BlocProvider.value(value: cubit),
                BlocProvider(
                  create: (_) => AnimeSearchBloc(repository: _EmptyListRepo()),
                ),
                BlocProvider(
                  create: (_) =>
                      SearchHistoryCubit(repository: _MemorySearchHistory()),
                ),
              ],
              child: const CatalogShowcasePage(),
            ),
            routes: [
              GoRoute(
                path: 'browse',
                name: 'catalog-browse',
                builder: (_, state) {
                  openedPreset = state.extra as CatalogBrowsePreset?;
                  return const Scaffold(body: Text('Browse Screen'));
                },
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(testRouterApp(router));
      await tester.pumpAndSettle();

      // Pump while shuffle is in flight so the busy button layout is verified.
      await tester.tap(find.byKey(const Key('catalog_discover_shuffle')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);

      shuffleGate.complete([item('4', 'Ping Pong')]);
      await tester.pumpAndSettle();
      expect(find.text('Ping Pong'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('catalog_shelf_header_lastSeason')),
      );
      await tester.pumpAndSettle();

      expect(find.text('Browse Screen'), findsOneWidget);
      expect(openedPreset?.sort, AnimeListSortOption.score);
      expect(openedPreset?.filters.minScore, 7);
      expect(openedPreset?.title, 'Last season');
    },
  );

  testWidgets(
    'applying filters from showcase pops modal before pushing browse, and '
    'search filter chips reset when exiting search',
    (tester) async {
      setTestWindowSize(tester, TestWindowSizes.desktop);
      CatalogBrowsePreset? openedPreset;
      final repository = _FakeShowcaseRepository(
        shelves: [
          CatalogShelf(
            id: CatalogShelfId.lastSeason,
            items: [item('1', 'Frieren')],
          ),
        ],
        shuffled: const [],
      );
      final cubit = CatalogShowcaseCubit(repository: repository)..load();
      final searchBloc = AnimeSearchBloc(repository: _EmptyListRepo());
      addTearDown(cubit.close);
      addTearDown(searchBloc.close);

      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => MultiBlocProvider(
              providers: [
                BlocProvider.value(value: cubit),
                BlocProvider.value(value: searchBloc),
                BlocProvider(
                  create: (_) =>
                      SearchHistoryCubit(repository: _MemorySearchHistory()),
                ),
              ],
              child: const CatalogShowcasePage(),
            ),
            routes: [
              GoRoute(
                path: 'browse',
                name: 'catalog-browse',
                builder: (_, state) {
                  openedPreset = state.extra as CatalogBrowsePreset?;
                  return const Scaffold(body: Text('Browse Screen'));
                },
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(testRouterApp(router));
      await tester.pumpAndSettle();

      // Search with a query, apply a filter, verify chip renders, then cancel.
      await tester.enterText(find.byType(TextField), 'frieren');
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Filter & sort'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Movie'));
      await tester.tap(find.text('Show results'));
      await tester.pumpAndSettle();

      expect(searchBloc.state.filters.kinds, {AnimeKindFilter.movie});
      expect(find.byTooltip('Remove “Movie” filter'), findsOneWidget);

      await tester.tap(find.byKey(SearchToolbar.cancelButtonKey));
      await tester.pumpAndSettle();
      expect(searchBloc.state.filters.hasAny, isFalse);

      // Opening filters from the showcase (or empty search) pushes /browse.
      await tester.tap(find.text('Filter & sort'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Movie'));
      await tester.tap(find.text('Show results'));
      await tester.pumpAndSettle();

      expect(find.text('Browse Screen'), findsOneWidget);
      expect(openedPreset?.filters.kinds, {AnimeKindFilter.movie});
    },
  );

  testWidgets(
    'hides Planned badge on From Planned shelf, keeps it on Coming soon, and '
    'refreshes showcase on F5 and Ctrl+R',
    (tester) async {
      setTestWindowSize(tester, TestWindowSizes.desktop);
      const plannedRate = UserRate(
        id: '10',
        status: UserRateStatus.planned,
        episodes: 0,
      );
      final repository = _FakeShowcaseRepository(
        shelves: [
          CatalogShelf(
            id: CatalogShelfId.fromPlanned,
            items: [
              AnimeListItem(
                anime: item('1', 'Horimiya').anime,
                userRate: plannedRate,
              ),
            ],
          ),
          CatalogShelf(
            id: CatalogShelfId.upcoming,
            items: [
              AnimeListItem(
                anime: item('2', 'Dandadan 3').anime,
                userRate: plannedRate,
              ),
            ],
          ),
        ],
        shuffled: const [],
      );
      final cubit = CatalogShowcaseCubit(repository: repository)..load();
      addTearDown(cubit.close);

      await tester.pumpWidget(_wrap(cubit));
      await tester.pumpAndSettle();

      // Only the Coming soon card shows the "Planned" badge (1, not 2).
      expect(find.text('Planned'), findsOneWidget);
      expect(repository.fetchCount, 1);

      await tester.sendKeyEvent(LogicalKeyboardKey.f5);
      await tester.pumpAndSettle();
      expect(repository.fetchCount, 2);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyR);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyR);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(repository.fetchCount, 3);
    },
  );

  testWidgets(
    'renders From friends footer and switches Similar-to anchor via Another',
    (tester) async {
      setTestWindowSize(tester, TestWindowSizes.desktop);
      const anchor1 = CatalogShelfAnchor(
        id: 'a1',
        titles: AnimeTitles(name: 'Frieren', english: 'Frieren'),
      );
      const anchor2 = CatalogShelfAnchor(
        id: 'a2',
        titles: AnimeTitles(name: 'Mob Psycho', english: 'Mob Psycho'),
      );
      final switchGate = Completer<List<AnimeListItem>>();
      final repository = _FakeShowcaseRepository(
        shelves: [
          CatalogShelf(
            id: CatalogShelfId.lastSeason,
            items: [item('1', 'Dandadan')],
          ),
        ],
        shuffled: const [],
        friendsShelf: CatalogShelf(
          id: CatalogShelfId.friends,
          items: [
            AnimeListItem(
              anime: item('2', 'Vinland Saga').anime,
              userRate: const UserRate(
                id: 'mine',
                status: UserRateStatus.planned,
                episodes: 0,
              ),
            ),
          ],
          friendRates: const {
            '2': FriendRate(
              friend: Friend(id: 'f1', nickname: 'Sasha', avatarUrl: ''),
              rate: UserRate(
                id: 'fr2',
                status: UserRateStatus.completed,
                episodes: 12,
                score: 9,
              ),
            ),
          },
        ),
        similarAnchors: const [anchor1, anchor2],
        similarByAnchor: {
          'a1': [item('10', 'Mushishi')],
        },
        similarSwitchCompleter: switchGate,
      );
      final cubit = CatalogShowcaseCubit(repository: repository)
        ..syncAuth(restoring: false, accountId: '42');
      addTearDown(cubit.close);

      await tester.pumpWidget(_wrap(cubit));
      await tester.pumpAndSettle();

      // Friends shelf renders both the friend's footer and user's own badge.
      expect(find.text('From friends'), findsOneWidget);
      expect(find.text('Sasha'), findsOneWidget);
      expect(find.text('9/10'), findsOneWidget);
      expect(find.text('Planned'), findsOneWidget);

      // Similar-to shelf renders static prefix outside AppSkeleton and wraps
      // only the quoted anchor name in AppSkeleton while switching.
      expect(find.text('Similar to '), findsOneWidget);
      expect(find.text('“Frieren”'), findsOneWidget);
      expect(
        find.ancestor(
          of: find.text('Similar to '),
          matching: find.byType(AppSkeleton),
        ),
        findsNothing,
      );
      expect(find.text('Mushishi'), findsOneWidget);

      await tester.ensureVisible(
        find.byKey(const Key('catalog_similar_switch')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('catalog_similar_switch')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);
      final titleSkeleton = tester.widget<AppSkeleton>(
        find.descendant(
          of: find.byKey(const ValueKey('catalog_shelf_header_similarTo')),
          matching: find.byType(AppSkeleton),
        ),
      );
      expect(titleSkeleton.enabled, isTrue);

      switchGate.complete([item('20', 'One Punch Man')]);
      await tester.pumpAndSettle();
      expect(find.text('Similar to '), findsOneWidget);
      expect(find.text('“Mob Psycho”'), findsOneWidget);
      expect(find.text('One Punch Man'), findsOneWidget);
    },
  );

  testWidgets(
    'initial loading skeletons use AppSkeleton headers aligned with loaded shelves',
    (tester) async {
      setTestWindowSize(tester, const Size(390, 900));
      final showcaseGate = Completer<CatalogShowcase>();
      final repository = _FakeShowcaseRepository(
        shelves: const [],
        shuffled: const [],
        showcaseCompleter: showcaseGate,
      );
      final cubit = CatalogShowcaseCubit(repository: repository)..load();
      addTearDown(cubit.close);

      await tester.pumpWidget(_wrap(cubit));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // Each skeleton shelf wraps its header in AppSkeleton (no raw bar).
      final skeleton0 = find.byKey(const ValueKey('shelf_skeleton_0'));
      final skeleton1 = find.byKey(const ValueKey('shelf_skeleton_1'));
      expect(skeleton0, findsOneWidget);
      expect(skeleton1, findsOneWidget);
      expect(
        find.descendant(of: skeleton0, matching: find.byType(AppSkeleton)),
        findsNWidgets(2),
      );

      final loadingCarousel0Rect = tester.getRect(
        find.descendant(
          of: skeleton0,
          matching: find.byType(HorizontalAnimeCarousel),
        ),
      );
      final loadingPoster0Rect = tester.getRect(
        find
            .descendant(of: skeleton0, matching: find.byType(PosterImage))
            .first,
      );
      final loadingCarousel1Rect = tester.getRect(
        find.descendant(
          of: skeleton1,
          matching: find.byType(HorizontalAnimeCarousel),
        ),
      );

      showcaseGate.complete(
        CatalogShowcase(
          generatedAt: DateTime(2027),
          shelves: [
            CatalogShelf(
              id: CatalogShelfId.thisSeason,
              season: const SeasonFilter.season(AnimeSeason.winter, 2027),
              items: [item('1', 'Frieren'), item('2', 'Dandadan')],
            ),
            CatalogShelf(
              id: CatalogShelfId.lastSeason,
              season: const SeasonFilter.season(AnimeSeason.fall, 2026),
              items: [item('3', 'Odd Taxi'), item('4', 'Ping Pong')],
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      final loadedCarousels = find.byType(HorizontalAnimeCarousel);
      final loadedCarousel0Rect = tester.getRect(loadedCarousels.at(0));
      final loadedCarousel1Rect = tester.getRect(loadedCarousels.at(1));
      final loadedPoster0Rect = tester.getRect(
        find
            .descendant(
              of: loadedCarousels.at(0),
              matching: find.byType(PosterImage),
            )
            .first,
      );

      expect(loadedCarousel0Rect.topLeft, loadingCarousel0Rect.topLeft);
      expect(loadedPoster0Rect, loadingPoster0Rect);
      expect(loadedCarousel1Rect.topLeft, loadingCarousel1Rect.topLeft);
    },
  );

  testWidgets(
    'keeps shelf action buttons on the same row as long titles on phones',
    (tester) async {
      setTestWindowSize(tester, const Size(360, 900));
      final repository = _FakeShowcaseRepository(
        shelves: [
          CatalogShelf(
            id: CatalogShelfId.similarTo,
            items: [item('1', 'Mushishi')],
            anchor: const CatalogShelfAnchor(
              id: 'a1',
              titles: AnimeTitles(
                name: 'Sousou no Frieren',
                russian:
                    'Провожающая в последний путь Фрирен (очень длинное название)',
              ),
            ),
            canSwitchAnchor: true,
          ),
          CatalogShelf(
            id: CatalogShelfId.discover,
            items: [item('2', 'Odd Taxi')],
            canShuffle: true,
          ),
        ],
        shuffled: [item('3', 'Ping Pong')],
      );
      final cubit = CatalogShowcaseCubit(repository: repository)..load();
      addTearDown(cubit.close);

      await tester.pumpWidget(
        testApp(
          MultiBlocProvider(
            providers: [
              BlocProvider.value(value: cubit),
              BlocProvider(
                create: (_) => AnimeSearchBloc(repository: _EmptyListRepo()),
              ),
              BlocProvider(
                create: (_) =>
                    SearchHistoryCubit(repository: _MemorySearchHistory()),
              ),
            ],
            child: const CatalogShowcasePage(),
          ),
          locale: const Locale('ru'),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final similarHeaderRect = tester.getRect(
        find.byKey(const ValueKey('catalog_shelf_header_similarTo')),
      );
      final similarButtonRect = tester.getRect(
        find.byKey(const Key('catalog_similar_switch')),
      );
      expect(
        similarButtonRect.center.dy,
        closeTo(similarHeaderRect.center.dy, 1),
      );
      expect(
        similarButtonRect.left,
        greaterThanOrEqualTo(similarHeaderRect.right),
      );

      final discoverHeaderRect = tester.getRect(
        find.byKey(const ValueKey('catalog_shelf_header_discover')),
      );
      final discoverButtonRect = tester.getRect(
        find.byKey(const Key('catalog_discover_shuffle')),
      );
      expect(
        discoverButtonRect.center.dy,
        closeTo(discoverHeaderRect.center.dy, 1),
      );
      expect(
        discoverButtonRect.left,
        greaterThanOrEqualTo(discoverHeaderRect.right),
      );
    },
  );
}

Widget _wrap(CatalogShowcaseCubit cubit) => testApp(
  MultiBlocProvider(
    providers: [
      BlocProvider.value(value: cubit),
      BlocProvider(
        create: (_) => AnimeSearchBloc(repository: _EmptyListRepo()),
      ),
      BlocProvider(
        create: (_) => SearchHistoryCubit(repository: _MemorySearchHistory()),
      ),
    ],
    child: const CatalogShowcasePage(),
  ),
);

class _FakeShowcaseRepository implements CatalogShowcaseRepository {
  _FakeShowcaseRepository({
    required this.shelves,
    required this.shuffled,
    this.showcaseCompleter,
    this.shuffleCompleter,
    this.friendsShelf,
    this.similarAnchors = const [],
    this.similarByAnchor = const {},
    this.similarSwitchCompleter,
  });

  final List<CatalogShelf> shelves;
  final List<AnimeListItem> shuffled;
  final Completer<CatalogShowcase>? showcaseCompleter;
  final Completer<List<AnimeListItem>>? shuffleCompleter;
  final CatalogShelf? friendsShelf;
  final List<CatalogShelfAnchor> similarAnchors;
  final Map<String, List<AnimeListItem>> similarByAnchor;
  final Completer<List<AnimeListItem>>? similarSwitchCompleter;
  int fetchCount = 0;

  @override
  Future<CatalogShowcase> fetchShowcase({
    required bool signedIn,
    DateTime? now,
  }) async {
    fetchCount++;
    if (showcaseCompleter case final completer?) {
      return completer.future;
    }
    return CatalogShowcase(
      shelves: shelves,
      generatedAt: now ?? DateTime(2027),
    );
  }

  @override
  Future<List<AnimeListItem>> fetchDiscoverShelf({required bool signedIn}) =>
      shuffleCompleter?.future ?? Future.value(shuffled);

  @override
  Future<List<AnimeListItem>> fetchPlannedShelf() async => const [];

  @override
  Future<CatalogShelf?> fetchFriendsShelf({required String userId}) async =>
      friendsShelf;

  @override
  Future<List<CatalogShelfAnchor>> fetchSimilarAnchors({
    required String userId,
  }) async => similarAnchors;

  @override
  Future<List<AnimeListItem>> fetchSimilarForAnchor({
    required String anchorId,
  }) {
    if (similarByAnchor.containsKey(anchorId)) {
      return Future.value(similarByAnchor[anchorId]!);
    }
    return similarSwitchCompleter?.future ?? Future.value(const []);
  }
}

class _EmptyListRepo implements AnimeListRepository {
  @override
  Future<AnimeListPageResult> fetchAnimePage({
    required AnimeListQuery query,
  }) async =>
      const AnimeListPageResult(items: [], page: 1, hasMore: false, query: '');
}

class _MemorySearchHistory implements SearchHistoryRepository {
  @override
  List<String> read() => const [];

  @override
  Future<void> save(List<String> queries) async {}
}
