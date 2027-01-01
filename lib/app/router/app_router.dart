import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'package:iris/app/bootstrap/windows_update_restart.dart';
import 'package:iris/app/di/service_locator.dart';
import 'package:iris/app/router/app_shell_page.dart';
import 'package:iris/app/router/shell_back_scope.dart';
import 'package:iris/entities/anime/domain/anime_titles.dart';
import 'package:iris/entities/friend/domain/friend.dart';
import 'package:iris/entities/friend/domain/friends_repository.dart';
import 'package:iris/entities/watch_progress/domain/watch_progress_repository.dart';
import 'package:iris/entities/user_rate/domain/mark_episode_watched.dart';
import 'package:iris/entities/user_rate/domain/user_rate_repository.dart';
import 'package:iris/entities/user_rate/presentation/user_rate_cubit.dart';
import 'package:iris/entities/user_rate/presentation/user_rate_book_cubit.dart';
import 'package:iris/features/online_sources/domain/repositories/online_quality_preferences.dart';
import 'package:iris/features/anime_details/domain/repositories/anime_details_repository.dart';
import 'package:iris/features/anime_details/domain/repositories/similar_anime_repository.dart';
import 'package:iris/features/anime_details/presentation/cubit/anime_details_cubit.dart';
import 'package:iris/features/anime_details/presentation/cubit/friend_rates_cubit.dart';
import 'package:iris/features/anime_details/presentation/cubit/similar_anime_cubit.dart';
import 'package:iris/features/anime_details/presentation/models/anime_desktop_watch_host.dart';
import 'package:iris/features/anime_details/presentation/models/anime_details_preview.dart';
import 'package:iris/features/anime_details/presentation/pages/anime_details_page.dart';
import 'package:iris/features/anime_list/domain/entities/catalog_showcase.dart';
import 'package:iris/features/anime_list/domain/repositories/anime_genres_repository.dart';
import 'package:iris/features/anime_list/presentation/cubit/anime_genres_cubit.dart';
import 'package:iris/features/anime_list/presentation/bloc/anime_list_bloc.dart';
import 'package:iris/features/anime_list/presentation/bloc/anime_search_bloc.dart';
import 'package:iris/features/anime_list/presentation/bloc/anime_list_event.dart';
import 'package:iris/features/anime_list/presentation/cubit/catalog_showcase_cubit.dart';
import 'package:iris/features/anime_list/presentation/pages/anime_list_page.dart';
import 'package:iris/features/anime_list/presentation/pages/catalog_showcase_page.dart';
import 'package:iris/features/anime_list/domain/repositories/anime_list_repository.dart';
import 'package:iris/features/anime_list/domain/repositories/search_history_repository.dart';
import 'package:iris/features/anime_list/presentation/cubit/anime_list_preview_cubit.dart';
import 'package:iris/features/anime_list/presentation/cubit/search_history_cubit.dart';
import 'package:iris/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:iris/features/auth/presentation/cubit/auth_state.dart';
import 'package:iris/features/auth/presentation/widgets/account_listener.dart';
import 'package:iris/features/characters/domain/entities/character_summary.dart';
import 'package:iris/features/characters/domain/repositories/characters_repository.dart';
import 'package:iris/features/characters/presentation/cubit/anime_characters_cubit.dart';
import 'package:iris/features/characters/presentation/cubit/character_cubit.dart';
import 'package:iris/features/characters/presentation/pages/anime_characters_page.dart';
import 'package:iris/features/characters/presentation/pages/character_page.dart';
import 'package:iris/features/downloads/domain/repositories/downloads_repository.dart';
import 'package:iris/features/downloads/domain/entities/download_item.dart';
import 'package:iris/features/player/domain/downloaded_player_source.dart';
import 'package:iris/features/downloads/domain/entities/download_title.dart';
import 'package:iris/features/downloads/presentation/pages/download_title_page.dart';
import 'package:iris/features/downloads/presentation/cubit/download_manager_cubit.dart';
import 'package:iris/features/downloads/presentation/pages/download_manager_page.dart';
import 'package:iris/features/downloads/presentation/pages/download_queue_page.dart';
import 'package:iris/features/online_sources/domain/repositories/online_releases_search.dart';
import 'package:iris/features/online_sources/presentation/cubit/online_releases_cubit.dart';
import 'package:iris/features/player/domain/entities/anime_player_source.dart';
import 'package:iris/features/player/domain/entities/player_track_preferences.dart';
import 'package:iris/features/player/domain/listed_episodes.dart';
import 'package:iris/features/player/domain/player_media_controls.dart';
import 'package:iris/features/player/domain/repositories/episode_metadata_repository.dart';
import 'package:iris/features/player/domain/repositories/player_decoding_preferences_repository.dart';
import 'package:iris/features/player/domain/repositories/player_repository.dart';
import 'package:iris/features/player/domain/repositories/player_skip_times_repository.dart';
import 'package:iris/features/player/domain/repositories/player_track_preferences_repository.dart';
import 'package:iris/features/player/domain/repositories/subtitle_preferences_repository.dart';
import 'package:iris/features/player/presentation/cubit/episode_mark_cubit.dart';
import 'package:iris/features/player/presentation/cubit/episode_metadata_cubit.dart';
import 'package:iris/features/player/presentation/cubit/player_cubit.dart';
import 'package:iris/features/player/presentation/cubit/player_decoding_preferences_cubit.dart';
import 'package:iris/features/player/presentation/cubit/player_source_cubit.dart';
import 'package:iris/features/player/presentation/cubit/player_subtitle_preferences_cubit.dart';
import 'package:iris/features/player/presentation/models/anime_player_args.dart';
import 'package:iris/features/player/presentation/models/anime_player_source_args.dart';
import 'package:iris/features/player/presentation/pages/player_page.dart';
import 'package:iris/features/player/presentation/pages/player_source_page.dart';
import 'package:iris/features/player/presentation/widgets/player_viewport_factory.dart';
import 'package:iris/features/profile/domain/entities/user_list_entry.dart';
import 'package:iris/features/profile/domain/repositories/user_list_repository.dart';
import 'package:iris/features/profile/presentation/cubit/friends_cubit.dart';
import 'package:iris/features/profile/presentation/cubit/user_list_cubit.dart';
import 'package:iris/features/profile/presentation/pages/profile_page.dart';
import 'package:iris/features/profile/presentation/pages/user_profile_page.dart';
import 'package:iris/features/saved_torrents/domain/repositories/saved_torrents_repository.dart';
import 'package:iris/features/saved_torrents/presentation/cubit/saved_torrents_cubit.dart';
import 'package:iris/features/settings/domain/entities/app_settings.dart';
import 'package:iris/features/settings/presentation/cubit/app_settings_cubit.dart';
import 'package:iris/features/settings/presentation/pages/settings_page.dart';
import 'package:iris/features/watch_sources/domain/repositories/watch_sources_repository.dart';
import 'package:iris/features/watch_sources/domain/repositories/watch_sources_tab_repository.dart';
import 'package:iris/features/watch_sources/presentation/cubit/watch_sources_cubit.dart';
import 'package:iris/features/watch_sources/presentation/cubit/watch_sources_tab_cubit.dart';
import 'package:iris/features/watch_sources/presentation/models/anime_watch_sources_args.dart';
import 'package:iris/features/watch_sources/presentation/pages/watch_sources_page.dart';
import 'package:iris/l10n/generated/app_localizations.dart';
import 'package:iris/shared/navigation/branch_navigation.dart';
import 'package:iris/shared/online/online_source_link.dart';
import 'package:iris/shared/storage/shikimori_session_store.dart';
import 'package:iris/shared/window/player_screen_mode.dart';

