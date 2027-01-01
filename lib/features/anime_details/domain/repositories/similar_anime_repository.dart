import 'package:iris/features/anime_details/domain/entities/similar_anime.dart';

abstract interface class SimilarAnimeRepository {
  Future<List<SimilarAnime>> fetchSimilar(String animeId);
}
