import 'package:iris/entities/anime/data/shikimori_anime_summary.dart';
import 'package:iris/entities/anime/domain/anime_titles.dart';
import 'package:iris/entities/friend/domain/friend.dart';
import 'package:iris/entities/user_rate/data/user_rate_dto.dart';
import 'package:iris/features/anime_list/data/mappers/anime_list_query_variables.dart';
import 'package:iris/features/anime_list/data/models/shikimori_anime_dto.dart';
import 'package:iris/features/anime_list/domain/entities/catalog_showcase.dart';
import 'package:iris/features/anime_list/domain/entities/season_filter.dart';
import 'package:iris/shared/network/network_exceptions.dart';
import 'package:iris/shared/network/shikimori_graph_ql_client.dart';
import 'package:iris/shared/network/shikimori_rest_client.dart';
import 'package:iris/shared/utils/json_read.dart';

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
    required ShikimoriRestClient rest,
  }) : _client = client,
       _rest = rest;

  /// Shikimori assigns a high fixed GraphQL complexity to each `userRates`
  /// root field: 2 aliases with lightweight `anime { id }` stay under 190,
  /// while 3 aliases exceed the limit.
  static const _friendsBatchSize = 2;
  static const _maxSimilarCandidateIds = 30;

  final ShikimoriGraphQlClient _client;
  final ShikimoriRestClient _rest;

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

  /// Fetches lightweight recent watch activity for [friends] in batches of 2
  /// so every GraphQL call stays under Shikimori's 190 complexity limit.
  ///
  /// Each batch is isolated: a failed batch or private friend profile never
  /// blocks the remaining friends from loading.
  Future<List<FriendActivityCandidate>> fetchFriendsRecentRates(
    List<Friend> friends,
  ) async {
    if (friends.isEmpty) return const [];
    final results = <FriendActivityCandidate>[];
    for (var i = 0; i < friends.length; i += _friendsBatchSize) {
      final first = friends[i];
      final second = i + 1 < friends.length ? friends[i + 1] : null;
      try {
        final Map<String, Object?> data;
        if (second == null) {
          data = await _client.query(
            document: _oneFriendRatesQuery,
            variables: {'u0': first.id},
          );
        } else {
          data = await _client.query(
            document: _twoFriendsRatesQuery,
            variables: {'u0': first.id, 'u1': second.id},
          );
        }
        results.addAll(_parseFriendRates(first, data['f0']));
        if (second != null) {
          results.addAll(_parseFriendRates(second, data['f1']));
        }
      } catch (_) {
        // Isolate per-batch failures so other friends still render.
      }
    }
    return results;
  }

  /// Enriches a set of anime IDs in one GraphQL call with full poster URLs,
  /// localized names, and the signed-in user's own `userRate` badge.
  Future<List<ShikimoriAnimeDto>> fetchAnimesByIdsWithRates(
    List<String> ids,
  ) async {
    if (ids.isEmpty) return const [];
    final items = await _client.queryList(
      'animes',
      document: _animesByIdsWithRatesQuery,
      variables: {'ids': ids.join(','), 'limit': ids.length},
    );
    return [for (final item in items) ?ShikimoriAnimeDto.tryParse(item)];
  }

  /// Fetches the user's recent completed anime for anchoring the
  /// "Similar to ..." shelf.
  Future<List<SimilarAnchorCandidate>> fetchCompletedAnchors(
    String userId,
  ) async {
    final items = await _client.queryList(
      'userRates',
      document: _completedAnchorsQuery,
      variables: {'userId': userId},
    );
    return [for (final item in items) ?_parseAnchorCandidate(item)];
  }

  /// Reads `/api/animes/:id/similar` for Shikimori's relevance order, then
  /// enriches watchable titles not in the signed-in user's list in one
  /// GraphQL call.
  Future<List<ShikimoriAnimeDto>> fetchSimilarUnlistedAnimes(
    String anchorId,
  ) async {
    final raw = await _rest.get('/api/animes/$anchorId/similar');
    if (raw is! List) {
      throw const RemoteResponseException(
        'Similar anime response is not a list.',
      );
    }

    final orderedIds = <String>[];
    final seen = <String>{anchorId};
    for (final entry in raw) {
      if (entry is! Map) continue;
      final id = entry['id']?.toString();
      if (id == null || id.isEmpty || !seen.add(id)) continue;
      orderedIds.add(id);
      if (orderedIds.length >= _maxSimilarCandidateIds) break;
    }
    if (orderedIds.isEmpty) return const [];

    final gqlItems = await _client.queryList(
      'animes',
      document: _similarUnlistedByIdsQuery,
      variables: {
        'ids': orderedIds.join(','),
        'excludeAllMyList': shikimoriExcludeAllMyList,
        'limit': orderedIds.length,
      },
    );

    final byId = <String, ShikimoriAnimeDto>{};
    for (final item in gqlItems) {
      final dto = ShikimoriAnimeDto.tryParse(item);
      if (dto == null) continue;
      byId[dto.anime.id] = dto;
    }

    return [for (final id in orderedIds) ?byId[id]];
  }
}

