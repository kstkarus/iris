import 'dart:math' as math;

import 'package:iris/entities/anime/domain/anime_summary.dart';
import 'package:iris/entities/anime/domain/anime_titles.dart';
import 'package:iris/entities/friend/domain/friend.dart';
import 'package:iris/entities/user_rate/domain/user_rate.dart';
import 'package:iris/features/anime_list/domain/entities/anime_list_item.dart';
import 'package:iris/features/anime_list/domain/entities/anime_list_query.dart';
import 'package:iris/features/anime_list/domain/entities/season_filter.dart';
import 'package:iris/shared/utils/equality.dart';

enum CatalogShelfId {
  fromPlanned,
  thisSeason,
  lastSeason,
  friends,
  similarTo,
  discover,
  upcoming,
}

/// The anime a "Similar to ..." showcase shelf is anchored on.
class CatalogShelfAnchor {
  const CatalogShelfAnchor({required this.id, required this.titles});

  final String id;
  final AnimeTitles titles;

  @override
  bool operator ==(Object other) =>
      other is CatalogShelfAnchor && other.id == id && other.titles == titles;

  @override
  int get hashCode => Object.hash(id, titles);
}

/// A scored completed entry eligible to anchor the "Similar to ..." shelf.
class SimilarAnchorCandidate {
  const SimilarAnchorCandidate({required this.anchor, required this.score});

  final CatalogShelfAnchor anchor;
  final int score;
}

/// One lightweight friend-activity entry fetched before enriching anime
/// metadata via GraphQL `animes(ids: ...)`.
class FriendActivityCandidate {
  const FriendActivityCandidate({
    required this.friend,
    required this.animeId,
    required this.rate,
    this.updatedAt,
  });

  final Friend friend;
  final String animeId;
  final UserRate rate;
  final DateTime? updatedAt;
}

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
    this.anchor,
    this.canSwitchAnchor = false,
    this.friendRates = const {},
  });

  final CatalogShelfId id;
  final List<AnimeListItem> items;
  final SeasonFilter? season;
  final CatalogBrowsePreset? browsePreset;
  final bool canShuffle;

  /// Anchor title for [CatalogShelfId.similarTo].
  final CatalogShelfAnchor? anchor;

  /// Whether the shelf header offers a button to switch [anchor].
  final bool canSwitchAnchor;

  /// Per-anime friend context (keyed by anime ID) for [CatalogShelfId.friends].
  final Map<String, FriendRate> friendRates;

  CatalogShelf copyWith({
    List<AnimeListItem>? items,
    CatalogShelfAnchor? anchor,
    bool? canSwitchAnchor,
    Map<String, FriendRate>? friendRates,
  }) => CatalogShelf(
    id: id,
    items: items ?? this.items,
    season: season,
    browsePreset: browsePreset,
    canShuffle: canShuffle,
    anchor: anchor ?? this.anchor,
    canSwitchAnchor: canSwitchAnchor ?? this.canSwitchAnchor,
    friendRates: friendRates ?? this.friendRates,
  );

  @override
  bool operator ==(Object other) =>
      other is CatalogShelf &&
      other.id == id &&
      sameList(other.items, items) &&
      other.season == season &&
      other.browsePreset == browsePreset &&
      other.canShuffle == canShuffle &&
      other.anchor == anchor &&
      other.canSwitchAnchor == canSwitchAnchor &&
      sameMap(other.friendRates, friendRates);

  @override
  int get hashCode => Object.hash(
    id,
    Object.hashAll(items),
    season,
    browsePreset,
    canShuffle,
    anchor,
    canSwitchAnchor,
    Object.hashAllUnordered(
      friendRates.entries.map((entry) => Object.hash(entry.key, entry.value)),
    ),
  );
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

/// Maximum number of recently active friends queried for the "From friends"
/// showcase shelf so GraphQL traffic stays small even for large friend lists.
const catalogMaxActiveFriends = 10;

/// Orders [friends] by [Friend.lastOnlineAt] descending (`null` last),
/// preserving input order on ties, and caps the result to [maxCount].
List<Friend> orderFriendsByRecentOnline(
  List<Friend> friends, {
  int maxCount = catalogMaxActiveFriends,
}) {
  final indexed = [for (final (i, friend) in friends.indexed) (i, friend)];
  indexed.sort((a, b) {
    final aTime = a.$2.lastOnlineAt;
    final bTime = b.$2.lastOnlineAt;
    if (aTime != null && bTime != null) {
      final byTime = bTime.compareTo(aTime);
      if (byTime != 0) return byTime;
    } else if (aTime != null) {
      return -1;
    } else if (bTime != null) {
      return 1;
    }
    return a.$1.compareTo(b.$1);
  });
  return List.unmodifiable([
    for (final entry in indexed.take(maxCount)) entry.$2,
  ]);
}

