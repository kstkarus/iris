import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';

import 'package:iris/entities/anime/domain/anime_summary.dart';
import 'package:iris/entities/anime/domain/anime_titles.dart';
import 'package:iris/entities/friend/domain/friend.dart';
import 'package:iris/entities/user_rate/domain/user_rate.dart';
import 'package:iris/features/anime_list/domain/entities/anime_list_item.dart';
import 'package:iris/features/anime_list/domain/entities/catalog_showcase.dart';

void main() {
  AnimeListItem item(
    String id, {
    String status = 'released',
    int episodes = 12,
    int episodesAired = 12,
    double score = 8.5,
  }) => AnimeListItem(
    anime: AnimeSummary(
      id: id,
      name: 'Anime $id',
      russian: 'Аниме $id',
      kind: 'tv',
      score: score,
      status: status,
      episodes: episodes,
      episodesAired: episodesAired,
      airedOn: '2026-10-01',
      posterUrl: '',
    ),
  );

  test('isWatchableAnime keeps released titles with 0 episodesAired and drops '
      'ongoing titles with 0 episodesAired', () {
    expect(
      isWatchableAnime(
        item('1', status: 'released', episodes: 1, episodesAired: 0).anime,
      ),
      isTrue,
    );
    expect(
      isWatchableAnime(
        item('2', status: 'ongoing', episodes: 12, episodesAired: 0).anime,
      ),
      isFalse,
    );
    expect(
      isWatchableAnime(
        item('3', status: 'ongoing', episodes: 12, episodesAired: 1).anime,
      ),
      isTrue,
    );
    expect(
      isWatchableAnime(
        item('4', status: 'anons', episodes: 12, episodesAired: 0).anime,
      ),
      isFalse,
    );
  });

  test('omits sparse thisSeason and leads with lastSeason when fewer than 4 '
      'current-season titles have aired episodes', () {
    final shelves = buildCatalogShelves(
      now: DateTime(2027, 1, 5),
      signedIn: false,
      fromPlanned: const [],
      thisSeason: [
        item('cur1', status: 'ongoing', episodesAired: 1),
        item('cur2', status: 'ongoing', episodesAired: 0),
        item('cur3', status: 'anons', episodesAired: 0),
      ],
      lastSeason: [item('prev1'), item('prev2')],
      discover: [item('disc1')],
      upcoming: [item('up1', status: 'anons', episodesAired: 0)],
    );

    expect(shelves.map((shelf) => shelf.id).toList(), [
      CatalogShelfId.lastSeason,
      CatalogShelfId.discover,
      CatalogShelfId.upcoming,
    ]);
  });

  test('puts fromPlanned first when signed in and deduplicates discover '
      'against upper shelves', () {
    final shelves = buildCatalogShelves(
      now: DateTime(2027, 2, 15),
      signedIn: true,
      fromPlanned: [
        item('p1', status: 'ongoing', episodesAired: 3),
        item('p_unwatchable', status: 'ongoing', episodesAired: 0),
      ],
      thisSeason: [
        item('c1', status: 'ongoing', episodesAired: 4),
        item('c2', status: 'ongoing', episodesAired: 4),
        item('c3', status: 'ongoing', episodesAired: 4),
        item('c4', status: 'ongoing', episodesAired: 4),
      ],
      lastSeason: [item('c1'), item('l1')],
      discover: [item('p1'), item('c2'), item('l1'), item('d1'), item('d2')],
      upcoming: [item('u1', status: 'anons', episodesAired: 0)],
    );

    expect(shelves.map((s) => s.id).toList(), [
      CatalogShelfId.fromPlanned,
      CatalogShelfId.thisSeason,
      CatalogShelfId.lastSeason,
      CatalogShelfId.discover,
      CatalogShelfId.upcoming,
    ]);
    expect(shelves[0].items.map((e) => e.anime.id), ['p1']);
    expect(shelves[2].items.map((e) => e.anime.id), ['l1']);
    expect(shelves[3].items.map((e) => e.anime.id), ['d1', 'd2']);
  });

  test('deduplicates lastSeason before capping and does not exclude omitted '
      'thisSeason items from discover', () {
    final shelves = buildCatalogShelves(
      now: DateTime(2027, 2, 15),
      signedIn: true,
      fromPlanned: [item('p1')],
      thisSeason: [
        item('c1', status: 'ongoing', episodesAired: 2),
        item('c2', status: 'ongoing', episodesAired: 2),
        item('c3', status: 'ongoing', episodesAired: 2),
        item('c4', status: 'ongoing', episodesAired: 2),
      ],
      lastSeason: [
        item('p1'),
        item('c1'),
        for (var i = 1; i <= 14; i++) item('l$i'),
      ],
      discover: [item('d1')],
      upcoming: const [],
    );

    final lastSeasonShelf = shelves.firstWhere(
      (s) => s.id == CatalogShelfId.lastSeason,
    );
    expect(lastSeasonShelf.items, hasLength(catalogShelfMaxItems));
    expect(lastSeasonShelf.items.map((e) => e.anime.id), isNot(contains('p1')));
    expect(lastSeasonShelf.items.map((e) => e.anime.id), isNot(contains('c1')));

    // When sparse thisSeason is omitted, its item stays eligible for discover.
    final earlyShelves = buildCatalogShelves(
      now: DateTime(2027, 1, 5),
      signedIn: false,
      fromPlanned: [item('ignored_when_guest')],
      thisSeason: [item('sparse1', status: 'ongoing', episodesAired: 1)],
      lastSeason: [item('prev1')],
      discover: [item('sparse1'), item('ignored_when_guest')],
      upcoming: const [],
    );
    final discover = earlyShelves.firstWhere(
      (s) => s.id == CatalogShelfId.discover,
    );
    expect(discover.items.map((e) => e.anime.id), [
      'sparse1',
      'ignored_when_guest',
    ]);
  });

  test(
    'orderFriendsByRecentOnline sorts newest online first and caps count',
    () {
      final friends = [
        const Friend(id: 'no_ts', nickname: 'NoTs', avatarUrl: ''),
        Friend(
          id: 'older',
          nickname: 'Older',
          avatarUrl: '',
          lastOnlineAt: DateTime.utc(2026, 12, 1),
        ),
        Friend(
          id: 'newest',
          nickname: 'Newest',
          avatarUrl: '',
          lastOnlineAt: DateTime.utc(2027, 1, 1),
        ),
        Friend(
          id: 'middle',
          nickname: 'Middle',
          avatarUrl: '',
          lastOnlineAt: DateTime.utc(2026, 12, 20),
        ),
      ];

      final ordered = orderFriendsByRecentOnline(friends, maxCount: 3);
      expect(ordered.map((f) => f.id).toList(), ['newest', 'middle', 'older']);
    },
  );

  test('selectFriendShowcaseCandidates applies anti-spam cap, prioritizes '
      'high scores over routine episode bumps, and interleaves friends', () {
    const sasha = Friend(id: 'f1', nickname: 'Sasha', avatarUrl: '');
    const masha = Friend(id: 'f2', nickname: 'Masha', avatarUrl: '');
    const dima = Friend(id: 'f3', nickname: 'Dima', avatarUrl: '');
    final now = DateTime.utc(2027, 1, 1, 12);

    final candidates = [
      // Sasha spams 4 routine watching updates today, plus a 9/10 completed 2 days ago.
      for (var i = 1; i <= 4; i++)
        FriendActivityCandidate(
          friend: sasha,
          animeId: 's_ep_$i',
          rate: UserRate(
            id: 'se$i',
            status: UserRateStatus.watching,
            episodes: 10 + i,
          ),
          updatedAt: now.subtract(Duration(hours: i)),
        ),
      FriendActivityCandidate(
        friend: sasha,
        animeId: 's_top',
        rate: const UserRate(
          id: 'st',
          status: UserRateStatus.completed,
          episodes: 12,
          score: 9,
        ),
        updatedAt: now.subtract(const Duration(days: 2)),
      ),
      // Ignored statuses: planned, dropped, unrated onHold.
      FriendActivityCandidate(
        friend: sasha,
        animeId: 's_planned',
        rate: const UserRate(
          id: 'sp',
          status: UserRateStatus.planned,
          episodes: 0,
        ),
        updatedAt: now,
      ),
      FriendActivityCandidate(
        friend: masha,
        animeId: 'm_dropped',
        rate: const UserRate(
          id: 'md',
          status: UserRateStatus.dropped,
          episodes: 3,
          score: 4,
        ),
        updatedAt: now,
      ),
      // Masha & Dima have 2 good entries each -> total 6 (no backfill needed).
      FriendActivityCandidate(
        friend: masha,
        animeId: 'm_1',
        rate: const UserRate(
          id: 'm1',
          status: UserRateStatus.completed,
          episodes: 24,
          score: 8,
        ),
        updatedAt: now.subtract(const Duration(days: 1)),
      ),
      FriendActivityCandidate(
        friend: masha,
        animeId: 'm_2',
        rate: const UserRate(
          id: 'm2',
          status: UserRateStatus.watching,
          episodes: 1,
        ),
        updatedAt: now.subtract(const Duration(days: 3)),
      ),
      FriendActivityCandidate(
        friend: dima,
        animeId: 'd_1',
        rate: const UserRate(
          id: 'd1',
          status: UserRateStatus.completed,
          episodes: 12,
          score: 10,
        ),
        updatedAt: now.subtract(const Duration(days: 2)),
      ),
      FriendActivityCandidate(
        friend: dima,
        animeId: 'd_2',
        rate: const UserRate(
          id: 'd2',
          status: UserRateStatus.rewatching,
          episodes: 5,
        ),
        updatedAt: now.subtract(const Duration(days: 4)),
      ),
    ];

    final selected = selectFriendShowcaseCandidates(candidates);
    final selectedIds = selected.map((c) => c.animeId).toList();

    expect(selectedIds, isNot(contains('s_planned')));
    expect(selectedIds, isNot(contains('m_dropped')));
    // Each of 3 friends capped to 2 picks -> 6 total, and Sasha's 9/10 wins.
    expect(selected, hasLength(6));
    expect(selected.where((c) => c.friend.id == 'f1'), hasLength(2));
    expect(selectedIds, contains('s_top'));
    // No two consecutive cards come from the same friend.
    for (var i = 1; i < selected.length; i++) {
      expect(selected[i].friend.id, isNot(selected[i - 1].friend.id));
    }
  });

  test('buildFriendsShowcaseShelf prioritizes unwatched and planned titles '
      'ahead of completed ones', () {
    const friend = Friend(id: 'f1', nickname: 'Sasha', avatarUrl: '');
    const fRate = UserRate(
      id: 'fr1',
      status: UserRateStatus.completed,
      episodes: 12,
      score: 9,
    );
    final selected = [
      const FriendActivityCandidate(friend: friend, animeId: '1', rate: fRate),
      const FriendActivityCandidate(friend: friend, animeId: '2', rate: fRate),
      const FriendActivityCandidate(friend: friend, animeId: '3', rate: fRate),
    ];

    final shelf = buildFriendsShowcaseShelf(
      selected: selected,
      animeById: {
        '1': AnimeListItem(
          anime: item('1').anime,
          userRate: const UserRate(
            id: 'u1',
            status: UserRateStatus.completed,
            episodes: 12,
          ),
        ),
        '2': item('2'),
        '3': AnimeListItem(
          anime: item('3', status: 'ongoing', episodesAired: 0).anime,
        ),
      },
    );

    expect(shelf, isNotNull);
    // '3' dropped (unwatchable), '2' (unwatched) leads ahead of '1' (completed).
    expect(shelf!.items.map((e) => e.anime.id).toList(), ['2', '1']);
    expect(shelf.friendRates['2']?.friend.nickname, 'Sasha');
  });

  test('selectSimilarAnchorPool prefers 8+ rated entries when at least 3 exist '
      'and falls back to unrated completed entries otherwise', () {
    SimilarAnchorCandidate anchor(String id, int score) =>
        SimilarAnchorCandidate(
          anchor: CatalogShelfAnchor(
            id: id,
            titles: AnimeTitles(name: 'Anime $id'),
          ),
          score: score,
        );

    final rich = selectSimilarAnchorPool([
      anchor('a1', 10),
      anchor('a2', 9),
      anchor('a3', 8),
      anchor('a4', 0),
    ], random: math.Random(1));
    expect(rich.map((a) => a.id).toSet(), {'a1', 'a2', 'a3'});

    final sparse = selectSimilarAnchorPool([
      anchor('a1', 9),
      anchor('a2', 0),
      anchor('a3', 7),
      anchor('a4', 4),
    ], random: math.Random(1));
    expect(sparse.first.id, 'a1');
    expect(sparse.map((a) => a.id).toSet(), {'a1', 'a2', 'a3'});
  });

  test('upsertShowcaseShelf preserves early-season ordering while placing '
      'friends and similarTo between seasonal rows and discover', () {
    final base = [
      CatalogShelf(id: CatalogShelfId.fromPlanned, items: [item('0')]),
      CatalogShelf(id: CatalogShelfId.lastSeason, items: [item('1')]),
      CatalogShelf(id: CatalogShelfId.thisSeason, items: [item('2')]),
      CatalogShelf(id: CatalogShelfId.discover, items: [item('3')]),
      CatalogShelf(id: CatalogShelfId.upcoming, items: [item('4')]),
    ];

    final withSimilar = upsertShowcaseShelf(
      base,
      CatalogShelf(id: CatalogShelfId.similarTo, items: [item('5')]),
    );
    final withBoth = upsertShowcaseShelf(
      withSimilar,
      CatalogShelf(id: CatalogShelfId.friends, items: [item('6')]),
    );

    expect(withBoth.map((s) => s.id).toList(), [
      CatalogShelfId.fromPlanned,
      CatalogShelfId.lastSeason,
      CatalogShelfId.thisSeason,
      CatalogShelfId.friends,
      CatalogShelfId.similarTo,
      CatalogShelfId.discover,
      CatalogShelfId.upcoming,
    ]);
  });
}
