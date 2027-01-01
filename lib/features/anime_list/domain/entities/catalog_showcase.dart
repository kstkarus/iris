import 'package:iris/entities/anime/domain/anime_summary.dart';
import 'package:iris/entities/user_rate/domain/user_rate.dart';
import 'package:iris/features/anime_list/domain/entities/anime_list_item.dart';
import 'package:iris/features/anime_list/domain/entities/anime_list_query.dart';
import 'package:iris/features/anime_list/domain/entities/season_filter.dart';
import 'package:iris/shared/utils/equality.dart';

enum CatalogShelfId { fromPlanned, thisSeason, lastSeason, discover, upcoming }

/// A pre-configured catalog grid destination opened from a showcase shelf
/// header or quick-preset button.
class CatalogBrowsePreset {
  const CatalogBrowsePreset({
    this.sort = AnimeListSortOption.popularity,
    this.filters = const AnimeListFilters(),
    this.title,
  });

  final AnimeListSortOption sort;
  final AnimeListFilters filters;

  /// Optional override for the browse page's display heading (e.g. a shelf's
  /// own title before the user edits the filters).
  final String? title;

  @override
  bool operator ==(Object other) =>
      other is CatalogBrowsePreset &&
      other.sort == sort &&
      other.filters == filters &&
      other.title == title;

  @override
  int get hashCode => Object.hash(sort, filters, title);
}

class CatalogShelf {
  const CatalogShelf({
    required this.id,
    required this.items,
    this.season,
    this.browsePreset,
    this.canShuffle = false,
  });

  final CatalogShelfId id;
  final List<AnimeListItem> items;
  final SeasonFilter? season;
  final CatalogBrowsePreset? browsePreset;
  final bool canShuffle;

  CatalogShelf copyWith({List<AnimeListItem>? items}) => CatalogShelf(
    id: id,
    items: items ?? this.items,
    season: season,
    browsePreset: browsePreset,
    canShuffle: canShuffle,
  );

  @override
  bool operator ==(Object other) =>
      other is CatalogShelf &&
      other.id == id &&
      sameList(other.items, items) &&
      other.season == season &&
      other.browsePreset == browsePreset &&
      other.canShuffle == canShuffle;

  @override
  int get hashCode =>
      Object.hash(id, Object.hashAll(items), season, browsePreset, canShuffle);
}

class CatalogShowcase {
  const CatalogShowcase({required this.shelves, required this.generatedAt});

  final List<CatalogShelf> shelves;
  final DateTime generatedAt;
}

/// Whether a title has episodes that can actually be watched right now.
///
/// Shikimori sometimes reports `episodesAired == 0` for finished movies and
/// specials, so `released` is always watchable while `ongoing` requires at
/// least one aired episode.
bool isWatchableAnime(AnimeSummary anime) =>
    anime.status == 'released' ||
    (anime.status == 'ongoing' && anime.episodesAired > 0);

/// Maximum cards rendered in a single horizontal showcase shelf.
const catalogShelfMaxItems = 12;

/// Minimum watchable titles in the current season before it leads ahead of
/// last season's completed hits.
const catalogMinActiveSeasonItems = 4;