/// Ranks, deduplicates, and anti-spam-caps friends' recent watch activity.
///
/// Drops `planned`, `dropped`, and low-rated `onHold` entries, prefers high
/// scores / completed / newly started watches over routine episode bumps,
/// limits each friend to [maxPerFriend] picks (backfilling up to 4 when a user
/// only has 1–2 active friends), and interleaves friends so no single person
/// monopolizes consecutive cards.
List<FriendActivityCandidate> selectFriendShowcaseCandidates(
  Iterable<FriendActivityCandidate> candidates, {
  int maxItems = 20,
  int maxPerFriend = 2,
}) {
  final bestByAnime = <String, FriendActivityCandidate>{};
  for (final candidate in candidates) {
    if (candidate.animeId.isEmpty) continue;
    if (!_isEligibleFriendRate(candidate.rate)) continue;
    final existing = bestByAnime[candidate.animeId];
    if (existing == null || _compareFriendActivity(candidate, existing) < 0) {
      bestByAnime[candidate.animeId] = candidate;
    }
  }
  if (bestByAnime.isEmpty) return const [];

  final byFriend = <String, List<FriendActivityCandidate>>{};
  for (final candidate in bestByAnime.values) {
    byFriend.putIfAbsent(candidate.friend.id, () => []).add(candidate);
  }
  for (final entries in byFriend.values) {
    entries.sort(_compareFriendActivity);
  }

  final pool = <FriendActivityCandidate>[
    for (final entries in byFriend.values) ...entries.take(maxPerFriend),
  ];

  // Small friend circle backfill: if strict per-friend capping leaves a very
  // sparse row, allow up to 4 picks per friend so 1–2 friends still fill a row.
  const sparseThreshold = 6;
  if (pool.length < sparseThreshold) {
    final backfillCap = maxPerFriend * 2;
    for (final entries in byFriend.values) {
      if (entries.length > maxPerFriend) {
        pool.addAll(
          entries.skip(maxPerFriend).take(backfillCap - maxPerFriend),
        );
      }
    }
  }

  pool.sort(_compareFriendActivity);

  // Interleave so the same friend is not placed consecutively when another
  // friend still has an unplaced pick.
  final remaining = List<FriendActivityCandidate>.of(pool);
  final ordered = <FriendActivityCandidate>[];
  String? lastFriendId;
  while (remaining.isNotEmpty && ordered.length < maxItems) {
    var pickIndex = remaining.indexWhere((c) => c.friend.id != lastFriendId);
    if (pickIndex < 0) pickIndex = 0;
    final chosen = remaining.removeAt(pickIndex);
    ordered.add(chosen);
    lastFriendId = chosen.friend.id;
  }
  return List.unmodifiable(ordered);
}

bool _isEligibleFriendRate(UserRate rate) => switch (rate.status) {
  UserRateStatus.completed ||
  UserRateStatus.rewatching ||
  UserRateStatus.watching => true,
  UserRateStatus.onHold => rate.score >= 7,
  UserRateStatus.planned || UserRateStatus.dropped => false,
};

DateTime _friendActivityEffectiveTime(FriendActivityCandidate candidate) {
  final base =
      candidate.updatedAt ??
      DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
  final rate = candidate.rate;
  final int bonusDays;
  if (rate.score >= 8) {
    bonusDays = 14;
  } else if (rate.score > 0 && rate.score <= 5) {
    bonusDays = -14;
  } else if (rate.status == UserRateStatus.completed ||
      rate.status == UserRateStatus.rewatching) {
    bonusDays = 7;
  } else if (rate.status == UserRateStatus.watching &&
      (rate.episodes <= 2 || rate.score >= 6)) {
    bonusDays = 3;
  } else if (rate.status == UserRateStatus.onHold && rate.score >= 7) {
    bonusDays = 3;
  } else {
    bonusDays = 0;
  }
  return base.add(Duration(days: bonusDays));
}

int _compareFriendActivity(
  FriendActivityCandidate a,
  FriendActivityCandidate b,
) {
  final byEffective = _friendActivityEffectiveTime(
    b,
  ).compareTo(_friendActivityEffectiveTime(a));
  if (byEffective != 0) return byEffective;
  final byScore = b.rate.score.compareTo(a.rate.score);
  if (byScore != 0) return byScore;
  final aTime = a.updatedAt;
  final bTime = b.updatedAt;
  if (aTime != null && bTime != null) {
    final byTime = bTime.compareTo(aTime);
    if (byTime != 0) return byTime;
  } else if (aTime != null) {
    return -1;
  } else if (bTime != null) {
    return 1;
  }
  return a.animeId.compareTo(b.animeId);
}

