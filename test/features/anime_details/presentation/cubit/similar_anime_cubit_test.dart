import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:iris/entities/anime/domain/anime_summary.dart';
import 'package:iris/features/anime_details/domain/entities/similar_anime.dart';
import 'package:iris/features/anime_details/domain/repositories/similar_anime_repository.dart';
import 'package:iris/features/anime_details/presentation/cubit/similar_anime_cubit.dart';

void main() {
  SimilarAnime item(String id) => SimilarAnime(
    anime: AnimeSummary(
      id: id,
      name: 'Anime $id',
      russian: '',
      kind: 'tv',
      score: 8.5,
      status: 'released',
      episodes: 12,
      episodesAired: 12,
      airedOn: '2020-01-01',
      posterUrl: '',
    ),
  );

  test(
    'ignores stale responses when load() overlaps (e.g. account switch)',
    () async {
      final first = Completer<List<SimilarAnime>>();
      final second = Completer<List<SimilarAnime>>();
      var call = 0;
      final cubit = SimilarAnimeCubit(
        animeId: '5114',
        repository: _CallbackSimilarRepository(
          (_) => ++call == 1 ? first.future : second.future,
        ),
      );
      addTearDown(cubit.close);

      final load1 = cubit.load();
      final load2 = cubit.load();

      second.complete([item('200')]);
      await load2;
      expect(cubit.state, SimilarAnimeLoaded([item('200')]));

      first.complete([item('100')]);
      await load1;
      expect(cubit.state, SimilarAnimeLoaded([item('200')]));
    },
  );

  test('becomes unavailable silently when repository throws', () async {
    final cubit = SimilarAnimeCubit(
      animeId: '5114',
      repository: _CallbackSimilarRepository((_) => Future.error('boom')),
    );
    addTearDown(cubit.close);

    await cubit.load();
    expect(cubit.state, const SimilarAnimeUnavailable());
  });
}

class _CallbackSimilarRepository implements SimilarAnimeRepository {
  const _CallbackSimilarRepository(this._fetch);

  final Future<List<SimilarAnime>> Function(String animeId) _fetch;

  @override
  Future<List<SimilarAnime>> fetchSimilar(String animeId) => _fetch(animeId);
}
