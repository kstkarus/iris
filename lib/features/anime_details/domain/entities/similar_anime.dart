import 'package:iris/entities/anime/domain/anime_summary.dart';
import 'package:iris/entities/user_rate/domain/user_rate.dart';

/// A similar anime entry shown on a title page, with the signed-in user's list
/// entry when available.
class SimilarAnime {
  const SimilarAnime({required this.anime, this.userRate});

  final AnimeSummary anime;
  final UserRate? userRate;

  @override
  bool operator ==(Object other) =>
      other is SimilarAnime &&
      other.anime == anime &&
      other.userRate == userRate;

  @override
  int get hashCode => Object.hash(anime, userRate);
}
