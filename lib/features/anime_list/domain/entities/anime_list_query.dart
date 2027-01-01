import 'package:iris/entities/user_rate/domain/user_rate.dart';
import 'package:iris/features/anime_list/domain/entities/anime_genre.dart';
import 'package:iris/features/anime_list/domain/entities/season_filter.dart';
import 'package:iris/shared/utils/equality.dart';

enum AnimeListSortOption { popularity, score, airedOn }

enum AnimeKindFilter { tv, tv13, movie, ova, ona }

enum AnimeStatusFilter { released, ongoing, announced }

/// Age ratings offered; Shikimori's `rx` is never shown.
enum AnimeRatingFilter { g, pg, pg13, r, rPlus }

/// Episode length: under 10 minutes, under 30, and longer.
enum AnimeDurationFilter { short, standard, long }

/// Original work the anime was adapted from (or an original production).
enum AnimeOriginFilter { original, manga, lightNovel, visualNovel, game }

class AnimeListFilters {
  const AnimeListFilters({
    this.kinds = const {},
    this.statuses = const {},
    this.myList = const {},
    this.hideCompleted = false,
    this.hideInList = false,
    this.genres = const {},
    this.seasons = const {},
    this.ratings = const {},
    this.durations = const {},
    this.origins = const {},
    this.minScore,
  });

  final Set<AnimeKindFilter> kinds;
  final Set<AnimeStatusFilter> statuses;

  /// Titles in the signed-in user's list with these statuses.
  final Set<UserRateStatus> myList;

  /// Leaves out what the user has finished.
  final bool hideCompleted;

  /// Leaves out everything already present in the user's list.
  final bool hideInList;

  /// Titles with all of these.
  final Set<AnimeGenre> genres;
  final Set<SeasonFilter> seasons;
  final Set<AnimeRatingFilter> ratings;
  final Set<AnimeDurationFilter> durations;
  final Set<AnimeOriginFilter> origins;

  /// Minimum Shikimori score (1–9), or null for any score.
  final int? minScore;

  int get activeCount =>
      kinds.length +
      statuses.length +
      myList.length +
      (hideCompleted ? 1 : 0) +
      (hideInList ? 1 : 0) +
      genres.length +
      seasons.length +
      ratings.length +
      durations.length +
      origins.length +
      (minScore != null ? 1 : 0);

  AnimeListFilters copyWith({
    Set<AnimeKindFilter>? kinds,
    Set<AnimeStatusFilter>? statuses,
    Set<UserRateStatus>? myList,
    bool? hideCompleted,
    bool? hideInList,
    Set<AnimeGenre>? genres,
    Set<SeasonFilter>? seasons,
    Set<AnimeRatingFilter>? ratings,
    Set<AnimeDurationFilter>? durations,
    Set<AnimeOriginFilter>? origins,
    int? minScore,
    bool clearMinScore = false,
  }) => AnimeListFilters(
    kinds: kinds ?? this.kinds,
    statuses: statuses ?? this.statuses,
    myList: myList ?? this.myList,
    hideCompleted: hideCompleted ?? this.hideCompleted,
    hideInList: hideInList ?? this.hideInList,
    genres: genres ?? this.genres,
    seasons: seasons ?? this.seasons,
    ratings: ratings ?? this.ratings,
    durations: durations ?? this.durations,
    origins: origins ?? this.origins,
    minScore: clearMinScore ? null : (minScore ?? this.minScore),
  );

  bool get hasAny =>
      kinds.isNotEmpty ||
      statuses.isNotEmpty ||
      usesMyList ||
      genres.isNotEmpty ||
      seasons.isNotEmpty ||
      ratings.isNotEmpty ||
      durations.isNotEmpty ||
      origins.isNotEmpty ||
      minScore != null;

  /// Whether the filters need a signed-in account.
  bool get usesMyList => myList.isNotEmpty || hideCompleted || hideInList;

  bool matchesMyListStatus(UserRateStatus? status) {
    if (hideInList) return status == null;
    return (myList.isEmpty || myList.contains(status)) &&
        (!hideCompleted || status != UserRateStatus.completed);
  }

  /// The same filters without the user's list, for a signed-out catalog.
  AnimeListFilters withoutMyList() => AnimeListFilters(
    kinds: kinds,
    statuses: statuses,
    genres: genres,
    seasons: seasons,
    ratings: ratings,
    durations: durations,
    origins: origins,
    minScore: minScore,
  );

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }

    return other is AnimeListFilters &&
        sameSet(other.kinds, kinds) &&
        sameSet(other.statuses, statuses) &&
        sameSet(other.myList, myList) &&
        other.hideCompleted == hideCompleted &&
        other.hideInList == hideInList &&
        sameSet(other.genres, genres) &&
        sameSet(other.seasons, seasons) &&
        sameSet(other.ratings, ratings) &&
        sameSet(other.durations, durations) &&
        sameSet(other.origins, origins) &&
        other.minScore == minScore;
  }

  @override
  int get hashCode => Object.hash(
    Object.hashAllUnordered(kinds),
    Object.hashAllUnordered(statuses),
    Object.hashAllUnordered(myList),
    hideCompleted,
    hideInList,
    Object.hashAllUnordered(genres),
    Object.hashAllUnordered(seasons),
    Object.hashAllUnordered(ratings),
    Object.hashAllUnordered(durations),
    Object.hashAllUnordered(origins),
    minScore,
  );
}

class AnimeListQuery {
  const AnimeListQuery({
    required this.page,
    required this.limit,
    this.search = '',
    this.sort = AnimeListSortOption.popularity,
    this.filters = const AnimeListFilters(),
  });

  final int page;
  final int limit;
  final String search;
  final AnimeListSortOption sort;
  final AnimeListFilters filters;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }

    return other is AnimeListQuery &&
        other.page == page &&
        other.limit == limit &&
        other.search == search &&
        other.sort == sort &&
        other.filters == filters;
  }

  @override
  int get hashCode => Object.hash(page, limit, search, sort, filters);
}
