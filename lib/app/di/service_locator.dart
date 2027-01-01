import 'dart:async';
import 'dart:developer' as developer;
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:iris/app/router/app_router.dart';
import 'package:iris/entities/friend/data/mock_friends_repository.dart';
import 'package:iris/entities/friend/data/remote_friends_repository.dart';
import 'package:iris/entities/friend/domain/friends_repository.dart';
import 'package:iris/entities/user_rate/data/mock_user_rate_repository.dart';
import 'package:iris/entities/user_rate/data/shared_preferences_episode_sync_repository.dart';
import 'package:iris/entities/user_rate/domain/episode_watch_sync.dart';
import 'package:iris/entities/user_rate/domain/mark_episode_watched.dart';
import 'package:iris/entities/user_rate/data/remote_user_rate_repository.dart';
import 'package:iris/entities/user_rate/domain/user_rate_repository.dart';
import 'package:iris/entities/watch_progress/data/shared_preferences_watch_progress_repository.dart';
import 'package:iris/entities/watch_progress/domain/watch_progress_repository.dart';
import 'package:iris/features/anime_details/data/datasources/mock_anime_details_data_source.dart';
import 'package:iris/features/anime_details/data/datasources/remote_anime_details_data_source.dart';
import 'package:iris/features/anime_details/data/repositories/mock_anime_details_repository.dart';
import 'package:iris/features/anime_details/data/repositories/mock_similar_anime_repository.dart';
import 'package:iris/features/anime_details/data/repositories/remote_anime_details_repository.dart';
import 'package:iris/features/anime_details/data/repositories/remote_similar_anime_repository.dart';
import 'package:iris/features/anime_details/domain/repositories/anime_details_repository.dart';
import 'package:iris/features/anime_details/domain/repositories/similar_anime_repository.dart';
import 'package:iris/features/app_update/data/github_app_update_repository.dart';
import 'package:iris/features/app_update/data/repositories/android_app_update_download_repository.dart';
import 'package:iris/features/app_update/data/repositories/windows_app_update_download_repository.dart';
import 'package:iris/app/bootstrap/windows_update_restart.dart';
import 'package:iris/features/app_update/domain/repositories/app_update_download_repository.dart';
import 'package:iris/features/app_update/domain/repositories/app_update_repository.dart';
import 'package:iris/features/characters/data/mock_characters_repository.dart';
import 'package:iris/features/characters/data/remote_characters_repository.dart';
import 'package:iris/features/characters/domain/repositories/characters_repository.dart';
import 'package:iris/features/anime_list/data/repositories/mock_anime_genres_repository.dart';
import 'package:iris/features/anime_list/data/repositories/remote_anime_genres_repository.dart';
import 'package:iris/features/anime_list/domain/repositories/anime_genres_repository.dart';
import 'package:iris/features/anime_list/data/datasources/mock_anime_list_data_source.dart';
import 'package:iris/features/anime_list/data/datasources/remote_anime_list_data_source.dart';
import 'package:iris/features/anime_list/data/datasources/remote_catalog_showcase_data_source.dart';
import 'package:iris/features/anime_list/data/repositories/mock_anime_list_repository.dart';
import 'package:iris/features/anime_list/data/repositories/mock_catalog_showcase_repository.dart';
import 'package:iris/features/profile/data/repositories/mock_user_list_repository.dart';
import 'package:iris/features/profile/data/repositories/remote_user_list_repository.dart';
import 'package:iris/features/profile/domain/repositories/user_list_repository.dart';
import 'package:iris/features/anime_list/data/repositories/remote_anime_list_repository.dart';
import 'package:iris/features/anime_list/data/repositories/remote_catalog_showcase_repository.dart';
import 'package:iris/features/anime_list/domain/repositories/anime_list_repository.dart';
import 'package:iris/features/anime_list/domain/repositories/catalog_showcase_repository.dart';
import 'package:iris/features/anime_list/presentation/bloc/anime_list_bloc.dart';
import 'package:iris/features/anime_list/presentation/bloc/anime_search_bloc.dart';
import 'package:iris/features/anime_list/presentation/cubit/catalog_showcase_cubit.dart';
import 'package:iris/features/anime_list/data/repositories/shared_preferences_search_history_repository.dart';
import 'package:iris/features/anime_list/domain/repositories/search_history_repository.dart';
import 'package:iris/features/auth/data/datasources/shikimori_account_data_source.dart';
import 'package:iris/features/auth/data/datasources/web_authenticator.dart';
import 'package:iris/features/auth/data/repositories/mock_auth_repository.dart';
import 'package:iris/features/auth/data/repositories/shikimori_auth_repository.dart';
import 'package:iris/features/auth/domain/repositories/auth_repository.dart';
import 'package:iris/shared/platform/download_foreground_service_adapter.dart';
import 'package:iris/features/downloads/data/adapters/libtorrent_download_engine_adapter.dart';
import 'package:iris/features/downloads/data/datasources/download_registry_data_source.dart';
import 'package:iris/features/downloads/data/datasources/shikimori_download_poster_data_source.dart';
import 'package:iris/features/downloads/data/repositories/downloads_repository_impl.dart';
import 'package:iris/features/downloads/data/repositories/mock_downloads_repository.dart';
import 'package:iris/features/downloads/domain/repositories/downloads_repository.dart';
import 'package:iris/features/player/data/adapters/libtorrent_engine_adapter.dart';
import 'package:iris/features/player/data/adapters/method_channel_player_media_controls.dart';
import 'package:iris/features/player/data/adapters/player_runtime_memory_adapter.dart';
import 'package:iris/features/player/data/datasources/libtorrent_player_data_source.dart';
import 'package:iris/features/player/data/repositories/aniskip_skip_times_repository.dart';
import 'package:iris/features/player/data/repositories/mock_episode_metadata_repository.dart';
import 'package:iris/features/player/data/repositories/tenrai_episode_metadata_repository.dart';
import 'package:iris/features/player/data/repositories/mock_player_repository.dart';
import 'package:iris/features/player/data/repositories/release_player_repository.dart';
import 'package:iris/features/player/data/repositories/mock_player_skip_times_repository.dart';
import 'package:iris/features/player/data/repositories/local_player_repository.dart';
import 'package:iris/features/player/data/repositories/online_player_repository.dart';
import 'package:iris/features/player/data/repositories/player_decoding_preferences_repository_impl.dart';
import 'package:iris/features/player/data/repositories/shared_preferences_subtitle_preferences_repository.dart';
import 'package:iris/features/player/data/repositories/shared_preferences_track_preferences_repository.dart';
import 'package:iris/features/player/data/repositories/streaming_or_local_player_repository.dart';
import 'package:iris/features/player/data/repositories/torrent_player_repository.dart';
import 'package:iris/features/player/domain/player_media_controls.dart';
import 'package:iris/features/player/domain/repositories/episode_metadata_repository.dart';
import 'package:iris/features/player/domain/repositories/player_decoding_preferences_repository.dart';
import 'package:iris/features/player/domain/repositories/player_repository.dart';
import 'package:iris/features/player/domain/repositories/player_skip_times_repository.dart';
import 'package:iris/features/player/domain/repositories/player_track_preferences_repository.dart';
import 'package:iris/features/player/domain/repositories/subtitle_preferences_repository.dart';
import 'package:iris/features/player/presentation/widgets/media_kit_player_viewport_factory.dart';
import 'package:iris/features/player/presentation/widgets/mock_player_viewport_factory.dart';
import 'package:iris/features/player/presentation/widgets/player_viewport_factory.dart';
import 'package:iris/features/saved_torrents/data/repositories/shared_preferences_saved_torrents_repository.dart';
import 'package:iris/features/saved_torrents/domain/repositories/saved_torrents_repository.dart';
import 'package:iris/features/downloads/data/adapters/online_episode_downloader.dart';
import 'package:iris/features/online_sources/data/repositories/shared_preferences_online_quality_preferences.dart';
import 'package:iris/features/online_sources/domain/repositories/online_quality_preferences.dart';
import 'package:iris/features/online_sources/data/datasources/aksor_data_source.dart';
import 'package:iris/features/online_sources/data/datasources/anilibria_data_source.dart';
import 'package:iris/features/online_sources/data/datasources/animejoy_data_source.dart';
import 'package:iris/features/online_sources/data/datasources/animejoy_session.dart';
import 'package:iris/features/online_sources/data/datasources/kodik_data_source.dart';
import 'package:iris/features/online_sources/data/datasources/yummy_anime_data_source.dart';
import 'package:iris/features/online_sources/data/repositories/anilibria_online_sources_repository.dart';
import 'package:iris/features/online_sources/data/repositories/animejoy_online_sources_repository.dart';
import 'package:iris/features/online_sources/data/repositories/cached_online_sources_repository.dart';
import 'package:iris/features/online_sources/data/repositories/combined_online_sources_repository.dart';
import 'package:iris/features/online_sources/data/repositories/mock_animejoy_account_repository.dart';
import 'package:iris/features/online_sources/data/repositories/yummy_anime_online_sources_repository.dart';
import 'package:iris/features/online_sources/domain/entities/online_provider.dart';
import 'package:iris/features/online_sources/data/repositories/mock_online_sources_repository.dart';
import 'package:iris/features/online_sources/domain/repositories/animejoy_account_repository.dart';
import 'package:iris/features/online_sources/domain/repositories/online_releases_search.dart';
import 'package:iris/features/online_sources/domain/repositories/online_sources_repository.dart';
import 'package:iris/features/settings/data/repositories/shared_preferences_app_settings_repository.dart';
import 'package:iris/features/settings/domain/repositories/app_settings_repository.dart';
import 'package:iris/features/watch_sources/data/datasources/mock_watch_sources_data_source.dart';
import 'package:iris/features/watch_sources/data/datasources/remote_watch_sources_data_source.dart';
import 'package:iris/features/watch_sources/data/repositories/mock_watch_sources_repository.dart';
import 'package:iris/features/watch_sources/data/repositories/remote_watch_sources_repository.dart';
import 'package:iris/features/watch_sources/data/repositories/shared_preferences_watch_sources_tab_repository.dart';
import 'package:iris/features/watch_sources/domain/repositories/watch_sources_repository.dart';
import 'package:iris/features/watch_sources/domain/repositories/watch_sources_tab_repository.dart';
import 'package:iris/shared/network/anilibria_api.dart';
import 'package:iris/shared/network/anilibria_api_client.dart';
import 'package:iris/shared/network/dio_factory.dart';
import 'package:iris/shared/network/aniskip_api_client.dart';
import 'package:iris/shared/network/aniskip_dio_factory.dart';
import 'package:iris/shared/network/tenrai_api_client.dart';
import 'package:iris/shared/network/tenrai_dio_factory.dart';
import 'package:iris/shared/network/nyaa_api.dart';
import 'package:iris/shared/network/nyaa_api_client.dart';
import 'package:iris/shared/network/shikimori_graph_ql_client.dart';
import 'package:iris/shared/network/shikimori_oauth_client.dart';
import 'package:iris/shared/network/shikimori_oauth_config.dart';
import 'package:iris/shared/network/shikimori_rest_client.dart';
import 'package:iris/shared/network/video_server_dio_factory.dart';
import 'package:iris/shared/network/yummy_anime_api.dart';
import 'package:iris/shared/network/yummy_anime_api_client.dart';
import 'package:iris/shared/storage/shikimori_session_store.dart';
import 'package:iris/shared/storage/stream_cache_storage.dart';
import 'package:iris/shared/torrent/torrent_activity_registry.dart';
import 'package:iris/shared/window/player_screen_mode.dart';
import 'package:iris/shared/window/picture_in_picture.dart';
import 'package:iris/shared/window/ios_picture_in_picture.dart';
import 'package:iris/shared/window/screen_brightness_control.dart';
import 'package:iris/shared/window/windows_fullscreen.dart';

