import 'dart:math' as math;

import 'package:iris/entities/anime/domain/anime_summary.dart';
import 'package:iris/entities/anime/domain/anime_titles.dart';
import 'package:iris/entities/friend/data/mock_friends_repository.dart';
import 'package:iris/entities/friend/domain/friend.dart';
import 'package:iris/entities/user_rate/data/mock_user_rate_repository.dart';
import 'package:iris/entities/user_rate/domain/user_rate.dart';
import 'package:iris/features/anime_list/data/datasources/mock_anime_list_data_source.dart';
import 'package:iris/features/anime_list/data/mappers/shikimori_anime_mapper.dart';
import 'package:iris/features/anime_list/domain/entities/anime_list_item.dart';
import 'package:iris/features/anime_list/domain/entities/catalog_showcase.dart';
import 'package:iris/features/anime_list/domain/repositories/catalog_showcase_repository.dart';

class MockCatalogShowcaseRepository implements CatalogShowcaseRepository {
  MockCatalogShowcaseRepository({required this.dataSource, this.userRates});

  final MockAnimeListDataSource dataSource;
  final MockUserRateRepository? userRates;
  int _shuffleSeed = 0;

  @override
  Future<CatalogShowcase> fetchShowcase({
    required bool signedIn,
    DateTime? now,
  }) async {
    final timestamp = now ?? DateTime.now();
    final catalogItems = await _catalogItems(signedIn: signedIn);
    final ongoing = _attachRates(_mockOngoingItems, signedIn: signedIn);
    final discoverExtra = _attachRates(_mockDiscoverExtra, signedIn: signedIn);
    final upcoming = _attachRates(_mockUpcomingItems, signedIn: signedIn);

    final fromPlanned = signedIn
        ? [
            for (final item in [...catalogItems, ...ongoing, ...discoverExtra])
              if (item.userRate?.status == UserRateStatus.planned) item,
          ]
        : const <AnimeListItem>[];

    final discover = await fetchDiscoverShelf(signedIn: signedIn);

    final thisSeason = [
      if (catalogItems.isNotEmpty) catalogItems.first,
      ...ongoing,
    ];
    final lastSeason = catalogItems.length > 1
        ? catalogItems.sublist(1)
        : catalogItems;

    return CatalogShowcase(
      shelves: buildCatalogShelves(
        now: timestamp,
        signedIn: signedIn,
        fromPlanned: fromPlanned,
        thisSeason: thisSeason,
        lastSeason: lastSeason,
        discover: discover,
        upcoming: upcoming,
      ),
      generatedAt: timestamp,
    );
  }

  @override
  Future<List<AnimeListItem>> fetchDiscoverShelf({
    required bool signedIn,
  }) async {
    final pool = [
      for (final item in _attachRates(_mockDiscoverExtra, signedIn: signedIn))
        if (!signedIn || item.userRate == null) item,
    ];
    final random = math.Random(++_shuffleSeed);
    pool.shuffle(random);
    return pool;
  }

  @override
  Future<List<AnimeListItem>> fetchPlannedShelf() async {
    final catalogItems = await _catalogItems(signedIn: true);
    final ongoing = _attachRates(_mockOngoingItems, signedIn: true);
    final discoverExtra = _attachRates(_mockDiscoverExtra, signedIn: true);
    return [
      for (final item in [...catalogItems, ...ongoing, ...discoverExtra])
        if (item.userRate?.status == UserRateStatus.planned) item,
    ];
  }

  @override
  Future<CatalogShelf?> fetchFriendsShelf({required String userId}) async {
    final items = _attachRates(_mockDiscoverExtra, signedIn: true);
    if (items.isEmpty) return null;
    final friend = MockFriendsRepository.all.first;
    return CatalogShelf(
      id: CatalogShelfId.friends,
      items: items,
      friendRates: {
        for (final (index, item) in items.indexed)
          item.anime.id: FriendRate(
            friend: friend,
            rate: UserRate(
              id: 'mock_friend_rate_$index',
              status: index == 0
                  ? UserRateStatus.completed
                  : UserRateStatus.watching,
              episodes: index == 0 ? item.anime.episodes : 5,
              score: index == 0 ? 9 : 8,
            ),
          ),
      },
    );
  }

