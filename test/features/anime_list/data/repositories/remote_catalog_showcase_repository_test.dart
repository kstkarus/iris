import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:iris/entities/friend/domain/friend.dart';
import 'package:iris/entities/friend/domain/friends_repository.dart';
import 'package:iris/entities/user_rate/domain/user_rate.dart';
import 'package:iris/features/anime_list/data/datasources/remote_catalog_showcase_data_source.dart';
import 'package:iris/features/anime_list/data/repositories/remote_catalog_showcase_repository.dart';
import 'package:iris/features/anime_list/domain/entities/catalog_showcase.dart';
import 'package:iris/shared/network/shikimori_graph_ql_client.dart';
import 'package:iris/shared/network/shikimori_rest_client.dart';

import '../../../../helpers/fake_http_adapter.dart';

void main() {
  Map<String, Object?> gqlAnime(
    String id, {
    String status = 'released',
    int episodesAired = 12,
    Map<String, Object?>? userRate,
  }) => {
    'id': id,
    'name': 'Anime $id',
    'russian': 'Аниме $id',
    'english': 'Anime $id',
    'kind': 'tv',
    'score': 8.4,
    'status': status,
    'episodes': 12,
    'episodesAired': episodesAired,
    'airedOn': {'year': 2026, 'month': 10, 'day': 1, 'date': '2026-10-01'},
    'poster': {'mainUrl': 'https://shikimori.io/$id.jpg'},
    'userRate': userRate,
  };

  test('fetchFriendsShelf batches friends by 2, isolates failing batches, and '
      'enriches selected IDs in one GraphQL call', () async {
    final friends = [
      Friend(
        id: '101',
        nickname: 'First',
        avatarUrl: 'https://shikimori.io/101.png',
        lastOnlineAt: DateTime.utc(2027, 1, 1, 12),
      ),
      Friend(
        id: '102',
        nickname: 'Second',
        avatarUrl: 'https://shikimori.io/102.png',
        lastOnlineAt: DateTime.utc(2027, 1, 1, 11),
      ),
      Friend(
        id: '103',
        nickname: 'Third',
        avatarUrl: 'https://shikimori.io/103.png',
        lastOnlineAt: DateTime.utc(2027, 1, 1, 10),
      ),
    ];

    final gqlRequests = <Map<String, Object?>>[];
    final adapter = FakeHttpAdapter((options) {
      if (options.path == '/api/graphql') {
        final body = options.data as Map<String, Object?>;
        gqlRequests.add(body);
        final query = body['query'] as String;
        if (query.contains('CatalogTwoFriendsRates')) {
          // Simulate a failing first batch — third friend must still load.
          return const FakeReply(500, {'error': 'boom'});
        }
        if (query.contains('CatalogOneFriendRates')) {
          return const FakeReply(200, {
            'data': {
              'f0': [
                {
                  'id': '900',
                  'status': 'completed',
                  'episodes': 12,
                  'score': 9,
                  'updatedAt': '2027-01-01T10:00:00Z',
                  'anime': {'id': '50'},
                },
              ],
            },
          });
        }
        if (query.contains('CatalogAnimesByIdsWithRates')) {
          return FakeReply(200, {
            'data': {
              'animes': [gqlAnime('50')],
            },
          });
        }
      }
      return const FakeReply(404);
    });

    final dio = Dio(BaseOptions(baseUrl: 'https://shikimori.io'))
      ..httpClientAdapter = adapter;
    final repository = RemoteCatalogShowcaseRepository(
      dataSource: RemoteCatalogShowcaseDataSource(
        client: ShikimoriGraphQlClient(dio: dio),
        rest: ShikimoriRestClient(dio: dio),
      ),
      friendsRepository: _FakeFriendsRepository(friends),
      random: math.Random(1),
    );

    final shelf = await repository.fetchFriendsShelf(userId: '1');
    expect(shelf, isNotNull);
    expect(shelf!.id, CatalogShelfId.friends);
    expect(shelf.items.map((e) => e.anime.id), ['50']);
    expect(shelf.friendRates['50']?.friend.nickname, 'Third');
    expect(shelf.friendRates['50']?.rate.score, 9);
    // 2 friend batches + 1 enrichment query = 3 GraphQL calls.
    expect(gqlRequests, hasLength(3));
  });

  test('fetchSimilarAnchors and fetchSimilarForAnchor preserve /similar order '
      'and filter out unwatchable entries', () async {
    final adapter = FakeHttpAdapter((options) {
      if (options.path == '/api/animes/5114/similar') {
        return const FakeReply(200, [
          {'id': 5114},
          {'id': 200},
          {'id': 300},
          {'id': 400},
        ]);
      }
      if (options.path == '/api/graphql') {
        final body = options.data as Map<String, Object?>;
        final query = body['query'] as String;
        if (query.contains('CatalogSimilarAnchors')) {
          return const FakeReply(200, {
            'data': {
              'userRates': [
                {
                  'score': 10,
                  'anime': {
                    'id': '5114',
                    'name': 'Fullmetal Alchemist: Brotherhood',
                    'russian': 'Стальной алхимик: Братство',
                    'english': 'Fullmetal Alchemist: Brotherhood',
                  },
                },
              ],
            },
          });
        }
        if (query.contains('CatalogSimilarUnlisted')) {
          final vars = body['variables'] as Map<String, Object?>;
          expect(vars['ids'], '200,300,400');
          expect(vars['excludeAllMyList'], contains('!completed'));
          return FakeReply(200, {
            'data': {
              'animes': [
                gqlAnime('400', status: 'ongoing', episodesAired: 0),
                gqlAnime('300'),
                gqlAnime('200'),
              ],
            },
          });
        }
      }
      return const FakeReply(404);
    });

    final dio = Dio(BaseOptions(baseUrl: 'https://shikimori.io'))
      ..httpClientAdapter = adapter;
    final repository = RemoteCatalogShowcaseRepository(
      dataSource: RemoteCatalogShowcaseDataSource(
        client: ShikimoriGraphQlClient(dio: dio),
        rest: ShikimoriRestClient(dio: dio),
      ),
      friendsRepository: const _FakeFriendsRepository([]),
      random: math.Random(1),
    );

    final anchors = await repository.fetchSimilarAnchors(userId: '1');
    expect(anchors.single.id, '5114');
    expect(anchors.single.titles.russian, 'Стальной алхимик: Братство');

    final similar = await repository.fetchSimilarForAnchor(anchorId: '5114');
    // Preserves /similar order (200 before 300) and drops 400 (0 aired eps).
    expect(similar.map((e) => e.anime.id).toList(), ['200', '300']);
  });
}

class _FakeFriendsRepository implements FriendsRepository {
  const _FakeFriendsRepository(this._friends);

  final List<Friend> _friends;

  @override
  Future<List<Friend>> friends(String userId) async => _friends;

  @override
  Future<UserRate?> rateOf({
    required String friendId,
    required String animeId,
  }) async => null;
}
