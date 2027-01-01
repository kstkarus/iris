import 'package:iris/features/anime_list/domain/entities/anime_list_item.dart';
import 'package:iris/features/anime_list/domain/entities/catalog_showcase.dart';

abstract interface class CatalogShowcaseRepository {
  Future<CatalogShowcase> fetchShowcase({
    required bool signedIn,
    DateTime? now,
  });

  /// Fetches a fresh randomized batch for the "Random picks" shelf.
  Future<List<AnimeListItem>> fetchDiscoverShelf({required bool signedIn});

  /// Fetches watchable titles from the signed-in user's Planned list.
  Future<List<AnimeListItem>> fetchPlannedShelf();

  /// Lazily builds the "From friends" shelf for [userId]; returns null when
  /// the user has no friends or no eligible recent watch activity.
  Future<CatalogShelf?> fetchFriendsShelf({required String userId});

  /// Returns the user's completed anime eligible to anchor the
  /// "Similar to ..." shelf, ordered with high-rated picks first.
  Future<List<CatalogShelfAnchor>> fetchSimilarAnchors({
    required String userId,
  });

  /// Fetches watchable titles similar to [anchorId] that are not in the
  /// signed-in user's list, preserving Shikimori's relevance order.
  Future<List<AnimeListItem>> fetchSimilarForAnchor({required String anchorId});
}