final serviceLocator = GetIt.instance;

PlayerRepository createReleasePlayerRepository(
  String magnet, {
  String animeId = '',
  bool preferLocalRelease = false,
}) => ReleasePlayerRepository(
  magnet: magnet,
  animeId: animeId,
  preferLocalRelease: preferLocalRelease,
  player: serviceLocator<PlayerRepository>(),
  downloads: serviceLocator<DownloadsRepository>(),
);

Future<void> configureDependencies({
  bool useMocks = false,
  bool reset = false,
}) async {
  if (reset) {
    await serviceLocator.reset();
  }

  _registerNetwork();
  serviceLocator
    ..registerLazySingleton<GoRouter>(AppRouter.createRouter)
    ..registerSingleton<SharedPreferences>(
      await SharedPreferences.getInstance(),
    );

  if (useMocks) {
    _registerMocks();
  } else {
    await _registerReal();
  }

  _registerCommon();
}

void _registerNetwork() {
  // Desktop has no app links: the default browser comes back to a
  // server the app runs on its own machine.
  final loopback =
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux);

  serviceLocator
    ..registerLazySingleton<ShikimoriSessionStore>(
      () => ShikimoriSessionStore(const FlutterSecureStorage()),
    )
    ..registerSingleton<ShikimoriOAuthConfig>(
      ShikimoriOAuthConfig.fromEnvironment(
        redirectUri: loopback
            ? ShikimoriOAuthConfig.loopbackRedirectUri
            : kDebugMode && defaultTargetPlatform == TargetPlatform.android
            ? ShikimoriOAuthConfig.devAppRedirectUri
            : ShikimoriOAuthConfig.appRedirectUri,
      ),
    )
    ..registerLazySingleton<ShikimoriOAuthClient>(
      () => ShikimoriOAuthClient(
        dio: createShikimoriOAuthDio(),
        config: serviceLocator<ShikimoriOAuthConfig>(),
      ),
    )
    ..registerLazySingleton<Dio>(
      () => createShikimoriDio(
        session: serviceLocator<ShikimoriSessionStore>(),
        oauth: serviceLocator<ShikimoriOAuthClient>(),
      ),
    )
    ..registerLazySingleton<ShikimoriGraphQlClient>(
      () => ShikimoriGraphQlClient(dio: serviceLocator<Dio>()),
    )
    ..registerLazySingleton<ShikimoriRestClient>(
      () => ShikimoriRestClient(dio: serviceLocator<Dio>()),
    )
    ..registerLazySingleton<NyaaApiClient>(
      () => NyaaApiClient(dio: createJsonApiDio(baseUrl: NyaaApi.baseUrl)),
    )
    ..registerLazySingleton<AnilibriaApiClient>(
      () => AnilibriaApiClient(
        dio: createJsonApiDio(baseUrl: AnilibriaApi.baseUrl),
      ),
    )
    ..registerLazySingleton<YummyAnimeApiClient>(
      () => YummyAnimeApiClient(
        dio: createJsonApiDio(
          baseUrl: YummyAnimeApi.baseUrl,
          // A long-running anime lists thousands of videos.
          receiveTimeout: const Duration(seconds: 30),
        ),
      ),
    )
    ..registerLazySingleton<AniSkipApiClient>(
      () => AniSkipApiClient(dio: createAniSkipDio()),
    )
    ..registerLazySingleton<TenraiApiClient>(
      () => TenraiApiClient(dio: createTenraiDio()),
    );
}

