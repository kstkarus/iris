import 'package:flutter_test/flutter_test.dart';

import 'package:iris/entities/anime/domain/anime_summary.dart';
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
}