  @override
  Future<List<CatalogShelfAnchor>> fetchSimilarAnchors({
    required String userId,
  }) async => const [
    CatalogShelfAnchor(
      id: '52991',
      titles: AnimeTitles(
        name: 'Sousou no Frieren',
        russian: 'Провожающая в последний путь Фрирен',
        english: 'Frieren: Beyond Journey’s End',
      ),
    ),
    CatalogShelfAnchor(
      id: '5114',
      titles: AnimeTitles(
        name: 'Fullmetal Alchemist: Brotherhood',
        russian: 'Стальной алхимик: Братство',
        english: 'Fullmetal Alchemist: Brotherhood',
      ),
    ),
  ];

  @override
  Future<List<AnimeListItem>> fetchSimilarForAnchor({
    required String anchorId,
  }) async {
    final items = _attachRates(_mockDiscoverExtra, signedIn: true);
    return [
      for (final item in items)
        if (item.userRate == null && item.anime.id != anchorId) item,
    ];
  }

  Future<List<AnimeListItem>> _catalogItems({required bool signedIn}) async {
    final raw = await dataSource.fetchPopularAnime();
    return _attachRates([
      for (final dto in raw) mapShikimoriAnimeToDomain(dto).anime,
    ], signedIn: signedIn);
  }

  List<AnimeListItem> _attachRates(
    List<AnimeSummary> summaries, {
    required bool signedIn,
  }) => [
    for (final anime in summaries)
      AnimeListItem(
        anime: anime,
        userRate: signedIn ? userRates?.rates[anime.id] : null,
      ),
  ];
}

const _mockOngoingItems = [
  AnimeSummary(
    id: '900101',
    name: 'Mock Ongoing One',
    russian: 'Онгоинг 1',
    kind: 'tv',
    score: 8.1,
    status: 'ongoing',
    episodes: 12,
    episodesAired: 5,
    airedOn: '2027-01-05',
    posterUrl: '',
  ),
  AnimeSummary(
    id: '900102',
    name: 'Mock Ongoing Two',
    russian: 'Онгоинг 2',
    kind: 'tv',
    score: 7.9,
    status: 'ongoing',
    episodes: 12,
    episodesAired: 4,
    airedOn: '2027-01-06',
    posterUrl: '',
  ),
  AnimeSummary(
    id: '900103',
    name: 'Mock Ongoing Three',
    russian: 'Онгоинг 3',
    kind: 'tv',
    score: 8.3,
    status: 'ongoing',
    episodes: 24,
    episodesAired: 3,
    airedOn: '2027-01-07',
    posterUrl: '',
  ),
  AnimeSummary(
    id: '900104',
    name: 'Mock Ongoing Four',
    russian: 'Онгоинг 4',
    kind: 'tv',
    score: 7.8,
    status: 'ongoing',
    episodes: 12,
    episodesAired: 2,
    airedOn: '2027-01-08',
    posterUrl: '',
  ),
];

const _mockDiscoverExtra = [
  AnimeSummary(
    id: '900201',
    name: 'Odd Taxi',
    russian: 'Необычное такси',
    kind: 'tv',
    score: 8.67,
    status: 'released',
    episodes: 13,
    episodesAired: 13,
    airedOn: '2021-04-06',
    posterUrl: '',
  ),
  AnimeSummary(
    id: '900202',
    name: 'Ping Pong the Animation',
    russian: 'Пинг-понг',
    kind: 'tv',
    score: 8.62,
    status: 'released',
    episodes: 11,
    episodesAired: 11,
    airedOn: '2014-04-11',
    posterUrl: '',
  ),
  AnimeSummary(
    id: '900203',
    name: 'Sora yori mo Tooi Basho',
    russian: 'Дальше, чем космос',
    kind: 'tv',
    score: 8.51,
    status: 'released',
    episodes: 13,
    episodesAired: 13,
    airedOn: '2018-01-02',
    posterUrl: '',
  ),
];

const _mockUpcomingItems = [
  AnimeSummary(
    id: '900301',
    name: 'Mock Upcoming Sequel',
    russian: 'Ожидаемый сиквел',
    kind: 'tv',
    score: 0,
    status: 'anons',
    episodes: 12,
    episodesAired: 0,
    airedOn: '2027-04',
    posterUrl: '',
  ),
];