void _registerMocks() {
  serviceLocator
    ..registerLazySingleton<AuthRepository>(MockAuthRepository.new)
    ..registerLazySingleton<UserRateRepository>(MockUserRateRepository.new)
    ..registerLazySingleton<MockAnimeListDataSource>(
      MockAnimeListDataSource.new,
    )
    ..registerLazySingleton<MockAnimeDetailsDataSource>(
      MockAnimeDetailsDataSource.new,
    )
    ..registerLazySingleton<MockWatchSourcesDataSource>(
      MockWatchSourcesDataSource.new,
    )
    ..registerLazySingleton<AnimeListRepository>(
      () => MockAnimeListRepository(
        dataSource: serviceLocator<MockAnimeListDataSource>(),
        userRates: _mockUserRates(),
      ),
    )
    ..registerLazySingleton<CatalogShowcaseRepository>(
      () => MockCatalogShowcaseRepository(
        dataSource: serviceLocator<MockAnimeListDataSource>(),
        userRates: _mockUserRates(),
      ),
    )
    ..registerLazySingleton<SimilarAnimeRepository>(
      () => MockSimilarAnimeRepository(userRates: _mockUserRates()),
    )
    ..registerLazySingleton<FriendsRepository>(MockFriendsRepository.new)
    ..registerLazySingleton<AppUpdateRepository>(NoAppUpdateRepository.new)
    ..registerLazySingleton<AnimejoyAccountRepository>(
      MockAnimejoyAccountRepository.new,
      dispose: (repository) =>
          (repository as MockAnimejoyAccountRepository).dispose(),
    )
    ..registerLazySingleton<CharactersRepository>(MockCharactersRepository.new)
    ..registerLazySingleton<UserListRepository>(
      () => MockUserListRepository(
        rates: _mockUserRates(),
        titles: () async => [
          for (final dto
              in await serviceLocator<MockAnimeListDataSource>()
                  .fetchPopularAnime())
            dto.anime,
        ],
      ),
    )
    ..registerLazySingleton<AnimeGenresRepository>(
      MockAnimeGenresRepository.new,
    )
    ..registerLazySingleton<AnimeDetailsRepository>(
      () => MockAnimeDetailsRepository(
        dataSource: serviceLocator<MockAnimeDetailsDataSource>(),
      ),
    )
    ..registerLazySingleton<WatchSourcesRepository>(
      () => MockWatchSourcesRepository(
        dataSource: serviceLocator<MockWatchSourcesDataSource>(),
      ),
    )
    ..registerLazySingleton<DownloadsRepository>(MockDownloadsRepository.new)
    ..registerLazySingleton<OnlineSourcesRepository>(
      MockOnlineSourcesRepository.new,
    )
    ..registerLazySingleton<OnlineReleasesSearch>(
      MockOnlineSourcesRepository.new,
    )
    ..registerLazySingleton<PlayerRepository>(MockPlayerRepository.new)
    ..registerFactory<PlayerMediaControls>(NoPlayerMediaControls.new)
    ..registerLazySingleton<PlayerSkipTimesRepository>(
      MockPlayerSkipTimesRepository.new,
    )
    ..registerLazySingleton<EpisodeMetadataRepository>(
      MockEpisodeMetadataRepository.new,
    )
    ..registerLazySingleton<PlayerViewportFactory>(
      MockPlayerViewportFactory.new,
    );
}

