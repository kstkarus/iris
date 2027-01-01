import 'dart:math' as math;

import 'package:iris/entities/friend/domain/friends_repository.dart';
import 'package:iris/features/anime_list/data/datasources/remote_catalog_showcase_data_source.dart';
import 'package:iris/features/anime_list/data/mappers/shikimori_anime_mapper.dart';
import 'package:iris/features/anime_list/domain/entities/anime_list_item.dart';
import 'package:iris/features/anime_list/domain/entities/catalog_showcase.dart';
import 'package:iris/features/anime_list/domain/entities/season_filter.dart';
import 'package:iris/features/anime_list/domain/repositories/catalog_showcase_repository.dart';

class RemoteCatalogShowcaseRepository implements CatalogShowcaseRepository {
  const RemoteCatalogShowcaseRepository({
    required this.dataSource,
    required this.friendsRepository,
    this.random,
  });

  final RemoteCatalogShowcaseDataSource dataSource;
  final FriendsRepository friendsRepository;
  final math.Random? random;

  @override
  Future<CatalogShowcase> fetchShowcase({
    required bool signedIn,
    DateTime? now,
  }) async {
    final timestamp = now ?? DateTime.now();
    final raw = await dataSource.fetchShowcase(
      signedIn: signedIn,
      currentSeason: currentSeasonFilter(timestamp),
      previousSeason: previousSeasonFilter(timestamp),
    );

    final shelves = buildCatalogShelves(
      now: timestamp,
      signedIn: signedIn,
      fromPlanned: raw.fromPlanned
          .map(mapShikimoriAnimeToDomain)
          .toList(growable: false),
      thisSeason: raw.thisSeason
          .map(mapShikimoriAnimeToDomain)
          .toList(growable: false),
      lastSeason: raw.lastSeason
          .map(mapShikimoriAnimeToDomain)
          .toList(growable: false),
      discover: raw.discover
          .map(mapShikimoriAnimeToDomain)
          .toList(growable: false),
      upcoming: raw.upcoming
          .map(mapShikimoriAnimeToDomain)
          .toList(growable: false),
    );

    return CatalogShowcase(shelves: shelves, generatedAt: timestamp);
  }

  @override
  Future<List<AnimeListItem>> fetchDiscoverShelf({
    required bool signedIn,
  }) async {
    final raw = await dataSource.fetchDiscoverShelf(signedIn: signedIn);
    return raw.map(mapShikimoriAnimeToDomain).toList(growable: false);
  }

  @override
  Future<List<AnimeListItem>> fetchPlannedShelf() async {
    final raw = await dataSource.fetchPlannedShelf();
    return raw.map(mapShikimoriAnimeToDomain).toList(growable: false);
  }

  @override
  Future<CatalogShelf?> fetchFriendsShelf({required String userId}) async {
    final allFriends = await friendsRepository.friends(userId);
    if (allFriends.isEmpty) return null;
    final activeFriends = orderFriendsByRecentOnline(allFriends);
    final activity = await dataSource.fetchFriendsRecentRates(activeFriends);
    final selected = selectFriendShowcaseCandidates(activity);
    if (selected.isEmpty) return null;

    final enriched = await dataSource.fetchAnimesByIdsWithRates([
      for (final entry in selected) entry.animeId,
    ]);
    final animeById = <String, AnimeListItem>{
      for (final dto in enriched) dto.anime.id: mapShikimoriAnimeToDomain(dto),
    };
    return buildFriendsShowcaseShelf(selected: selected, animeById: animeById);
  }

  @override
  Future<List<CatalogShelfAnchor>> fetchSimilarAnchors({
    required String userId,
  }) async {
    final candidates = await dataSource.fetchCompletedAnchors(userId);
    return selectSimilarAnchorPool(candidates, random: random);
  }

  @override
  Future<List<AnimeListItem>> fetchSimilarForAnchor({
    required String anchorId,
  }) async {
    final raw = await dataSource.fetchSimilarUnlistedAnimes(anchorId);
    return [
      for (final dto in raw)
        if (isWatchableAnime(dto.anime)) mapShikimoriAnimeToDomain(dto),
    ];
  }
}