List<FriendActivityCandidate> _parseFriendRates(Friend friend, Object? raw) {
  if (raw is! List) return const [];
  final entries = <FriendActivityCandidate>[];
  for (final item in raw) {
    if (item is! Map) continue;
    final rate = UserRateDto.tryParse(item)?.toEntity();
    if (rate == null) continue;
    final animeId = jsonMap(item['anime'])['id']?.toString() ?? '';
    if (animeId.isEmpty) continue;
    entries.add(
      FriendActivityCandidate(
        friend: friend,
        animeId: animeId,
        rate: rate,
        updatedAt: DateTime.tryParse(jsonString(item['updatedAt'])),
      ),
    );
  }
  return entries;
}

SimilarAnchorCandidate? _parseAnchorCandidate(Object? raw) {
  if (raw is! Map) return null;
  final anime = jsonMap(raw['anime']);
  final id = anime['id']?.toString() ?? '';
  final name = jsonString(anime['name']);
  if (id.isEmpty || name.isEmpty) return null;
  return SimilarAnchorCandidate(
    anchor: CatalogShelfAnchor(
      id: id,
      titles: AnimeTitles(
        name: name,
        russian: jsonString(anime['russian']),
        english: jsonString(anime['english']),
      ),
    ),
    score: jsonInt(raw['score']),
  );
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

const _friendRateFields = r'''
    id
    status
    episodes
    score
    updatedAt
    anime {
      id
    }
''';

const _oneFriendRatesQuery =
    r'''
query CatalogOneFriendRates($u0: ID!) {
  f0: userRates(
    userId: $u0,
    targetType: Anime,
    limit: 10,
    order: { field: updated_at, order: desc }
  ) {
'''
    '$_friendRateFields'
    r'''
  }
}
''';

const _twoFriendsRatesQuery =
    r'''
query CatalogTwoFriendsRates($u0: ID!, $u1: ID!) {
  f0: userRates(
    userId: $u0,
    targetType: Anime,
    limit: 10,
    order: { field: updated_at, order: desc }
  ) {
'''
    '$_friendRateFields'
    r'''
  }
  f1: userRates(
    userId: $u1,
    targetType: Anime,
    limit: 10,
    order: { field: updated_at, order: desc }
  ) {
'''
    '$_friendRateFields'
    r'''
  }
}
''';

const _animesByIdsWithRatesQuery =
    r'''
query CatalogAnimesByIdsWithRates($ids: String!, $limit: Int!) {
  animes(ids: $ids, limit: $limit, censored: true) {
'''
    '$_cardFieldsWithRate'
    r'''
  }
}
''';

const _completedAnchorsQuery = r'''
query CatalogSimilarAnchors($userId: ID!) {
  userRates(
    userId: $userId,
    targetType: Anime,
    status: completed,
    order: { field: updated_at, order: desc },
    limit: 50
  ) {
    score
    anime {
      id
      name
      russian
      english
    }
  }
}
''';

const _similarUnlistedByIdsQuery =
    r'''
query CatalogSimilarUnlisted(
  $ids: String!,
  $excludeAllMyList: MylistString!,
  $limit: Int!
) {
  animes(
    ids: $ids,
    mylist: $excludeAllMyList,
    status: "ongoing,released",
    limit: $limit,
    censored: true
  ) {
'''
    '$_cardFieldsWithoutRate'
    r'''
  }
}
''';