/// Opens a list row's anime with what the row knows of it.
void _openListed(BuildContext context, UserListEntry entry) =>
    context.pushInCurrentBranch(
      'anime-details',
      pathParameters: {'id': entry.anime.id},
      extra: AnimeDetailsPreview.fromSummary(entry.anime),
    );

void _openDownloaded(BuildContext context, DownloadTitle title) {
  final item = title.items.where((item) => item.animeId.isNotEmpty).firstOrNull;
  if (item == null) return;
  context.pushInCurrentBranch(
    'anime-details',
    pathParameters: {'id': item.animeId},
  );
}

void _downloadMore(BuildContext context, DownloadItem item) {
  context.pushInCurrentBranch(
    'torrent-stream-files',
    extra: AnimePlayerSourceArgs(
      animeId: item.animeId,
      animeTitles: item.animeTitles,
      sourceTitle: item.sourceTitle,
      magnet: item.magnet,
      posterUrl: item.posterUrl,
      initialDownloadMode: true,
    ),
  );
}

abstract final class AppRouter {
  static Future<void> _watchDownload(
    BuildContext context,
    DownloadItem item,
  ) async {
    final List<DownloadItem> items;
    try {
      items = await serviceLocator<DownloadsRepository>()
          .watchDownloads()
          .first;
    } on Object catch (error, stackTrace) {
      developer.log(
        'Unable to open downloaded episodes.',
        name: 'iris.downloads',
        error: error,
        stackTrace: stackTrace,
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context).downloadManagerUnableToLoad,
            ),
          ),
        );
      }
      return;
    }
    if (!context.mounted) return;
    final local = downloadedPlayerSource(
      items,
      item.magnet,
      animeId: item.animeId,
    );
    context.pushNamed(
      'player',
      extra: AnimePlayerArgs(
        AnimePlayerSource(
          animeId: item.animeId,
          animeTitle: item.animeTitle,
          animeRussian: item.animeRussian,
          animeEnglish: item.animeEnglish,
          sourceTitle: item.sourceTitle,
          sessionId:
              local?.sessionId ??
              downloadedSourceSessionId(item.animeId, item.magnet),
          files: local?.files ?? const [],
          listedEpisodes:
              context
                  .read<UserRateBookCubit?>()
                  ?.state[item.animeId]
                  ?.episodes ??
              0,
          fileIndex: item.fileIndex,
          fileName: item.fileName,
          magnet: item.magnet,
        ),
      ),
    );
  }

  static GoRouter createRouter() {
    final rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');
    return GoRouter(
      navigatorKey: rootNavigatorKey,
      initialLocation: '/',
      routes: [
        StatefulShellRoute(
          navigatorContainerBuilder: (context, navigationShell, children) =>
              BranchFocusStack(
                currentIndex: navigationShell.currentIndex,
                children: children,
              ),
          builder: (context, state, navigationShell) => AppShellPage(
            navigationShell: navigationShell,
            location: state.uri.path,
            detailsRepository: serviceLocator<AnimeDetailsRepository>(),
          ),
          branches: [
            StatefulShellBranch(
              initialLocation: '/',
              routes: [
                GoRoute(
                  path: '/',
                  name: 'anime-list',
                  builder: (context, state) {
                    final authState = context.read<AuthCubit>().state;
                    final accountId = accountIdOf(authState);
                    final signedIn = accountId != null;
                    var restored = false;
                    return MultiBlocProvider(
                      providers: [
                        BlocProvider(
                          lazy: false,
                          create: (_) =>
                              serviceLocator<CatalogShowcaseCubit>()..syncAuth(
                                restoring: authState is AuthRestoring,
                                accountId: accountId,
                              ),
                        ),
                        BlocProvider(
                          create: (_) => AnimeListPreviewCubit(
                            repository: serviceLocator<AnimeListRepository>(),
                          ),
                        ),
                        BlocProvider(
                          create: (_) => SearchHistoryCubit(
                            repository:
                                serviceLocator<SearchHistoryRepository>(),
                          ),
                        ),
                        BlocProvider(
                          create: (_) => AnimeGenresCubit(
                            repository: serviceLocator<AnimeGenresRepository>(),
                          ),
                        ),
                        BlocProvider(
                          create: (_) => serviceLocator<AnimeSearchBloc>()
                            ..add(
                              AnimeListAccountChanged(
                                signedIn: signedIn,
                                reload: false,
                              ),
                            ),
                        ),
                      ],
                      // Showcase waits for AuthRestoring to settle so the
                      // first load already matches the account (with Planned
                      // and Not-in-my-list) without flashing guest shelves.
                      child: BlocListener<AuthCubit, AuthState>(
                        listenWhen: (previous, current) {
                          restored = previous is AuthRestoring;
                          return (previous is AuthRestoring) !=
                                  (current is AuthRestoring) ||
                              accountIdOf(previous) != accountIdOf(current);
                        },
                        listener: (context, auth) {
                          final nextAccountId = accountIdOf(auth);
                          context.read<CatalogShowcaseCubit>().syncAuth(
                            restoring: auth is AuthRestoring,
                            accountId: nextAccountId,
                          );
                          if (nextAccountId != null || !restored) {
                            context.read<AnimeSearchBloc>().add(
                              AnimeListAccountChanged(
                                signedIn: nextAccountId != null,
                                reload: !restored,
                              ),
                            );
                          }
                        },
                        child: CatalogShowcasePage(
                          detailsRepository:
                              serviceLocator<AnimeDetailsRepository>(),
                        ),
                      ),
                    );
                  },
                  routes: [
                    GoRoute(
                      path: 'browse',
                      name: 'catalog-browse',
                      builder: (context, state) {
                        final preset = switch (state.extra) {
                          final CatalogBrowsePreset preset => preset,
                          _ => const CatalogBrowsePreset(),
                        };
                        final signedIn =
                            accountIdOf(context.read<AuthCubit>().state) !=
                            null;
                        var restored = false;
                        return MultiBlocProvider(
                          providers: [
                            BlocProvider(
                              create: (_) => serviceLocator<AnimeListBloc>()
                                ..add(
                                  AnimeListAccountChanged(
                                    signedIn: signedIn,
                                    reload: false,
                                  ),
                                )
                                ..add(
                                  AnimeListStarted(
                                    sort: preset.sort,
                                    filters: preset.filters,
                                  ),
                                ),
                            ),
                            BlocProvider(
                              create: (_) => AnimeListPreviewCubit(
                                repository:
                                    serviceLocator<AnimeListRepository>(),
                              ),
                            ),
                            BlocProvider(
                              create: (_) => SearchHistoryCubit(
                                repository:
                                    serviceLocator<SearchHistoryRepository>(),
                              ),
                            ),
                            BlocProvider(
                              create: (_) => AnimeGenresCubit(
                                repository:
                                    serviceLocator<AnimeGenresRepository>(),
                              ),
                            ),
                            BlocProvider(
                              create: (_) => serviceLocator<AnimeSearchBloc>()
                                ..add(
                                  AnimeListAccountChanged(
                                    signedIn: signedIn,
                                    reload: false,
                                  ),
                                )
                                ..add(
                                  AnimeListCriteriaApplied(
                                    sort: preset.sort,
                                    filters: signedIn
                                        ? preset.filters
                                        : preset.filters.withoutMyList(),
                                  ),
                                ),
                            ),
                          ],
                          child: BlocListener<AuthCubit, AuthState>(
                            listenWhen: (previous, current) {
                              restored = previous is AuthRestoring;
                              return accountIdOf(previous) !=
                                  accountIdOf(current);
                            },
                            listener: (context, auth) {
                              final event = AnimeListAccountChanged(
                                signedIn: accountIdOf(auth) != null,
                                reload: !restored,
                              );
                              context.read<AnimeListBloc>().add(event);
                              context.read<AnimeSearchBloc>().add(event);
                            },
                            child: AnimeListPage(
                              detailsRepository:
                                  serviceLocator<AnimeDetailsRepository>(),
                              showAppBar: true,
                              titleOverride: preset.title,
                            ),
                          ),
                        );
                      },
                    ),
                    _userProfileRoute(path: 'user/:id', name: 'user-profile'),
                    ..._detailRoutes(),
                  ],
                ),
              ],
            ),
            StatefulShellBranch(
              initialLocation: '/downloads',
              routes: [
                GoRoute(
                  path: '/downloads',
                  name: 'downloads',
                  builder: (context, state) {
                    return BlocProvider(
                      create: (_) => DownloadManagerCubit(
                        repository: serviceLocator<DownloadsRepository>(),
                      )..load(),
                      child: DownloadManagerPage(
                        onOpenAnime: (title) => _openDownloaded(context, title),
                        onDownloadMore: (item) => _downloadMore(context, item),
                        onBrowseCatalog: () => context.goNamed('anime-list'),
                        onOpenTitle: (title) =>
                            context.pushNamed('download-title', extra: title),
                        onWatch: (item) => _watchDownload(context, item),
                      ),
                    );
                  },
                  routes: [
                    GoRoute(
                      path: 'title',
                      name: 'download-title',
                      builder: (context, state) {
                        final title = state.extra;
                        if (title is! DownloadTitle) {
                          return const _InvalidRoutePage();
                        }
                        return BlocProvider(
                          create: (_) => DownloadManagerCubit(
                            repository: serviceLocator<DownloadsRepository>(),
                          )..load(),
                          child: DownloadTitlePage(
                            title: title,
                            onOpenAnime: (title) =>
                                _openDownloaded(context, title),
                            onDownloadMore: (item) =>
                                _downloadMore(context, item),
                            onWatch: (item) => _watchDownload(context, item),
                          ),
                        );
                      },
                    ),
                    GoRoute(
                      path: 'queue',
                      name: 'download-queue',
                      builder: (context, state) => BlocProvider(
                        create: (_) => DownloadManagerCubit(
                          repository: serviceLocator<DownloadsRepository>(),
                        )..load(),
                        child: DownloadQueuePage(
                          onOpenTitle: (title) =>
                              context.goNamed('download-title', extra: title),
                        ),
                      ),
                    ),
                    ..._detailRoutes(namePrefix: downloadsBranchRoutePrefix),
                  ],
                ),
              ],
            ),
            StatefulShellBranch(
              initialLocation: '/profile',
              routes: [
                GoRoute(
                  path: '/profile',
                  name: 'profile',
                  builder: (context, state) {
                    final accountId = accountIdOf(
                      context.read<AuthCubit>().state,
                    );
                    return MultiBlocProvider(
                      providers: [
                        BlocProvider(
                          create: (_) => UserListCubit(
                            repository: serviceLocator<UserListRepository>(),
                            changes:
                                serviceLocator<UserRateRepository>().changes,
                          )..show(accountId),
                        ),
                        BlocProvider(
                          create: (_) => FriendsCubit(
                            repository: serviceLocator<FriendsRepository>(),
                          )..show(accountId),
                        ),
                      ],
                      // The list and the friends follow the account.
                      child: AccountListener(
                        onChanged: (context, accountId) {
                          context.read<UserListCubit>().show(accountId);
                          context.read<FriendsCubit>().show(accountId);
                        },
                        child: ProfilePage(
                          onOpenAnime: (entry) => _openListed(context, entry),
                          onOpenFriend: (friend) => context.pushInCurrentBranch(
                            'user-profile',
                            pathParameters: {'id': friend.id},
                            extra: friend,
                          ),
                          onBrowseCatalog: () => context.goNamed('anime-list'),
                          onOpenSettings: () =>
                              context.pushInCurrentBranch('settings'),
                        ),
                      ),
                    );
                  },
                  routes: [
                    GoRoute(
                      path: 'settings',
                      name: '${profileBranchRoutePrefix}settings',
                      builder: (context, state) => const SettingsPage(),
                    ),
                    _userProfileRoute(
                      path: 'user/:id',
                      name: '${profileBranchRoutePrefix}user-profile',
                    ),
                    ..._detailRoutes(namePrefix: profileBranchRoutePrefix),
                  ],
                ),
              ],
            ),
          ],
        ),
        GoRoute(
          path: '/settings',
          name: 'settings',
          redirect: (_, _) => '/profile/settings',
        ),
        GoRoute(
          parentNavigatorKey: rootNavigatorKey,
          path: '/player',
          name: 'player',
          builder: (context, state) {
            final args = state.extra;
            if (args is! AnimePlayerArgs ||
                args.source.sessionId.trim().isEmpty) {
              _reportInvalidRouteArgs(routeName: 'player', extra: state.extra);
              return const _InvalidRoutePage();
            }

            final viewportFactory = serviceLocator<PlayerViewportFactory>();
            var choseEpisode = false;
            return MultiBlocProvider(
              providers: [
                BlocProvider(
                  create: (_) => PlayerSubtitlePreferencesCubit(
                    repository: serviceLocator<SubtitlePreferencesRepository>(),
                  )..loadPreferences(),
                ),
                BlocProvider(
                  create: (_) => PlayerDecodingPreferencesCubit(
                    repository:
                        serviceLocator<PlayerDecodingPreferencesRepository>(),
                  )..loadPreferences(),
                ),
                // Below the preference cubits: the media player reads them.
                BlocProvider(
                  create: (context) {
                    final cubit = PlayerCubit(
                      source: args.source,
                      repository: args.playFromRelease
                          ? createReleasePlayerRepository(
                              args.source.magnet,
                              animeId: args.source.animeId,
                              preferLocalRelease: args.preferLocalRelease,
                            )
                          : serviceLocator<PlayerRepository>(),
                      engine: viewportFactory.createEngine(
                        subtitlePreferences: context
                            .read<PlayerSubtitlePreferencesCubit>(),
                        decodingPreferences: context
                            .read<PlayerDecodingPreferencesCubit>(),
                      ),
                      progressRepository:
                          serviceLocator<WatchProgressRepository>(),
                      trackPreferencesRepository:
                          serviceLocator<PlayerTrackPreferencesRepository>(),
                      defaultTrackPreferences: _defaultTorrentTracks(
                        args.source.magnet,
                        context.read<AppSettingsCubit?>()?.state,
                      ),
                      skipTimesRepository:
                          serviceLocator<PlayerSkipTimesRepository>(),
                      mediaControls: serviceLocator<PlayerMediaControls>(),
                    );
                    if (serviceLocator.isRegistered<WindowsUpdateRestart>()) {
                      serviceLocator<WindowsUpdateRestart>().trackPlayer(cubit);
                    }
                    cubit.loadPlayback();
                    return cubit;
                  },
                ),
                // Marks what is watched in the account's list, if any.
                BlocProvider(
                  create: (context) => EpisodeMarkCubit(
                    markEpisode: serviceLocator<EpisodeMarker>(),
                    userId: accountIdOf(context.read<AuthCubit>().state),
                    animeId: args.source.animeId,
                    sessionGeneration: () =>
                        serviceLocator<ShikimoriSessionStore>().generation,
                  ),
                ),
                if (args.source.animeId.isNotEmpty)
                  BlocProvider(
                    create: (_) =>
                        EpisodeMetadataCubit(
                          animeId: args.source.animeId,
                          repository:
                              serviceLocator<EpisodeMetadataRepository>(),
                        )..load(
                          upToEpisode: maxAnimeEpisodeNumber(args.source.files),
                        ),
                  ),
              ],
              child: AccountListener(
                onChanged: (context, accountId) {
                  context.read<EpisodeMarkCubit>().accountChanged(accountId);
                },
                child: PlayerPage(
                  viewportFactory: viewportFactory,
                  screenMode: serviceLocator<PlayerScreenMode>(),
                  onChooseEpisode:
                      args.preferLocalRelease &&
                          args.source.magnet.trim().isNotEmpty
                      ? () {
                          if (choseEpisode ||
                              ModalRoute.isCurrentOf(context) == false) {
                            return;
                          }
                          choseEpisode = true;
                          final router = GoRouter.of(context);
                          final source = args.source;
                          if (router.canPop()) router.pop();
                          unawaited(
                            pushInActiveBranch(
                              router,
                              'torrent-stream-files',
                              extra: AnimePlayerSourceArgs(
                                animeId: source.animeId,
                                animeTitles: source.animeTitles,
                                sourceTitle: source.sourceTitle,
                                magnet: source.magnet,
                              ),
                            ),
                          );
                        }
                      : null,
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

GoRoute _userProfileRoute({required String path, required String name}) {
  return GoRoute(
    path: path,
    name: name,
    builder: (context, state) {
      final userId = state.pathParameters['id'] ?? '';
      // A deep link knows only the id.
      final friend = switch (state.extra) {
        final Friend friend when friend.id == userId => friend,
        _ => Friend(id: userId, nickname: '', avatarUrl: ''),
      };
      return BlocProvider(
        create: (_) =>
            UserListCubit(repository: serviceLocator<UserListRepository>())
              ..show(userId),
        child: UserProfilePage(
          friend: friend,
          onOpenAnime: (entry) => _openListed(context, entry),
        ),
      );
    },
  );
}

List<RouteBase> _detailRoutes({String namePrefix = ''}) {
  return [
    GoRoute(
      path: 'anime/:id',
      name: '${namePrefix}anime-details',
      builder: (context, state) {
        final animeId = state.pathParameters['id'] ?? '';
        // Optional: a deep link opens the page without a preview.
        final preview = switch (state.extra) {
          final AnimeDetailsPreview preview when preview.anime.id == animeId =>
            preview,
          _ => null,
        };

        return MultiBlocProvider(
          providers: [
            BlocProvider(
              create: (_) => AnimeDetailsCubit(
                animeId: animeId,
                repository: serviceLocator<AnimeDetailsRepository>(),
              )..loadAnime(),
            ),
            BlocProvider(
              create: (context) => UserRateCubit(
                animeId: animeId,
                repository: serviceLocator<UserRateRepository>(),
              )..accountChanged(accountIdOf(context.read<AuthCubit>().state)),
            ),
            BlocProvider(
              create: (_) => SimilarAnimeCubit(
                animeId: animeId,
                repository: serviceLocator<SimilarAnimeRepository>(),
              )..load(),
            ),
            BlocProvider(
              create: (_) => AnimeCharactersCubit(
                animeId: animeId,
                repository: serviceLocator<CharactersRepository>(),
              )..load(),
            ),
            BlocProvider(
              create: (context) => FriendRatesCubit(
                animeId: animeId,
                repository: serviceLocator<FriendsRepository>(),
              )..show(accountIdOf(context.read<AuthCubit>().state)),
            ),
          ],
          // The list follows the session: signing in or out elsewhere
          // shows or hides it here.
          child: AccountListener(
            onChanged: (context, accountId) {
              context.read<UserRateCubit>().accountChanged(accountId);
              context.read<FriendRatesCubit>().show(accountId);
              context.read<SimilarAnimeCubit>().load();
            },
            child: AnimeDetailsPage(
              preview: preview,
              desktopWatchHost: _desktopWatchHost(),
            ),
          ),
        );
      },
    ),
    GoRoute(
      path: 'anime/:id/download',
      name: '${namePrefix}anime-watch-sources',
      builder: (context, state) {
        final args = state.extra;
        if (args is! AnimeWatchSourcesArgs ||
            args.animeId.trim().isEmpty ||
            state.pathParameters['id']?.trim().isEmpty != false) {
          _reportInvalidRouteArgs(
            routeName: '${namePrefix}anime-watch-sources',
            extra: state.extra,
          );
          return const _InvalidRoutePage();
        }

        return MultiBlocProvider(
          providers: [
            BlocProvider(
              create: (_) => WatchSourcesCubit(
                animeId: args.animeId,
                animeTitles: args.animeTitles,
                searchTitles: args.searchTitles,
                repository: serviceLocator<WatchSourcesRepository>(),
              )..loadSources(),
            ),
            // Catalog ids are Shikimori's, which online releases name.
            BlocProvider(
              create: (_) => OnlineReleasesCubit(
                shikimoriId: args.animeId,
                titles: args.searchTitles,
                search: serviceLocator<OnlineReleasesSearch>(),
              )..load(),
            ),
            BlocProvider(
              create: (_) => WatchSourcesTabCubit(
                repository: serviceLocator<WatchSourcesTabRepository>(),
              ),
            ),
            BlocProvider(
              create: (_) => SavedTorrentsCubit(
                animeId: args.animeId,
                repository: serviceLocator<SavedTorrentsRepository>(),
              )..load(),
            ),
          ],
          child: WatchSourcesPage(
            args: args,
            downloadsRepository: serviceLocator<DownloadsRepository>(),
          ),
        );
      },
    ),
    GoRoute(
      path: 'anime/:id/characters',
      name: '${namePrefix}anime-characters',
      builder: (context, state) => BlocProvider(
        create: (_) => AnimeCharactersCubit(
          animeId: state.pathParameters['id'] ?? '',
          repository: serviceLocator<CharactersRepository>(),
        )..load(),
        // A link knows only the id.
        child: AnimeCharactersPage(
          animeTitles: switch (state.extra) {
            final AnimeTitles titles => titles,
            final String name => AnimeTitles(name: name),
            _ => null,
          },
        ),
      ),
    ),
    GoRoute(
      path: 'character/:id',
      name: '${namePrefix}character',
      builder: (context, state) {
        final characterId = state.pathParameters['id'] ?? '';
        return BlocProvider(
          create: (_) => CharacterCubit(
            characterId: characterId,
            repository: serviceLocator<CharactersRepository>(),
          )..load(),
          child: CharacterPage(
            preview: switch (state.extra) {
              final CharacterSummary preview when preview.id == characterId =>
                preview,
              _ => null,
            },
            onOpenAnime: (anime) => context.pushInCurrentBranch(
              'anime-details',
              pathParameters: {'id': anime.id},
              extra: AnimeDetailsPreview.fromSummary(anime),
            ),
          ),
        );
      },
    ),
    // The release link identifies an online source or a torrent, including
    // the user's saved torrents without a catalog title.
    GoRoute(
      path: 'torrent/watch',
      name: '${namePrefix}torrent-stream-files',
      builder: (context, state) {
        final args = state.extra;
        if (args is! AnimePlayerSourceArgs || args.magnet.trim().isEmpty) {
          _reportInvalidRouteArgs(
            routeName: '${namePrefix}torrent-stream-files',
            extra: state.extra,
          );
          return const _InvalidRoutePage();
        }

        final page = BlocProvider(
          create: (_) => PlayerSourceCubit(
            args: args,
            playerRepository: serviceLocator<PlayerRepository>(),
            downloadsRepository: serviceLocator<DownloadsRepository>(),
            qualityPreferences: serviceLocator<OnlineQualityPreferences>(),
          )..loadSource(),
          child: PlayerSourcePage(args: args),
        );
        // Episodes the list counts as watched, and optional episode
        // titles / filler flags, for a title's sources.
        if (args.animeId.isEmpty) return page;
        return MultiBlocProvider(
          providers: [
            BlocProvider(
              create: (context) => UserRateCubit(
                animeId: args.animeId,
                repository: serviceLocator<UserRateRepository>(),
              )..accountChanged(accountIdOf(context.read<AuthCubit>().state)),
            ),
            BlocProvider(
              create: (_) => EpisodeMetadataCubit(
                animeId: args.animeId,
                repository: serviceLocator<EpisodeMetadataRepository>(),
              )..load(),
            ),
          ],
          child: page,
        );
      },
    ),
  ];
}

PlayerTrackPreferences? _defaultTorrentTracks(
  String sourceLink,
  AppSettings? settings,
) {
  if (settings == null ||
      sourceLink.trim().isEmpty ||
      OnlineSourceLink.tryParse(sourceLink) != null) {
    return null;
  }
  final audio = switch (settings.defaultAudioLanguage) {
    DefaultAudioLanguage.auto => null,
    DefaultAudioLanguage.japanese => const PreferredTrack(language: 'ja'),
    DefaultAudioLanguage.russian => const PreferredTrack(language: 'ru'),
    DefaultAudioLanguage.english => const PreferredTrack(language: 'en'),
  };
  final subtitle = switch (settings.defaultSubtitleLanguage) {
    DefaultSubtitleLanguage.auto => null,
    DefaultSubtitleLanguage.russian => const PreferredTrack(language: 'ru'),
    DefaultSubtitleLanguage.english => const PreferredTrack(language: 'en'),
    DefaultSubtitleLanguage.off => const PreferredTrack.off(),
  };
  if (audio == null && subtitle == null) return null;
  return PlayerTrackPreferences(audio: audio, subtitle: subtitle);
}

AnimeDesktopWatchHost _desktopWatchHost() {
  return AnimeDesktopWatchHost(
    buildSourcesScope:
        (
          context, {
          required args,
          required active,
          required desktopSplit,
          required onOpenSource,
          required builder,
        }) {
          return MultiBlocProvider(
            key: ValueKey('inline_sources_${args.animeId}'),
            providers: [
              BlocProvider(
                create: (_) => WatchSourcesCubit(
                  animeId: args.animeId,
                  animeTitles: args.animeTitles,
                  searchTitles: args.searchTitles,
                  repository: serviceLocator<WatchSourcesRepository>(),
                )..loadSources(),
              ),
              BlocProvider(
                create: (_) => OnlineReleasesCubit(
                  shikimoriId: args.animeId,
                  titles: args.searchTitles,
                  search: serviceLocator<OnlineReleasesSearch>(),
                )..load(),
              ),
              BlocProvider(
                create: (_) => WatchSourcesTabCubit(
                  repository: serviceLocator<WatchSourcesTabRepository>(),
                ),
              ),
              BlocProvider(
                create: (_) => SavedTorrentsCubit(
                  animeId: args.animeId,
                  repository: serviceLocator<SavedTorrentsRepository>(),
                )..load(),
              ),
            ],
            child: WatchSourcesHost(
              args: args,
              downloadsRepository: serviceLocator<DownloadsRepository>(),
              active: active,
              desktopSplit: desktopSplit,
              onOpenSource: onOpenSource,
              builder: builder,
            ),
          );
        },
    buildEpisodesScope:
        (
          context, {
          required args,
          required scopeKey,
          required active,
          required desktopSplit,
          required backAction,
          required onBackStep,
          required builder,
        }) {
          return _ManagedEpisodesScope(
            args: args,
            scopeKey: scopeKey,
            active: active,
            desktopSplit: desktopSplit,
            backAction: backAction,
            onBackStep: onBackStep,
            builder: builder,
          );
        },
  );
}

/// Owns the inline desktop episode cubits in a stable tree slot so switching
/// releases or re-opening a source mid-dissolve recreates the cubits without
/// reparenting `AnimeDetailsPage`'s shell `GlobalKey`.
class _ManagedEpisodesScope extends StatefulWidget {
  const _ManagedEpisodesScope({
    required this.args,
    required this.scopeKey,
    required this.active,
    required this.desktopSplit,
    required this.backAction,
    required this.onBackStep,
    required this.builder,
  });

  final AnimePlayerSourceArgs args;
  final Object scopeKey;
  final bool active;
  final bool desktopSplit;
  final Widget backAction;
  final VoidCallback onBackStep;
  final Widget Function(
    BuildContext context, {
    required PreferredSizeWidget appBar,
    required Widget railDetails,
    required Widget pane,
    required VoidCallback onEscape,
  })
  builder;

  @override
  State<_ManagedEpisodesScope> createState() => _ManagedEpisodesScopeState();
}

class _ManagedEpisodesScopeState extends State<_ManagedEpisodesScope> {
  late PlayerSourceCubit _sourceCubit;
  EpisodeMetadataCubit? _metadataCubit;

  PlayerSourceCubit _createSourceCubit(AnimePlayerSourceArgs args) =>
      PlayerSourceCubit(
        args: args,
        playerRepository: serviceLocator<PlayerRepository>(),
        downloadsRepository: serviceLocator<DownloadsRepository>(),
        qualityPreferences: serviceLocator<OnlineQualityPreferences>(),
      )..loadSource();

  EpisodeMetadataCubit? _createMetadataCubit(String animeId) => animeId.isEmpty
      ? null
      : (EpisodeMetadataCubit(
          animeId: animeId,
          repository: serviceLocator<EpisodeMetadataRepository>(),
        )..load());

  @override
  void initState() {
    super.initState();
    _sourceCubit = _createSourceCubit(widget.args);
    _metadataCubit = _createMetadataCubit(widget.args.animeId);
  }

  @override
  void didUpdateWidget(covariant _ManagedEpisodesScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scopeKey != widget.scopeKey ||
        oldWidget.args.magnet != widget.args.magnet) {
      final oldSource = _sourceCubit;
      _sourceCubit = _createSourceCubit(widget.args);
      unawaited(oldSource.close());
    }
    if (oldWidget.args.animeId != widget.args.animeId) {
      final oldMetadata = _metadataCubit;
      _metadataCubit = _createMetadataCubit(widget.args.animeId);
      if (oldMetadata != null) unawaited(oldMetadata.close());
    }
  }

  @override
  void dispose() {
    unawaited(_sourceCubit.close());
    final metadata = _metadataCubit;
    if (metadata != null) unawaited(metadata.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final metadata = _metadataCubit;
    return MultiBlocProvider(
      providers: [
        BlocProvider<PlayerSourceCubit>.value(value: _sourceCubit),
        if (metadata != null)
          BlocProvider<EpisodeMetadataCubit>.value(value: metadata),
      ],
      child: PlayerSourceHost(
        args: widget.args,
        active: widget.active,
        embeddedDesktop: widget.desktopSplit,
        backAction: widget.backAction,
        onBackStep: widget.onBackStep,
        builder:
            (
              context, {
              required appBar,
              required railDetails,
              required pane,
              required canCancelSelection,
              required cancelSelection,
              required selectAll,
              required onEscape,
            }) => widget.builder(
              context,
              appBar: appBar,
              railDetails: railDetails,
              pane: pane,
              onEscape: onEscape,
            ),
      ),
    );
  }
}

void _reportInvalidRouteArgs({
  required String routeName,
  required Object? extra,
}) {
  developer.log(
    'Route $routeName received invalid navigation data: $extra',
    name: 'iris.app_router',
  );
}

class _InvalidRoutePage extends StatelessWidget {
  const _InvalidRoutePage();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final materialL10n = MaterialLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l10n.invalidRouteArgumentsMessage,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () {
                  if (Navigator.of(context).canPop()) {
                    Navigator.of(context).pop();
                    return;
                  }
                  context.goNamed('anime-list');
                },
                child: Text(materialL10n.backButtonTooltip),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