/// The mock user rates, which the mock catalog and lists read directly.
MockUserRateRepository _mockUserRates() =>
    serviceLocator<UserRateRepository>() as MockUserRateRepository;

Future<void> _registerReal() async {
  final supportDirectory = await getApplicationSupportDirectory();
  final temporaryDirectory = await getTemporaryDirectory();

  final streamCache = StreamCacheStorage(
    directory: Directory(path.join(temporaryDirectory.path, 'iris', 'stream')),
  );
  serviceLocator.registerSingleton<StreamCacheStorage>(streamCache);
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    serviceLocator.registerLazySingleton<AppUpdateDownloadRepository>(
      () => AndroidAppUpdateDownloadRepository(
        dio: createJsonApiDio(
          baseUrl: AppReleasesApi.baseUrl,
          receiveTimeout: const Duration(seconds: 60),
        ),
        supportDirectory: () async => supportDirectory,
        foregroundService: const MethodChannelDownloadForegroundServiceAdapter(
          owner: 'app_update',
        ),
      ),
    );
  }
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows) {
    serviceLocator
      ..registerLazySingleton<WindowsUpdateRestart>(
        () => WindowsUpdateRestart(
          flushWatchProgress: () =>
              (serviceLocator<WatchProgressRepository>()
                      as SharedPreferencesWatchProgressRepository)
                  .flushForRestart(),
          flushDownloads: () =>
              (serviceLocator<DownloadsRepository>() as DownloadsRepositoryImpl)
                  .flushForRestart(),
        ),
      )
      ..registerLazySingleton<WindowsAppUpdateDownloadRepository>(
        () => WindowsAppUpdateDownloadRepository(
          dio: createJsonApiDio(
            baseUrl: AppReleasesApi.baseUrl,
            receiveTimeout: const Duration(seconds: 60),
          ),
          supportDirectory: () async => supportDirectory,
          prepareForRestart:
              serviceLocator<WindowsUpdateRestart>().prepareForRestart,
        ),
      );
    final windowsUpdates = serviceLocator<WindowsAppUpdateDownloadRepository>();
    try {
      // Portable builds keep updating from ZIP; silent updates require setup.
      if (await windowsUpdates.canInstall()) {
        serviceLocator.registerSingleton<AppUpdateDownloadRepository>(
          windowsUpdates,
        );
      }
    } on Object catch (error) {
      developer.log(
        'Windows installer registration is unavailable; using portable updates.',
        name: 'iris.app_update',
        error: error,
      );
    }
  }
  // Leftovers of a crashed or killed session are useless after restart.
  unawaited(streamCache.prepare());

  serviceLocator
    ..registerLazySingleton<TorrentActivityRegistry>(
      TorrentActivityRegistry.new,
    )
    ..registerLazySingleton<AuthRepository>(
      () => ShikimoriAuthRepository(
        oauth: serviceLocator<ShikimoriOAuthClient>(),
        session: serviceLocator<ShikimoriSessionStore>(),
        accounts: ShikimoriAccountDataSource(
          client: serviceLocator<ShikimoriGraphQlClient>(),
        ),
        authenticator: FlutterWebAuthenticator(
          callbackUrlScheme:
              serviceLocator<ShikimoriOAuthConfig>().callbackUrlScheme,
        ),
        preferences: serviceLocator<SharedPreferences>(),
        // flutter_web_auth_2's web flow needs a callback page iris lacks.
        platformSupported: !kIsWeb,
      ),
    )
    ..registerLazySingleton<UserRateRepository>(
      () => RemoteUserRateRepository(
        graphQl: serviceLocator<ShikimoriGraphQlClient>(),
        rest: serviceLocator<ShikimoriRestClient>(),
        session: serviceLocator<ShikimoriSessionStore>(),
      ),
    )
    ..registerLazySingleton<FriendsRepository>(
      () => RemoteFriendsRepository(
        client: serviceLocator<ShikimoriRestClient>(),
      ),
    )
    ..registerLazySingleton<AppUpdateRepository>(() {
      final target = kIsWeb ? null : _appBuildTarget();
      if (target == null) {
        return NoAppUpdateRepository(
          installed: () async => (await PackageInfo.fromPlatform()).version,
        );
      }
      return GitHubAppUpdateRepository(
        dio: createJsonApiDio(baseUrl: AppReleasesApi.baseUrl),
        preferences: serviceLocator<SharedPreferences>(),
        target: target,
      );
    })
    ..registerLazySingleton<CharactersRepository>(
      () => RemoteCharactersRepository(
        graphQl: serviceLocator<ShikimoriGraphQlClient>(),
        rest: serviceLocator<ShikimoriRestClient>(),
      ),
    )
    ..registerLazySingleton<UserListRepository>(
      () => RemoteUserListRepository(
        client: serviceLocator<ShikimoriGraphQlClient>(),
      ),
    )
    ..registerLazySingleton<AnimeGenresRepository>(
      () => RemoteAnimeGenresRepository(
        client: serviceLocator<ShikimoriGraphQlClient>(),
      ),
    )
    ..registerLazySingleton<RemoteAnimeListDataSource>(
      () => RemoteAnimeListDataSource(
        client: serviceLocator<ShikimoriGraphQlClient>(),
      ),
    )
    ..registerLazySingleton<RemoteCatalogShowcaseDataSource>(
      () => RemoteCatalogShowcaseDataSource(
        client: serviceLocator<ShikimoriGraphQlClient>(),
        rest: serviceLocator<ShikimoriRestClient>(),
      ),
    )
    ..registerLazySingleton<RemoteAnimeDetailsDataSource>(
      () => RemoteAnimeDetailsDataSource(
        client: serviceLocator<ShikimoriGraphQlClient>(),
      ),
    )
    ..registerLazySingleton<RemoteWatchSourcesDataSource>(
      () =>
          RemoteWatchSourcesDataSource(client: serviceLocator<NyaaApiClient>()),
    )
    ..registerLazySingleton<LibtorrentEngineAdapter>(
      () => LibtorrentEngineAdapterImpl(
        streamCache: serviceLocator<StreamCacheStorage>(),
      ),
    )
    ..registerLazySingleton<PlayerRuntimeMemoryAdapter>(
      MethodChannelPlayerRuntimeMemoryAdapter.new,
    )
    ..registerLazySingleton<LibtorrentPlayerDataSource>(
      () => LibtorrentPlayerDataSource(
        engine: serviceLocator<LibtorrentEngineAdapter>(),
        memoryAdapter: serviceLocator<PlayerRuntimeMemoryAdapter>(),
        activityRegistry: serviceLocator<TorrentActivityRegistry>(),
      ),
    )
    ..registerLazySingleton<AnimeListRepository>(
      () => RemoteAnimeListRepository(
        dataSource: serviceLocator<RemoteAnimeListDataSource>(),
      ),
    )
    ..registerLazySingleton<CatalogShowcaseRepository>(
      () => RemoteCatalogShowcaseRepository(
        dataSource: serviceLocator<RemoteCatalogShowcaseDataSource>(),
        friendsRepository: serviceLocator<FriendsRepository>(),
      ),
    )
    ..registerLazySingleton<SimilarAnimeRepository>(
      () => RemoteSimilarAnimeRepository(
        rest: serviceLocator<ShikimoriRestClient>(),
        graphQl: serviceLocator<ShikimoriGraphQlClient>(),
        session: serviceLocator<ShikimoriSessionStore>(),
      ),
    )
    ..registerLazySingleton<AnimeDetailsRepository>(
      () => RemoteAnimeDetailsRepository(
        dataSource: serviceLocator<RemoteAnimeDetailsDataSource>(),
      ),
    )
    ..registerLazySingleton<WatchSourcesRepository>(
      () => RemoteWatchSourcesRepository(
        dataSource: serviceLocator<RemoteWatchSourcesDataSource>(),
      ),
    )
    ..registerLazySingleton<AnimejoySession>(
      () => AnimejoySession(
        dio: createVideoServerDio(),
        storage: const FlutterSecureStorage(),
      ),
      dispose: (session) => session.dispose(),
    )
    ..registerLazySingleton<AnimejoyAccountRepository>(
      () => serviceLocator<AnimejoySession>(),
    )
    ..registerLazySingleton<CombinedOnlineSourcesRepository>(() {
      final videoServers = createVideoServerDio();
      final kodik = KodikDataSource(dio: videoServers);
      return CombinedOnlineSourcesRepository(
        // AniLibria first: its own release is better than a copy.
        providers: {
          OnlineProvider.anilibria: AnilibriaOnlineSourcesRepository(
            dataSource: AnilibriaDataSource(
              client: serviceLocator<AnilibriaApiClient>(),
            ),
          ),
          OnlineProvider.yummyAnime: YummyAnimeOnlineSourcesRepository(
            dataSource: YummyAnimeDataSource(
              client: serviceLocator<YummyAnimeApiClient>(),
            ),
            kodik: kodik,
            aksor: AksorDataSource(dio: videoServers),
          ),
          OnlineProvider.animejoy: AnimejoyOnlineSourcesRepository(
            dataSource: AnimejoyDataSource(
              dio: videoServers,
              session: serviceLocator<AnimejoySession>(),
              kodik: kodik,
            ),
          ),
        },
      );
    })
    ..registerLazySingleton<CachedOnlineSourcesRepository>(
      () => CachedOnlineSourcesRepository(
        repository: serviceLocator<CombinedOnlineSourcesRepository>(),
        search: serviceLocator<CombinedOnlineSourcesRepository>(),
        sessionGeneration: (provider) => provider == OnlineProvider.animejoy
            ? serviceLocator<AnimejoyAccountRepository>().generation
            : null,
      ),
    )
    // One cached repository behind both: the search fills the release cache
    // as sites answer, so the episode list and player avoid re-fetching it.
    ..registerLazySingleton<OnlineSourcesRepository>(
      () => serviceLocator<CachedOnlineSourcesRepository>(),
    )
    ..registerLazySingleton<OnlineReleasesSearch>(
      () => serviceLocator<CachedOnlineSourcesRepository>(),
    )
    ..registerLazySingleton<PlayerRepository>(
      () => StreamingOrLocalPlayerRepository(
        streaming: TorrentPlayerRepository(
          dataSource: serviceLocator<LibtorrentPlayerDataSource>(),
        ),
        online: OnlinePlayerRepository(
          repository: serviceLocator<OnlineSourcesRepository>(),
          qualityPreferences: serviceLocator<OnlineQualityPreferences>(),
          animejoyAccount: serviceLocator<AnimejoyAccountRepository>(),
        ),
        local: LocalPlayerRepository(
          downloadsRepository: serviceLocator<DownloadsRepository>(),
          memoryAdapter: serviceLocator<PlayerRuntimeMemoryAdapter>(),
        ),
      ),
    )
    ..registerLazySingleton<PlayerSkipTimesRepository>(
      () => AniSkipSkipTimesRepository(
        client: serviceLocator<AniSkipApiClient>(),
      ),
    )
    ..registerLazySingleton<EpisodeMetadataRepository>(
      () => TenraiEpisodeMetadataRepository(
        client: serviceLocator<TenraiApiClient>(),
      ),
    )
    ..registerFactory<PlayerMediaControls>(
      () =>
          !kIsWeb &&
              (defaultTargetPlatform == TargetPlatform.android ||
                  defaultTargetPlatform == TargetPlatform.iOS ||
                  defaultTargetPlatform == TargetPlatform.windows)
          ? MethodChannelPlayerMediaControls()
          : const NoPlayerMediaControls(),
    )
    ..registerLazySingleton<PlayerViewportFactory>(
      () => defaultTargetPlatform == TargetPlatform.windows && !kIsWeb
          ? MediaKitPlayerViewportFactory(
              repository: serviceLocator<PlayerRepository>(),
              onlineQuality: serviceLocator<OnlineQualityPreferences>(),
              enterNativeFullscreen: WindowsFullscreen.enter,
              exitNativeFullscreen: WindowsFullscreen.exit,
              pictureInPicture: WindowsPictureInPicture(),
            )
          : MediaKitPlayerViewportFactory(
              repository: serviceLocator<PlayerRepository>(),
              onlineQuality: serviceLocator<OnlineQualityPreferences>(),
              // Phones and tablets only; see _registerCommon.
              brightness: serviceLocator.isRegistered<ScreenBrightnessControl>()
                  ? serviceLocator<ScreenBrightnessControl>()
                  : null,
              pictureInPicture: defaultTargetPlatform == TargetPlatform.android
                  ? AndroidPictureInPicture()
                  : defaultTargetPlatform == TargetPlatform.iOS
                  ? IOSPictureInPicture()
                  : null,
            ),
    );

  // Last: the downloads restore at once, and load online episodes through
  // the online sources registered above.
  await _registerDownloads(supportDirectory);
}

