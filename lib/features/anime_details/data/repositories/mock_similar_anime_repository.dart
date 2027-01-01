import 'package:iris/entities/anime/domain/anime_summary.dart';
import 'package:iris/entities/user_rate/data/mock_user_rate_repository.dart';
import 'package:iris/features/anime_details/domain/entities/similar_anime.dart';
import 'package:iris/features/anime_details/domain/repositories/similar_anime_repository.dart';

class MockSimilarAnimeRepository implements SimilarAnimeRepository {
  const MockSimilarAnimeRepository({this.userRates});

  final MockUserRateRepository? userRates;

  @override
  Future<List<SimilarAnime>> fetchSimilar(String animeId) async => [
    for (final anime in _mockSimilarTitles)
      if (anime.id != animeId)
        SimilarAnime(anime: anime, userRate: userRates?.rates[anime.id]),
  ];
}

const _mockSimilarTitles = [
  AnimeSummary(
    id: '11061',
    name: 'Hunter x Hunter (2011)',
    russian: 'Охотник х Охотник (2011)',
    kind: 'tv',
    score: 9.03,
    status: 'released',
    episodes: 148,
    episodesAired: 148,
    airedOn: '2011-10-02',
    posterUrl: '',
  ),
  AnimeSummary(
    id: '16498',
    name: 'Shingeki no Kyojin',
    russian: 'Атака титанов',
    kind: 'tv',
    score: 8.55,
    status: 'released',
    episodes: 25,
    episodesAired: 25,
    airedOn: '2013-04-07',
    posterUrl: '',
  ),
  AnimeSummary(
    id: '9253',
    name: 'Steins;Gate',
    russian: 'Врата Штейна',
    kind: 'tv',
    score: 9.07,
    status: 'released',
    episodes: 24,
    episodesAired: 24,
    airedOn: '2011-04-06',
    posterUrl: '',
  ),
];
