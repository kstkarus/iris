import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:iris/entities/anime/domain/anime_summary.dart';
import 'package:iris/entities/anime/domain/anime_titles.dart';
import 'package:iris/entities/friend/domain/friend.dart';
import 'package:iris/entities/user_rate/domain/user_rate.dart';
import 'package:iris/features/anime_list/domain/entities/anime_list_item.dart';
import 'package:iris/features/anime_list/domain/entities/catalog_showcase.dart';
import 'package:iris/features/anime_list/domain/repositories/catalog_showcase_repository.dart';
import 'package:iris/features/anime_list/presentation/cubit/catalog_showcase_cubit.dart';

void main() {
  AnimeListItem item(String id) => AnimeListItem(
    anime: AnimeSummary(
      id: id,
      name: 'Title $id',
      russian: '',
      kind: 'tv',
      score: 8.5,
      status: 'released',
      episodes: 12,
      episodesAired: 12,
      airedOn: '2026-10-01',
      posterUrl: '',
    ),
  );

  test('loads once, shuffles discover without duplicates, and reacts locally '
      'to list changes', () async {
    final changes = StreamController<UserRateChange>.broadcast();
    addTearDown(changes.close);

    final repository = _FakeCatalogShowcaseRepository(
      shelves: [
        CatalogShelf(id: CatalogShelfId.fromPlanned, items: [item('1')]),
        CatalogShelf(id: CatalogShelfId.lastSeason, items: [item('2')]),
        CatalogShelf(
          id: CatalogShelfId.discover,
          items: [item('3'), item('4')],
          canShuffle: true,
        ),
      ],
      // '3' was in previous discover, '2' is in lastSeason: '5','6' must lead.
      shuffledDiscover: [item('2'), item('3'), item('5'), item('6')],
      plannedShelf: [item('9')],
    );

    final cubit = CatalogShowcaseCubit(
      repository: repository,
      rateChanges: changes.stream,
    )..accountChanged(signedIn: true, reload: false);
    addTearDown(cubit.close);

    await cubit.load();
    await cubit.load();
    expect(repository.fetchCount, 1);

    // Shuffle skips '2' (in lastSeason) and places fresh '5','6' ahead of '3'.
    await cubit.shuffleDiscover();
    final discover = cubit.state.shelves.firstWhere(
      (s) => s.id == CatalogShelfId.discover,
    );
    expect(discover.items.map((e) => e.anime.id), ['5', '6', '3']);

    // Moving '1' out of Planned removes the empty fromPlanned shelf locally.
    changes.add(
      const UserRateMutation(
        '1',
        UserRate(id: 'r1', status: UserRateStatus.watching, episodes: 1),
        previousStatus: UserRateStatus.planned,
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(
      cubit.state.shelves.any((s) => s.id == CatalogShelfId.fromPlanned),
      isFalse,
    );

    // Adding '5' as Planned removes it from Discover and refreshes From Planned
    // without reloading the entire showcase.
    changes.add(
      const UserRateMutation(
        '5',
        UserRate(id: 'r5', status: UserRateStatus.planned, episodes: 0),
        previousStatus: null,
      ),
    );
    await Future<void>.delayed(Duration.zero);
    final updatedDiscover = cubit.state.shelves.firstWhere(
      (s) => s.id == CatalogShelfId.discover,
    );
    expect(updatedDiscover.items.map((e) => e.anime.id), ['6', '3']);
    final refreshedPlanned = cubit.state.shelves.firstWhere(
      (s) => s.id == CatalogShelfId.fromPlanned,
    );
    expect(refreshedPlanned.items.map((e) => e.anime.id), ['9']);
    expect(repository.plannedFetchCount, 1);
    expect(repository.fetchCount, 1);

    // Signing out reloads the showcase.
    cubit.accountChanged(signedIn: false);
    await Future<void>.delayed(Duration.zero);
    expect(repository.fetchCount, 2);
  });

  test('syncAuth waits during AuthRestoring and fetches once when auth settles '
      'for signed-in or guest sessions', () async {
    final signedInRepo = _FakeCatalogShowcaseRepository(
      shelves: [
        CatalogShelf(id: CatalogShelfId.lastSeason, items: [item('1')]),
      ],
      shuffledDiscover: const [],
    );
    final signedInCubit = CatalogShowcaseCubit(repository: signedInRepo);
    addTearDown(signedInCubit.close);

    signedInCubit.syncAuth(restoring: true, accountId: null);
    expect(signedInCubit.state.isInitialLoading, isTrue);
    expect(signedInRepo.fetchCount, 0);

    // Restoring resolves to a signed-in account: fetches once with signedIn=true.
    signedInCubit.syncAuth(restoring: false, accountId: '42');
    await Future<void>.delayed(Duration.zero);
    expect(signedInRepo.fetchCount, 1);
    expect(signedInRepo.lastSignedIn, isTrue);

    // Same account re-emitted (e.g. profile refresh): no extra fetch.
    signedInCubit.syncAuth(restoring: false, accountId: '42');
    await Future<void>.delayed(Duration.zero);
    expect(signedInRepo.fetchCount, 1);

    // Switching to another account reloads.
    signedInCubit.syncAuth(restoring: false, accountId: '99');
    await Future<void>.delayed(Duration.zero);
    expect(signedInRepo.fetchCount, 2);

    // Guest restore: restoring -> signedOut still triggers the guest load.
    final guestRepo = _FakeCatalogShowcaseRepository(
      shelves: [
        CatalogShelf(id: CatalogShelfId.lastSeason, items: [item('1')]),
      ],
      shuffledDiscover: const [],
    );
    final guestCubit = CatalogShowcaseCubit(repository: guestRepo);
    addTearDown(guestCubit.close);

    guestCubit.syncAuth(restoring: true, accountId: null);
    expect(guestRepo.fetchCount, 0);
    guestCubit.syncAuth(restoring: false, accountId: null);
    await Future<void>.delayed(Duration.zero);
    expect(guestRepo.fetchCount, 1);
    expect(guestRepo.lastSignedIn, isFalse);
    expect(guestRepo.friendsFetchCount, 0);
    expect(guestRepo.anchorsFetchCount, 0);
  });

  test('loads friends and similarTo lazily for signed-in users, switches '
      'anchors, reacts to list additions, and isolates errors', () async {
    final changes = StreamController<UserRateChange>.broadcast();
    addTearDown(changes.close);

    const anchor1 = CatalogShelfAnchor(
      id: 'a1',
      titles: AnimeTitles(name: 'Empty Anchor'),
    );
    const anchor2 = CatalogShelfAnchor(
      id: 'a2',
      titles: AnimeTitles(name: 'Frieren'),
    );
    const anchor3 = CatalogShelfAnchor(
      id: 'a3',
      titles: AnimeTitles(name: 'Mob Psycho'),
    );
    const friend = Friend(id: 'f1', nickname: 'Sasha', avatarUrl: '');
    final friendsShelf = CatalogShelf(
      id: CatalogShelfId.friends,
      items: [item('50')],
      friendRates: const {
        '50': FriendRate(
          friend: friend,
          rate: UserRate(
            id: 'r50',
            status: UserRateStatus.completed,
            episodes: 12,
            score: 9,
          ),
        ),
      },
    );

    final repository = _FakeCatalogShowcaseRepository(
      shelves: [
        CatalogShelf(id: CatalogShelfId.lastSeason, items: [item('1')]),
        CatalogShelf(
          id: CatalogShelfId.discover,
          items: [item('2')],
          canShuffle: true,
        ),
      ],
      shuffledDiscover: const [],
      friendsShelf: friendsShelf,
      similarAnchors: const [anchor1, anchor2, anchor3],
      similarByAnchor: {
        'a1': const [],
        'a2': [item('10'), item('11')],
        'a3': [item('20'), item('21')],
      },
    );

    final cubit = CatalogShowcaseCubit(
      repository: repository,
      rateChanges: changes.stream,
    );
    addTearDown(cubit.close);

    cubit.syncAuth(restoring: false, accountId: '42');
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    expect(cubit.state.shelves.map((s) => s.id).toList(), [
      CatalogShelfId.lastSeason,
      CatalogShelfId.friends,
      CatalogShelfId.similarTo,
      CatalogShelfId.discover,
    ]);
    // Skipped empty anchor1 and landed on anchor2.
    final initialSimilar = cubit.state.shelves.firstWhere(
      (s) => s.id == CatalogShelfId.similarTo,
    );
    expect(initialSimilar.anchor, anchor2);
    expect(initialSimilar.canSwitchAnchor, isTrue);
    expect(initialSimilar.items.map((e) => e.anime.id), ['10', '11']);

    // Adding '10' to the user's list removes it locally from similarTo.
    changes.add(
      const UserRateMutation(
        '10',
        UserRate(id: 'u10', status: UserRateStatus.planned, episodes: 0),
        previousStatus: null,
      ),
    );
    await Future<void>.delayed(Duration.zero);
    final afterAdd = cubit.state.shelves.firstWhere(
      (s) => s.id == CatalogShelfId.similarTo,
    );
    expect(afterAdd.items.map((e) => e.anime.id), ['11']);

    // Switching anchor moves to anchor3.
    await cubit.switchSimilarAnchor();
    final switched = cubit.state.shelves.firstWhere(
      (s) => s.id == CatalogShelfId.similarTo,
    );
    expect(switched.anchor, anchor3);
    expect(switched.items.map((e) => e.anime.id), ['20', '21']);
  });

  test('ignores late friends shelf after signing out and isolates friend '
      'fetch errors from similarTo', () async {
    final friendsGate = Completer<CatalogShelf?>();
    final repo = _FakeCatalogShowcaseRepository(
      shelves: [
        CatalogShelf(id: CatalogShelfId.lastSeason, items: [item('1')]),
      ],
      shuffledDiscover: const [],
      friendsCompleter: friendsGate,
      similarAnchors: const [
        CatalogShelfAnchor(
          id: 'a1',
          titles: AnimeTitles(name: 'Frieren'),
        ),
      ],
      similarByAnchor: {
        'a1': [item('10')],
      },
    );

    final cubit = CatalogShowcaseCubit(repository: repo);
    addTearDown(cubit.close);

    cubit.syncAuth(restoring: false, accountId: '42');
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(
      cubit.state.shelves.any((s) => s.id == CatalogShelfId.similarTo),
      isTrue,
    );

    // Sign out before the slow friends call resolves.
    cubit.syncAuth(restoring: false, accountId: null);
    await Future<void>.delayed(Duration.zero);
    friendsGate.complete(
      CatalogShelf(id: CatalogShelfId.friends, items: [item('99')]),
    );
    await Future<void>.delayed(Duration.zero);

    expect(
      cubit.state.shelves.any((s) => s.id == CatalogShelfId.friends),
      isFalse,
    );
    expect(
      cubit.state.shelves.any((s) => s.id == CatalogShelfId.similarTo),
      isFalse,
    );

    // Error on friends never blocks similarTo on a fresh signed-in session.
    final failingFriendsRepo = _FakeCatalogShowcaseRepository(
      shelves: [
        CatalogShelf(id: CatalogShelfId.lastSeason, items: [item('1')]),
      ],
      shuffledDiscover: const [],
      throwOnFriends: true,
      similarAnchors: const [
        CatalogShelfAnchor(
          id: 'a1',
          titles: AnimeTitles(name: 'Frieren'),
        ),
      ],
      similarByAnchor: {
        'a1': [item('10')],
      },
    );
    final isolatedCubit = CatalogShowcaseCubit(repository: failingFriendsRepo);
    addTearDown(isolatedCubit.close);

    isolatedCubit.syncAuth(restoring: false, accountId: '7');
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    expect(isolatedCubit.state.shelves.map((s) => s.id).toList(), [
      CatalogShelfId.lastSeason,
      CatalogShelfId.similarTo,
    ]);
  });
}

class _FakeCatalogShowcaseRepository implements CatalogShowcaseRepository {
  _FakeCatalogShowcaseRepository({
    required this.shelves,
    required this.shuffledDiscover,
    this.plannedShelf = const [],
    this.friendsShelf,
    this.friendsCompleter,
    this.throwOnFriends = false,
    this.similarAnchors = const [],
    this.similarByAnchor = const {},
  });

  final List<CatalogShelf> shelves;
  final List<AnimeListItem> shuffledDiscover;
  final List<AnimeListItem> plannedShelf;
  final CatalogShelf? friendsShelf;
  final Completer<CatalogShelf?>? friendsCompleter;
  final bool throwOnFriends;
  final List<CatalogShelfAnchor> similarAnchors;
  final Map<String, List<AnimeListItem>> similarByAnchor;
  int fetchCount = 0;
  int plannedFetchCount = 0;
  int friendsFetchCount = 0;
  int anchorsFetchCount = 0;
  bool? lastSignedIn;

  @override
  Future<CatalogShowcase> fetchShowcase({
    required bool signedIn,
    DateTime? now,
  }) async {
    fetchCount++;
    lastSignedIn = signedIn;
    return CatalogShowcase(
      shelves: shelves,
      generatedAt: now ?? DateTime(2027),
    );
  }

  @override
  Future<List<AnimeListItem>> fetchDiscoverShelf({
    required bool signedIn,
  }) async => shuffledDiscover;

  @override
  Future<List<AnimeListItem>> fetchPlannedShelf() async {
    plannedFetchCount++;
    return plannedShelf;
  }

  @override
  Future<CatalogShelf?> fetchFriendsShelf({required String userId}) {
    friendsFetchCount++;
    if (throwOnFriends) return Future.error(StateError('friends failed'));
    return friendsCompleter?.future ?? Future.value(friendsShelf);
  }

  @override
  Future<List<CatalogShelfAnchor>> fetchSimilarAnchors({
    required String userId,
  }) async {
    anchorsFetchCount++;
    return similarAnchors;
  }

  @override
  Future<List<AnimeListItem>> fetchSimilarForAnchor({
    required String anchorId,
  }) async => similarByAnchor[anchorId] ?? const [];
}