Future<void> _registerDownloads(Directory supportDirectory) async {
  final downloadsDirectory = Directory(
    path.join(supportDirectory.path, 'offline_downloads'),
  );
  const registryName = 'downloads_registry.json';
  final legacyRegistry = File(path.join(supportDirectory.path, registryName));
  final registryInDownloads = defaultTargetPlatform == TargetPlatform.iOS;
  serviceLocator
    ..registerLazySingleton<LibtorrentDownloadEngineAdapter>(
      LibtorrentDownloadEngineAdapterImpl.new,
    )
    ..registerLazySingleton<DownloadForegroundServiceAdapter>(
      () => defaultTargetPlatform == TargetPlatform.android && !kIsWeb
          ? const MethodChannelDownloadForegroundServiceAdapter()
          : const NoopDownloadForegroundServiceAdapter(),
    )
    ..registerLazySingleton<DownloadRegistryDataSource>(
      () => DownloadRegistryDataSource(
        registryFile: registryInDownloads
            ? File(path.join(downloadsDirectory.path, registryName))
            : legacyRegistry,
        legacyRegistryFile: registryInDownloads ? legacyRegistry : null,
      ),
    );

  final repository = DownloadsRepositoryImpl(
    engine: serviceLocator<LibtorrentDownloadEngineAdapter>(),
    registry: serviceLocator<DownloadRegistryDataSource>(),
    downloadsDirectory: downloadsDirectory,
    foregroundService: serviceLocator<DownloadForegroundServiceAdapter>(),
    streamCache: serviceLocator<StreamCacheStorage>(),
    activityRegistry: serviceLocator<TorrentActivityRegistry>(),
    onlineDownloader: OnlineEpisodeDownloader(
      repository: serviceLocator<OnlineSourcesRepository>(),
      dio: createVideoServerDio(),
    ),
    posterLookup: ShikimoriDownloadPosterDataSource(
      client: serviceLocator<ShikimoriGraphQlClient>(),
    ).fetch,
  );
  serviceLocator.registerSingleton<DownloadsRepository>(
    repository,
    dispose: (_) => repository.close(),
  );
  // Downloads are not worth a launch: one that cannot read its list (an
  // engine that did not start, a disk that refuses) tries again when the
  // downloads are next asked for, and says so there.
  try {
    await repository.restore();
  } on Object catch (error, stackTrace) {
    developer.log(
      'Downloads could not be restored at launch.',
      name: 'iris.downloads',
      error: error,
      stackTrace: stackTrace,
    );
  }
}

