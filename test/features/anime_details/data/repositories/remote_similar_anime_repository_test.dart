import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:iris/entities/user_rate/domain/user_rate.dart';
import 'package:iris/features/anime_details/data/repositories/remote_similar_anime_repository.dart';
import 'package:iris/shared/network/network_exceptions.dart';
import 'package:iris/shared/network/shikimori_graph_ql_client.dart';
import 'package:iris/shared/network/shikimori_rest_client.dart';
import 'package:iris/shared/storage/shikimori_session_store.dart';

import '../../../../helpers/fake_secure_storage.dart';

void main() {
  test(
    'enriches similar ids via GraphQL, preserves relevance order, caches per '
    'session generation, and clears cache on sign-out',
    () async {
      var restCalls = 0;
      var gqlCalls = 0;
      var signedInResponse = true;
      final session = ShikimoriSessionStore(FakeSecureStorage());
      await session.write(
        ShikimoriTokens(
          accessToken: 'a',
          refreshToken: 'r',
          expiresAt: DateTime.utc(2030),
        ),
      );

      final dio = Dio(BaseOptions(baseUrl: 'https://shikimori.io'))
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              if (options.path == '/api/animes/5114/similar') {
                restCalls++;
                handler.resolve(
                  Response<dynamic>(
                    requestOptions: options,
                    statusCode: 200,
                    data: [
                      {'id': 11061},
                      {'id': 16498},
                      {'id': 5114}, // self should be skipped
                    ],
                  ),
                );
                return;
              }
              if (options.path == '/api/graphql') {
                gqlCalls++;
                // Return out of order to verify relevance ordering is restored.
                handler.resolve(
                  Response<dynamic>(
                    requestOptions: options,
                    statusCode: 200,
                    data: {
                      'data': {
                        'animes': [
                          {
                            'id': '16498',
                            'name': 'Attack on Titan',
                            'russian': 'Атака титанов',
                            'kind': 'tv',
                            'score': 8.6,
                            'status': 'released',
                            'episodes': 25,
                            'episodesAired': 25,
                            'airedOn': {'date': '2013-04-07'},
                            'poster': {
                              'mainUrl': 'https://example.com/aot.jpg',
                            },
                            if (signedInResponse)
                              'userRate': {
                                'id': '77',
                                'status': 'completed',
                                'episodes': 25,
                                'score': 9,
                              },
                          },
                          {
                            'id': '11061',
                            'name': 'Hunter x Hunter',
                            'russian': 'Охотник х Охотник',
                            'kind': 'tv',
                            'score': 9.0,
                            'status': 'released',
                            'episodes': 148,
                            'episodesAired': 148,
                            'airedOn': {'date': '2011-10-02'},
                            'poster': {
                              'mainUrl': 'https://example.com/hxh.jpg',
                            },
                          },
                        ],
                      },
                    },
                  ),
                );
                return;
              }
              handler.reject(
                DioException(requestOptions: options, message: 'Unexpected'),
              );
            },
          ),
        );

      final repository = RemoteSimilarAnimeRepository(
        rest: ShikimoriRestClient(dio: dio),
        graphQl: ShikimoriGraphQlClient(dio: dio),
        session: session,
      );

      final first = await repository.fetchSimilar('5114');
      final second = await repository.fetchSimilar('5114');

      expect(first.map((e) => e.anime.id), ['11061', '16498']);
      expect(first[1].userRate?.status, UserRateStatus.completed);
      expect(second.map((e) => e.anime.id), ['11061', '16498']);
      expect(restCalls, 1);
      expect(gqlCalls, 1);

      // Signing out bumps session.generation, invalidating cached userRates.
      signedInResponse = false;
      await session.clear();
      final afterSignOut = await repository.fetchSimilar('5114');
      expect(afterSignOut[1].userRate, isNull);
      expect(restCalls, 2);
      expect(gqlCalls, 2);
    },
  );

  test('throws without caching when REST response is not a list', () async {
    var restCalls = 0;
    final session = ShikimoriSessionStore(FakeSecureStorage());
    final dio = Dio(BaseOptions(baseUrl: 'https://shikimori.io'))
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            restCalls++;
            handler.resolve(
              Response<dynamic>(
                requestOptions: options,
                statusCode: 200,
                data: {'error': 'bad'},
              ),
            );
          },
        ),
      );
    final repository = RemoteSimilarAnimeRepository(
      rest: ShikimoriRestClient(dio: dio),
      graphQl: ShikimoriGraphQlClient(dio: dio),
      session: session,
    );

    await expectLater(
      repository.fetchSimilar('5114'),
      throwsA(isA<RemoteResponseException>()),
    );
    await expectLater(
      repository.fetchSimilar('5114'),
      throwsA(isA<RemoteResponseException>()),
    );
    expect(restCalls, 2);
  });
}
