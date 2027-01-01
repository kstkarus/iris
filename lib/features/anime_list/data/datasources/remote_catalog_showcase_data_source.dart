import 'package:iris/entities/anime/data/shikimori_anime_summary.dart';
import 'package:iris/features/anime_list/data/mappers/anime_list_query_variables.dart';
import 'package:iris/features/anime_list/data/models/shikimori_anime_dto.dart';
import 'package:iris/features/anime_list/domain/entities/season_filter.dart';
import 'package:iris/shared/network/shikimori_graph_ql_client.dart';

class RawCatalogShowcaseResponse {
  const RawCatalogShowcaseResponse({
    required this.fromPlanned,
    required this.thisSeason,
    required this.lastSeason,
    required this.discover,
    required this.upcoming,
  });

  final List<ShikimoriAnimeDto> fromPlanned;
  final List<ShikimoriAnimeDto> thisSeason;
  final List<ShikimoriAnimeDto> lastSeason;
  final List<ShikimoriAnimeDto> discover;
  final List<ShikimoriAnimeDto> upcoming;
}

class RemoteCatalogShowcaseDataSource {
  const RemoteCatalogShowcaseDataSource({
    required ShikimoriGraphQlClient client,
  }) : _client = client;

  final ShikimoriGraphQlClient _client;

  /// Fetches all showcase buckets within Shikimori's GraphQL complexity limit
  /// (190): one batched query for guests, two parallel batches when signed in
  /// so cards keep their `userRate` badges.
  Future<RawCatalogShowcaseResponse> fetchShowcase({
    required bool signedIn,
    required SeasonFilter currentSeason,
    required SeasonFilter previousSeason,
  }) async {
    if (!signedIn) {
      final data = await _client.query(
        document: _guestShowcaseQuery,
        variables: {
          'currentSeason': currentSeason.apiValue,
          'previousSeason': previousSeason.apiValue,
        },
      );
      return RawCatalogShowcaseResponse(
        fromPlanned: const [],
        thisSeason: _parseList(data['thisSeason']),
        lastSeason: _parseList(data['lastSeason']),
        discover: _parseList(data['discover']),
        upcoming: _parseList(data['upcoming']),
      );
    }

    final (primary, secondary) = await (
      _client.query(
        document: _signedInPrimaryQuery,
        variables: {
          'currentSeason': currentSeason.apiValue,
          'excludeAllMyList': shikimoriExcludeAllMyList,
        },
      ),
      _client.query(
        document: _signedInSecondaryQuery,
        variables: {'previousSeason': previousSeason.apiValue},
      ),
    ).wait;

    return RawCatalogShowcaseResponse(
      fromPlanned: _parseList(primary['fromPlanned']),
      thisSeason: _parseList(primary['thisSeason']),
      discover: _parseList(primary['discover']),
      lastSeason: _parseList(secondary['lastSeason']),
      upcoming: _parseList(secondary['upcoming']),
    );
  }

  Future<List<ShikimoriAnimeDto>> fetchDiscoverShelf({
    required bool signedIn,
  }) async {
    final items = await _client.queryList(
      'animes',
      document: _discoverOnlyQuery,
      variables: {'mylist': signedIn ? shikimoriExcludeAllMyList : null},
    );
    return [for (final item in items) ?ShikimoriAnimeDto.tryParse(item)];
  }

  Future<List<ShikimoriAnimeDto>> fetchPlannedShelf() async {
    final items = await _client.queryList(
      'animes',
      document: _plannedOnlyQuery,
    );
    return [for (final item in items) ?ShikimoriAnimeDto.tryParse(item)];
  }
}

List<ShikimoriAnimeDto> _parseList(Object? raw) {
  if (raw is! List) return const [];
  return [for (final item in raw) ?ShikimoriAnimeDto.tryParse(item)];
}

const _cardFieldsWithoutRate =
    '$shikimoriAnimeSummaryFields'
    r'''
    poster {
      mainUrl
    }
''';

const _cardFieldsWithRate =
    '$_cardFieldsWithoutRate'
    r'''
    userRate {
      id
      status
      episodes
      score
    }
''';

/// Signed-in batch 1: 2 buckets with `userRate` + `discover` without
/// `userRate` (`excludeAllMyList` guarantees none is in the user's list).
const _signedInPrimaryQuery =
    r'''
query CatalogShowcasePrimary(
  $currentSeason: SeasonString!,
  $excludeAllMyList: MylistString!
) {
  fromPlanned: animes(
    mylist: "planned",
    status: "ongoing,released",
    order: aired_on,
    limit: 20,
    censored: true
  ) {
'''
    '$_cardFieldsWithRate'
    r'''
  }
  thisSeason: animes(
    season: $currentSeason,
    kind: "tv",
    status: "ongoing,released",
    order: popularity,
    limit: 20,
    censored: true
  ) {
'''
    '$_cardFieldsWithRate'
    r'''
  }
  discover: animes(
    score: 8,
    kind: "tv,movie",
    mylist: $excludeAllMyList,
    order: random,
    limit: 20,
    censored: true
  ) {
'''
    '$_cardFieldsWithoutRate'
    r'''
  }
}
''';

/// Signed-in batch 2: remaining 2 buckets with `userRate`.
const _signedInSecondaryQuery =
    r'''
query CatalogShowcaseSecondary($previousSeason: SeasonString!) {
  lastSeason: animes(
    season: $previousSeason,
    kind: "tv,movie",
    status: "released",
    score: 7,
    order: ranked,
    limit: 18,
    censored: true
  ) {
'''
    '$_cardFieldsWithRate'
    r'''
  }
  upcoming: animes(
    status: "anons",
    order: popularity,
    limit: 12,
    censored: true
  ) {
'''
    '$_cardFieldsWithRate'
    r'''
  }
}
''';

/// Signed-out single batch: 4 buckets without `userRate` (well under 190).
const _guestShowcaseQuery =
    r'''
query CatalogShowcaseGuest(
  $currentSeason: SeasonString!,
  $previousSeason: SeasonString!
) {
  thisSeason: animes(
    season: $currentSeason,
    kind: "tv",
    status: "ongoing,released",
    order: popularity,
    limit: 20,
    censored: true
  ) {
'''
    '$_cardFieldsWithoutRate'
    r'''
  }
  lastSeason: animes(
    season: $previousSeason,
    kind: "tv,movie",
    status: "released",
    score: 7,
    order: ranked,
    limit: 18,
    censored: true
  ) {
'''
    '$_cardFieldsWithoutRate'
    r'''
  }
  discover: animes(
    score: 8,
    kind: "tv,movie",
    order: random,
    limit: 20,
    censored: true
  ) {
'''
    '$_cardFieldsWithoutRate'
    r'''
  }
  upcoming: animes(
    status: "anons",
    order: popularity,
    limit: 12,
    censored: true
  ) {
'''
    '$_cardFieldsWithoutRate'
    r'''
  }
}
''';

const _discoverOnlyQuery =
    r'''
query CatalogDiscoverShelf($mylist: MylistString) {
  animes(
    score: 8,
    kind: "tv,movie",
    mylist: $mylist,
    order: random,
    limit: 24,
    censored: true
  ) {
'''
    '$_cardFieldsWithoutRate'
    r'''
  }
}
''';

const _plannedOnlyQuery =
    r'''
query CatalogPlannedShelf {
  animes(
    mylist: "planned",
    status: "ongoing,released",
    order: aired_on,
    limit: 20,
    censored: true
  ) {
'''
    '$_cardFieldsWithRate'
    r'''
  }
}
''';