/// Registrations that are the same with and without mocks.
void _registerCommon() {
  final phone =
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);
  if (phone) {
    serviceLocator.registerLazySingleton<ScreenBrightnessControl>(
      () => const PluginScreenBrightnessControl(),
    );
  }
  serviceLocator
    ..registerLazySingleton<AppSettingsRepository>(
      () => SharedPreferencesAppSettingsRepository(
        serviceLocator<SharedPreferences>(),
      ),
    )
    ..registerLazySingleton<PlayerScreenMode>(
      () => phone ? const PhonePlayerScreenMode() : const NoPlayerScreenMode(),
    )
    ..registerLazySingleton<EpisodeWatchSync>(
      () => EpisodeWatchSync(
        storage: SharedPreferencesEpisodeSyncRepository(
          serviceLocator<SharedPreferences>(),
        ),
        rates: serviceLocator<UserRateRepository>(),
        sessionGeneration: () =>
            serviceLocator<ShikimoriSessionStore>().generation,
      ),
      dispose: (sync) => sync.close(),
    )
    ..registerLazySingleton<EpisodeMarker>(
      () => serviceLocator<EpisodeWatchSync>(),
    )
    ..registerLazySingleton<SubtitlePreferencesRepository>(
      () => SharedPreferencesSubtitlePreferencesRepository(
        serviceLocator<SharedPreferences>(),
      ),
    )
    ..registerLazySingleton<PlayerDecodingPreferencesRepository>(
      () => PlayerDecodingPreferencesRepositoryImpl(
        serviceLocator<SharedPreferences>(),
      ),
    )
    ..registerLazySingleton<OnlineQualityPreferences>(
      () => SharedPreferencesOnlineQualityPreferences(
        serviceLocator<SharedPreferences>(),
      ),
    )
    ..registerLazySingleton<WatchProgressRepository>(
      () => SharedPreferencesWatchProgressRepository(
        serviceLocator<SharedPreferences>(),
      ),
    )
    ..registerLazySingleton<PlayerTrackPreferencesRepository>(
      () => SharedPreferencesTrackPreferencesRepository(
        serviceLocator<SharedPreferences>(),
      ),
    )
    ..registerLazySingleton<WatchSourcesTabRepository>(
      () => SharedPreferencesWatchSourcesTabRepository(
        serviceLocator<SharedPreferences>(),
      ),
    )
    ..registerLazySingleton<SavedTorrentsRepository>(
      () => SharedPreferencesSavedTorrentsRepository(
        serviceLocator<SharedPreferences>(),
      ),
    )
    ..registerLazySingleton<SearchHistoryRepository>(
      () => SharedPreferencesSearchHistoryRepository(
        serviceLocator<SharedPreferences>(),
      ),
    )
    ..registerFactory<AnimeListBloc>(
      () => AnimeListBloc(
        repository: serviceLocator<AnimeListRepository>(),
        rateChanges: serviceLocator<UserRateRepository>().changes,
      ),
    )
    ..registerFactory<CatalogShowcaseCubit>(
      () => CatalogShowcaseCubit(
        repository: serviceLocator<CatalogShowcaseRepository>(),
        rateChanges: serviceLocator<UserRateRepository>().changes,
      ),
    )
    ..registerFactory<AnimeSearchBloc>(
      () => AnimeSearchBloc(
        repository: serviceLocator<AnimeListRepository>(),
        rateChanges: serviceLocator<UserRateRepository>().changes,
      ),
    );
}

/// The release file this build updates from, or null where releases carry
/// none (an ABI without an APK, or an unsupported platform).
AppBuildTarget? _appBuildTarget() {
  switch (defaultTargetPlatform) {
    case TargetPlatform.android:
      final abi = AppBuildTarget.androidAbiName(Abi.current());
      return abi == null ? null : AppBuildTarget.android(abi);
    case TargetPlatform.iOS:
      return const AppBuildTarget.ios();
    case TargetPlatform.windows:
      return serviceLocator.isRegistered<AppUpdateDownloadRepository>()
          ? const AppBuildTarget.windowsInstaller()
          : const AppBuildTarget.windows();
    default:
      return null;
  }
}