/// Builds the [CatalogShelfId.friends] shelf from ranked [selected] activity
/// entries and their GraphQL-enriched [animeById] summaries.
///
/// Keeps only watchable titles and surfaces unwatched / planned titles ahead of
/// ones the signed-in user already completed or dropped.
CatalogShelf? buildFriendsShowcaseShelf({
  required List<FriendActivityCandidate> selected,
  required Map<String, AnimeListItem> animeById,
}) {
  final fresh = <(AnimeListItem, FriendRate)>[];
  final inProgress = <(AnimeListItem, FriendRate)>[];
  final alreadySeen = <(AnimeListItem, FriendRate)>[];
  final seenIds = <String>{};

  for (final candidate in selected) {
    final item = animeById[candidate.animeId];
    if (item == null ||
        !isWatchableAnime(item.anime) ||
        !seenIds.add(item.anime.id)) {
      continue;
    }
    final pair = (
      item,
      FriendRate(friend: candidate.friend, rate: candidate.rate),
    );
    switch (item.userRate?.status) {
      case null || UserRateStatus.planned:
        fresh.add(pair);
      case UserRateStatus.watching ||
          UserRateStatus.rewatching ||
          UserRateStatus.onHold:
        inProgress.add(pair);
      case UserRateStatus.completed || UserRateStatus.dropped:
        alreadySeen.add(pair);
    }
  }

  final combined = [
    ..._interleavePairs(fresh),
    ..._interleavePairs(inProgress),
    ..._interleavePairs(alreadySeen),
  ].take(catalogShelfMaxItems).toList(growable: false);
  if (combined.isEmpty) return null;

  return CatalogShelf(
    id: CatalogShelfId.friends,
    items: List.unmodifiable([for (final entry in combined) entry.$1]),
    friendRates: Map.unmodifiable({
      for (final entry in combined) entry.$1.anime.id: entry.$2,
    }),
  );
}

List<(AnimeListItem, FriendRate)> _interleavePairs(
  List<(AnimeListItem, FriendRate)> source,
) {
  if (source.length <= 2) return source;
  final remaining = List<(AnimeListItem, FriendRate)>.of(source);
  final ordered = <(AnimeListItem, FriendRate)>[];
  String? lastFriendId;
  while (remaining.isNotEmpty) {
    var pickIndex = remaining.indexWhere(
      (entry) => entry.$2.friend.id != lastFriendId,
    );
    if (pickIndex < 0) pickIndex = 0;
    final chosen = remaining.removeAt(pickIndex);
    ordered.add(chosen);
    lastFriendId = chosen.$2.friend.id;
  }
  return ordered;
}

/// Selects and shuffles completed anchor titles for the "Similar to ..." shelf:
/// uses 8–10 rated titles when at least 3 exist, otherwise supplements them
/// with unrated / 7-rated completed entries so anchor switching has variety.
List<CatalogShelfAnchor> selectSimilarAnchorPool(
  Iterable<SimilarAnchorCandidate> candidates, {
  math.Random? random,
}) {
  final seen = <String>{};
  final highRated = <CatalogShelfAnchor>[];
  final neutral = <CatalogShelfAnchor>[];
  final rest = <CatalogShelfAnchor>[];

  for (final candidate in candidates) {
    final id = candidate.anchor.id;
    if (id.isEmpty || !seen.add(id)) continue;
    if (candidate.score >= 8) {
      highRated.add(candidate.anchor);
    } else if (candidate.score == 0 || candidate.score == 7) {
      neutral.add(candidate.anchor);
    } else {
      rest.add(candidate.anchor);
    }
  }

  final rng = random ?? math.Random();
  highRated.shuffle(rng);
  if (highRated.length >= 3) {
    return List.unmodifiable(highRated);
  }
  neutral.shuffle(rng);
  if (highRated.isNotEmpty || neutral.isNotEmpty) {
    return List.unmodifiable([...highRated, ...neutral]);
  }
  rest.shuffle(rng);
  return List.unmodifiable(rest);
}

/// Inserts or replaces [shelf] in [current] while keeping the canonical
/// showcase order (`fromPlanned` → seasonal rows in their current relative
/// order → `friends` → `similarTo` → `discover` → `upcoming`).
List<CatalogShelf> upsertShowcaseShelf(
  List<CatalogShelf> current,
  CatalogShelf shelf,
) {
  final without = [
    for (final existing in current)
      if (existing.id != shelf.id) existing,
  ];
  final targetRank = _shelfOrderGroup(shelf.id);
  final insertAt = without.indexWhere(
    (existing) => _shelfOrderGroup(existing.id) > targetRank,
  );
  if (insertAt < 0) {
    return List.unmodifiable([...without, shelf]);
  }
  return List.unmodifiable([
    ...without.take(insertAt),
    shelf,
    ...without.skip(insertAt),
  ]);
}

int _shelfOrderGroup(CatalogShelfId id) => switch (id) {
  CatalogShelfId.fromPlanned => 0,
  // Both seasonal shelves share one group so early-season ordering
  // (`lastSeason` before `thisSeason`) is preserved untouched.
  CatalogShelfId.thisSeason || CatalogShelfId.lastSeason => 1,
  CatalogShelfId.friends => 2,
  CatalogShelfId.similarTo => 3,
  CatalogShelfId.discover => 4,
  CatalogShelfId.upcoming => 5,
};
