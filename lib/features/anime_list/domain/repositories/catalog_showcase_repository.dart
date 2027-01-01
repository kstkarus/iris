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
}