/// Builds the ordered showcase shelves from raw API buckets, applying
/// watchability filtering, early-season fallback ordering, and cross-shelf
/// deduplication.
List<CatalogShelf> buildCatalogShelves({
  required DateTime now,
  required bool signedIn,
  required List<AnimeListItem> fromPlanned,
  required List<AnimeListItem> thisSeason,
  required List<AnimeListItem> lastSeason,
  required List<AnimeListItem> discover,
  required List<AnimeListItem> upcoming,
}) {
  final currentSeason = currentSeasonFilter(now);
  final prevSeason = previousSeasonFilter(now);

  final plannedWatchable = signedIn
      ? _uniqueLimited(
          fromPlanned.where((item) => isWatchableAnime(item.anime)),
          excludeIds: const {},
        )
      : const <AnimeListItem>[];

  final thisSeasonWatchableAll = thisSeason
      .where((item) => isWatchableAnime(item.anime))
      .toList(growable: false);
  final currentLeads =
      _uniqueIds(thisSeasonWatchableAll).length >= catalogMinActiveSeasonItems;

  final emittedIds = <String>{
    for (final item in plannedWatchable) item.anime.id,
  };

  final List<AnimeListItem> thisSeasonItems;
  final List<AnimeListItem> lastSeasonItems;

  if (currentLeads) {
    thisSeasonItems = _uniqueLimited(
      thisSeasonWatchableAll,
      excludeIds: emittedIds,
    );
    emittedIds.addAll(thisSeasonItems.map((e) => e.anime.id));
    lastSeasonItems = _uniqueLimited(lastSeason, excludeIds: emittedIds);
    emittedIds.addAll(lastSeasonItems.map((e) => e.anime.id));
  } else {
    lastSeasonItems = _uniqueLimited(lastSeason, excludeIds: emittedIds);
    emittedIds.addAll(lastSeasonItems.map((e) => e.anime.id));
    // Sparse current season is shown only as a fallback when last season has
    // nothing to display.
    if (lastSeasonItems.isEmpty) {
      thisSeasonItems = _uniqueLimited(
        thisSeasonWatchableAll,
        excludeIds: emittedIds,
      );
      emittedIds.addAll(thisSeasonItems.map((e) => e.anime.id));
    } else {
      thisSeasonItems = const [];
    }
  }

  final discoverClean = _uniqueLimited(discover, excludeIds: emittedIds);
  emittedIds.addAll(discoverClean.map((e) => e.anime.id));
  final upcomingClean = _uniqueLimited(upcoming, excludeIds: emittedIds);

  final thisSeasonShelf = CatalogShelf(
    id: CatalogShelfId.thisSeason,
    items: thisSeasonItems,
    season: currentSeason,
    browsePreset: CatalogBrowsePreset(
      sort: AnimeListSortOption.popularity,
      filters: AnimeListFilters(
        kinds: const {AnimeKindFilter.tv},
        seasons: {currentSeason},
        statuses: const {AnimeStatusFilter.ongoing, AnimeStatusFilter.released},
      ),
    ),
  );

  final lastSeasonShelf = CatalogShelf(
    id: CatalogShelfId.lastSeason,
    items: lastSeasonItems,
    season: prevSeason,
    browsePreset: CatalogBrowsePreset(
      sort: AnimeListSortOption.score,
      filters: AnimeListFilters(
        kinds: const {AnimeKindFilter.tv, AnimeKindFilter.movie},
        seasons: {prevSeason},
        statuses: const {AnimeStatusFilter.released},
        minScore: 7,
      ),
    ),
  );

  final shelves = <CatalogShelf>[
    if (signedIn && plannedWatchable.isNotEmpty)
      CatalogShelf(
        id: CatalogShelfId.fromPlanned,
        items: plannedWatchable,
        browsePreset: const CatalogBrowsePreset(
          sort: AnimeListSortOption.airedOn,
          filters: AnimeListFilters(
            myList: {UserRateStatus.planned},
            statuses: {AnimeStatusFilter.ongoing, AnimeStatusFilter.released},
          ),
        ),
      ),
    if (currentLeads) ...[
      if (thisSeasonShelf.items.isNotEmpty) thisSeasonShelf,
      if (lastSeasonShelf.items.isNotEmpty) lastSeasonShelf,
    ] else ...[
      if (lastSeasonShelf.items.isNotEmpty) lastSeasonShelf,
      if (thisSeasonShelf.items.isNotEmpty) thisSeasonShelf,
    ],
    if (discoverClean.isNotEmpty)
      CatalogShelf(
        id: CatalogShelfId.discover,
        items: discoverClean,
        canShuffle: true,
      ),
    if (upcomingClean.isNotEmpty)
      CatalogShelf(
        id: CatalogShelfId.upcoming,
        items: upcomingClean,
        browsePreset: const CatalogBrowsePreset(
          sort: AnimeListSortOption.popularity,
          filters: AnimeListFilters(statuses: {AnimeStatusFilter.announced}),
        ),
      ),
  ];

  return shelves;
}

Set<String> _uniqueIds(Iterable<AnimeListItem> items) => {
  for (final item in items) item.anime.id,
};

/// Deduplicates [candidates] against [excludeIds] and caps the list to
/// [catalogShelfMaxItems].
List<AnimeListItem> deduplicateShelfItems(
  Iterable<AnimeListItem> candidates, {
  required Set<String> excludeIds,
}) => _uniqueLimited(candidates, excludeIds: excludeIds);

List<AnimeListItem> _uniqueLimited(
  Iterable<AnimeListItem> source, {
  required Set<String> excludeIds,
}) {
  final seen = <String>{...excludeIds};
  final result = <AnimeListItem>[];
  for (final item in source) {
    if (seen.add(item.anime.id)) {
      result.add(item);
      if (result.length >= catalogShelfMaxItems) break;
    }
  }
  return List.unmodifiable(result);
}
