import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'package:iris/app/app.dart';
import 'package:iris/app/bootstrap/episode_sync_lifecycle.dart';
import 'package:iris/app/di/service_locator.dart';
import 'package:iris/entities/user_rate/domain/user_rate_repository.dart';
import 'package:iris/entities/user_rate/domain/episode_watch_sync.dart';
import 'package:iris/entities/user_rate/presentation/user_rate_book_cubit.dart';
import 'package:iris/entities/watch_progress/domain/watch_progress_repository.dart';
import 'package:iris/entities/watch_progress/presentation/watch_progress_cubit.dart';
import 'package:iris/features/app_update/domain/repositories/app_update_repository.dart';
import 'package:iris/features/app_update/domain/repositories/app_update_download_repository.dart';
import 'package:iris/features/app_update/presentation/cubit/app_update_cubit.dart';
import 'package:iris/features/auth/domain/repositories/auth_repository.dart';
import 'package:iris/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:iris/features/auth/presentation/widgets/account_listener.dart';
import 'package:iris/features/downloads/domain/repositories/downloads_repository.dart';
import 'package:iris/features/online_sources/domain/repositories/animejoy_account_repository.dart';
import 'package:iris/features/settings/domain/entities/app_settings.dart';
import 'package:iris/features/settings/domain/repositories/app_settings_repository.dart';
import 'package:iris/features/settings/presentation/cubit/animejoy_account_cubit.dart';
import 'package:iris/features/settings/presentation/cubit/app_settings_cubit.dart';
import 'package:iris/shared/logging/app_log.dart';
import 'package:iris/shared/utils/playback_runtime_initializer.dart';

Future<Widget> createApp({bool useMocks = false, Locale? locale}) async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!useMocks) {
    unawaited(_recordInstalledVersion());
    // Without a torrent engine the catalog, the lists and online sources
    // still work; torrents fail where they are played or downloaded.
    try {
      await PlaybackRuntimeInitializer.ensureInitialized();
    } on Object catch (error, stackTrace) {
      appLog.log(
        'Playback runtime failed to start.',
        name: 'iris.player.runtime',
        error: error,
        stackTrace: stackTrace,
        level: 'ERROR',
      );
    }
  }
  await configureDependencies(useMocks: useMocks, reset: useMocks);

  // Watch history feeds several screens (catalog, anime page, file picker,
  // saved torrents), the Shikimori session and the list entries seen most
  // of them too, so they live above the router.
  return MultiBlocProvider(
    providers: [
      BlocProvider(
        create: (_) => WatchProgressCubit(
          repository: serviceLocator<WatchProgressRepository>(),
        )..load(),
      ),
      BlocProvider(
        create: (_) =>
            AuthCubit(repository: serviceLocator<AuthRepository>())..restore(),
      ),
      BlocProvider(
        create: (_) =>
            UserRateBookCubit(repository: serviceLocator<UserRateRepository>()),
      ),
      BlocProvider(
        create: (_) => AppSettingsCubit(
          repository: serviceLocator<AppSettingsRepository>(),
        ),
      ),
      BlocProvider(
        create: (_) => AnimejoyAccountCubit(
          repository: serviceLocator<AnimejoyAccountRepository>(),
        ),
      ),
      // Once a launch: friends get new builds from the releases page.
      BlocProvider(
        create: (_) => AppUpdateCubit(
          repository: serviceLocator<AppUpdateRepository>(),
          downloads: serviceLocator.isRegistered<AppUpdateDownloadRepository>()
              ? serviceLocator<AppUpdateDownloadRepository>()
              : null,
        )..check(),
      ),
    ],
    child: AccountListener(
      onChanged: (context, _) => context.read<UserRateBookCubit>().clear(),
      child: EpisodeSyncLifecycle(
        sync: serviceLocator<EpisodeWatchSync>(),
        child: BlocBuilder<AppSettingsCubit, AppSettings>(
          buildWhen: (previous, current) =>
              previous.themeMode != current.themeMode ||
              previous.locale != current.locale,
          builder: (context, settings) => IrisApp(
            router: serviceLocator<GoRouter>(),
            downloadsRepository: serviceLocator<DownloadsRepository>(),
            themeMode: switch (settings.themeMode) {
              AppThemePreference.system => ThemeMode.system,
              AppThemePreference.light => ThemeMode.light,
              AppThemePreference.dark => ThemeMode.dark,
            },
            locale:
                locale ??
                switch (settings.locale) {
                  AppLocalePreference.system => null,
                  AppLocalePreference.russian => const Locale('ru'),
                  AppLocalePreference.english => const Locale('en'),
                },
          ),
        ),
      ),
    ),
  );
}

Future<void> _recordInstalledVersion() async {
  try {
    final info = await PackageInfo.fromPlatform();
    appLog.appVersion = info.buildNumber.isEmpty
        ? info.version
        : '${info.version}+${info.buildNumber}';
  } on Object {
    // Diagnostic metadata only.
  }
}
