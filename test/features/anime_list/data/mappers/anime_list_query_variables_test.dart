import 'package:flutter_test/flutter_test.dart';

import 'package:iris/entities/user_rate/domain/user_rate.dart';
import 'package:iris/features/anime_list/data/mappers/anime_list_query_variables.dart';
import 'package:iris/features/anime_list/domain/entities/anime_genre.dart';
import 'package:iris/features/anime_list/domain/entities/anime_list_query.dart';
import 'package:iris/features/anime_list/domain/entities/season_filter.dart';

void main() {
  test('serializes selected filters into GraphQL-friendly variables', () {
    const query = AnimeListQuery(
      page: 2,
      limit: 12,
      search: 'frieren',
      sort: AnimeListSortOption.score,
      filters: AnimeListFilters(
        kinds: {AnimeKindFilter.tv, AnimeKindFilter.movie},
        statuses: {AnimeStatusFilter.released, AnimeStatusFilter.ongoing},
      ),
    );

    expect(shikimoriAnimeListVariables(query), {
      'page': 2,
      'limit': 12,
      'search': 'frieren',
      'order': 'ranked',
      'kind': 'tv,movie',
      'status': 'released,ongoing',
      'mylist': null,
      'genre': null,
      'season': null,
      'rating': null,
      'duration': null,
      'origin': null,
      'score': null,
    });
  });

  test('omits empty filters instead of serializing blank values', () {
    const query = AnimeListQuery(page: 1, limit: 12);

    expect(shikimoriAnimeListVariables(query), {
      'page': 1,
      'limit': 12,
      'search': null,
      'order': 'popularity',
      'kind': null,
      'status': null,
      'mylist': null,
      'genre': null,
      'season': null,
      'rating': null,
      'duration': null,
      'origin': null,
      'score': null,
    });
  });

  test('serializes the list, genre, season, rating and length filters', () {
    final query = AnimeListQuery(
      page: 1,
      limit: 12,
      filters: AnimeListFilters(
        myList: {UserRateStatus.planned, UserRateStatus.watching},
        hideCompleted: true,
        genres: {
          AnimeGenre(
            id: '10',
            name: 'Fantasy',
            russian: '',
            kind: AnimeGenreKind.genre,
          ),
          AnimeGenre(
            id: '2',
            name: 'Adventure',
            russian: '',
            kind: AnimeGenreKind.genre,
          ),
        },
        seasons: {
          const SeasonFilter.year(2025),
          const SeasonFilter.decade(2010),
        },
        ratings: {AnimeRatingFilter.pg13, AnimeRatingFilter.g},
        durations: {AnimeDurationFilter.long},
      ),
    );

    final variables = shikimoriAnimeListVariables(query);
    expect(variables['mylist'], 'planned,watching,!completed');
    expect(variables['genre'], '2,10');
    expect(variables['season'], '2010_2019,2025');
    expect(variables['rating'], 'g,pg_13');
    expect(variables['duration'], 'F');
  });

  test('serializes hideInList, minScore, tv13, and origin filters', () {
    const query = AnimeListQuery(
      page: 1,
      limit: 12,
      filters: AnimeListFilters(
        kinds: {AnimeKindFilter.tv13},
        hideInList: true,
        minScore: 8,
        origins: {AnimeOriginFilter.original, AnimeOriginFilter.lightNovel},
      ),
    );

    final variables = shikimoriAnimeListVariables(query);
    expect(variables['kind'], 'tv_13');
    expect(variables['mylist'], shikimoriExcludeAllMyList);
    expect(variables['score'], 8);
    expect(variables['origin'], 'original,light_novel');
  });
}
