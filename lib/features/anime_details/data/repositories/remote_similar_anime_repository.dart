import 'package:iris/entities/anime/data/shikimori_anime_summary.dart';
import 'package:iris/entities/user_rate/data/user_rate_dto.dart';
import 'package:iris/features/anime_details/domain/entities/similar_anime.dart';
import 'package:iris/features/anime_details/domain/repositories/similar_anime_repository.dart';
import 'package:iris/shared/network/network_exceptions.dart';
import 'package:iris/shared/network/shikimori_graph_ql_client.dart';
import 'package:iris/shared/network/shikimori_rest_client.dart';
import 'package:iris/shared/storage/shikimori_session_store.dart';

/// Fetches similar titles via Shikimori REST `/api/animes/:id/similar` for
/// relevance ordering, then enriches the top IDs in one GraphQL call so cards
/// carry full posters, localized titles, and `userRate` badges.
///
/// The session cache is tied to [ShikimoriSessionStore.generation] so
/// sign-in, sign-out, and account switches never leak or serve stale list
/// badges across sessions.
class RemoteSimilarAnimeRepository implements SimilarAnimeRepository {
  RemoteSimilarAnimeRepository({
    required ShikimoriRestClient rest,
    required ShikimoriGraphQlClient graphQl,
    required ShikimoriSessionStore session,
  }) : _rest = rest,
       _graphQl = graphQl,
       _session = session,
       _cacheGeneration = session.generation;

  static const _maxItems = 15;
  static const _maxCacheEntries = 100;

  final ShikimoriRestClient _rest;
  final ShikimoriGraphQlClient _graphQl;
  final ShikimoriSessionStore _session;
  final _cache = <String, List<SimilarAnime>>{};
  int _cacheGeneration;

  @override
  Future<List<SimilarAnime>> fetchSimilar(String animeId) async {
    _syncCacheGeneration();
    final startGeneration = _session.generation;
    final cached = _cache[animeId];
    if (cached != null) return cached;

    final raw = await _rest.get('/api/animes/$animeId/similar');
    if (raw is! List) {
      throw const RemoteResponseException(
        'Similar anime response is not a list.',
      );
    }

    final orderedIds = <String>[];
    final seen = <String>{animeId};
    for (final entry in raw) {
      if (entry is! Map) continue;
      final id = entry['id']?.toString();
      if (id == null || id.isEmpty || !seen.add(id)) continue;
      orderedIds.add(id);
      if (orderedIds.length >= _maxItems) break;
    }

    if (orderedIds.isEmpty) {
      _putCache(animeId, const [], expectedGeneration: startGeneration);
      return const [];
    }

    final gqlItems = await _graphQl.queryList(
      'animes',
      document: _similarByIdsQuery,
      variables: {'ids': orderedIds.join(','), 'limit': orderedIds.length},
    );

    final byId = <String, SimilarAnime>{};
    for (final item in gqlItems) {
      final parsed = _parseSimilar(item);
      if (parsed == null) continue;
      byId[parsed.anime.id] = parsed;
    }

    final result = List<SimilarAnime>.unmodifiable([
      for (final id in orderedIds) ?byId[id],
    ]);
    _putCache(animeId, result, expectedGeneration: startGeneration);
    return result;
  }

  void _syncCacheGeneration() {
    final current = _session.generation;
    if (current != _cacheGeneration) {
      _cache.clear();
      _cacheGeneration = current;
    }
  }

  void _putCache(
    String animeId,
    List<SimilarAnime> items, {
    required int expectedGeneration,
  }) {
    if (_session.generation != expectedGeneration) return;
    _syncCacheGeneration();
    if (_cache.length >= _maxCacheEntries) {
      _cache.remove(_cache.keys.first);
    }
    _cache[animeId] = items;
  }
}

SimilarAnime? _parseSimilar(Object? json) {
  if (json is! Map) return null;
  final anime = parseShikimoriAnimeSummary(json);
  if (anime == null) return null;
  final userRate = UserRateDto.tryParse(json['userRate'])?.toEntity();
  return SimilarAnime(anime: anime, userRate: userRate);
}

const _similarByIdsQuery =
    r'''
query SimilarAnimesByIds($ids: String!, $limit: Int!) {
  animes(ids: $ids, limit: $limit, censored: true) {
'''
    '$shikimoriAnimeSummaryFields'
    r'''
    poster {
      mainUrl
    }
    userRate {
      id
      status
      episodes
      score
    }
  }
}
''';
