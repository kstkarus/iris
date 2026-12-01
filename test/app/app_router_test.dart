import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:iris/app/di/service_locator.dart';
import 'package:iris/app/router/app_router.dart';
import 'package:iris/entities/friend/domain/friend.dart';
import 'package:iris/entities/watch_progress/domain/watch_progress.dart';
import 'package:iris/features/auth/domain/repositories/auth_repository.dart';
import 'package:iris/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:iris/features/downloads/data/repositories/mock_downloads_repository.dart';
import 'package:iris/features/downloads/domain/entities/downloadable_file.dart';
import 'package:iris/features/downloads/domain/entities/prepared_download_source.dart';
import 'package:iris/features/downloads/domain/repositories/downloads_repository.dart';
import 'package:iris/features/player/presentation/models/anime_player_args.dart';
import 'package:iris/features/player/presentation/pages/player_source_page.dart';

import '../helpers/test_app.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await configureDependencies(useMocks: true, reset: true);
  });

  tearDown(() async {
    await serviceLocator.reset();
  });

  for (final route in ['player', 'torrent-stream-files']) {
    testWidgets('$route shows an error for invalid navigation arguments', (
      tester,
    ) async {
      final router = AppRouter.createRouter();
      addTearDown(router.dispose);

      await tester.pumpWidget(_app(router));
      await tester.pumpAndSettle();

      router.goNamed(route, extra: 'bad');
      await tester.pumpAndSettle();

      expect(find.text('Couldn’t open this screen.'), findsOneWidget);
    });
  }

  testWidgets('a friend opens on their own page', (tester) async {
    final router = AppRouter.createRouter();
    addTearDown(router.dispose);

    await tester.pumpWidget(_app(router));
    await tester.pumpAndSettle();

    router.pushNamed(
      'user-profile',
      pathParameters: {'id': '9001'},
      extra: const Friend(id: '9001', nickname: 'mock_friend', avatarUrl: ''),
    );
    await tester.pumpAndSettle();

    expect(router.state.uri.path, '/user/9001');
    expect(find.text('mock_friend'), findsOneWidget);
    expect(find.text('Nothing in “Watching”'), findsOneWidget);
  });

  testWidgets(
    'a downloaded title opens anime details and returns to Downloads',
    (tester) async {
      final repository =
          serviceLocator<DownloadsRepository>() as MockDownloadsRepository;
      await repository.enqueueDownload(
        source: const PreparedDownloadSource(sourceToken: 'mock', files: []),
        file: const DownloadableFile(
          index: 0,
          name: 'Episode 01.mkv',
          relativePath: 'Episode 01.mkv',
          size: 1,
        ),
        animeId: '5114',
        animeTitle: 'Fullmetal Alchemist: Brotherhood',
        sourceTitle: 'Downloaded batch',
      );
      final router = AppRouter.createRouter();
      addTearDown(router.dispose);

      await tester.pumpWidget(_app(router));
      await tester.pumpAndSettle();
      router.goNamed('downloads');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('download_title_anime:5114')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('download_title_menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('download_title_open_anime')));
      await tester.pumpAndSettle();

      expect(router.state.uri.path, '/downloads/anime/5114');
      expect(find.text('Fullmetal Alchemist: Brotherhood'), findsOneWidget);

      router.pop();
      await tester.pumpAndSettle();

      expect(router.state.uri.path, startsWith('/downloads'));
      expect(find.text('Episode 01'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Download more opens the same release in selection mode', (
    tester,
  ) async {
    final repository = serviceLocator<DownloadsRepository>();
    const magnet =
        'magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567';
    final source = await repository.prepareSource(magnet: magnet);
    await repository.enqueueDownload(
      source: source,
      file: source.files.first,
      animeId: '5114',
      animeTitle: 'Fullmetal Alchemist: Brotherhood',
      sourceTitle: 'Downloaded batch',
    );
    await repository.disposePreparedSource(sourceToken: source.sourceToken);

    final router = AppRouter.createRouter();
    addTearDown(router.dispose);
    await tester.pumpWidget(_app(router));
    router.goNamed('downloads');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('download_title_anime:5114')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('download_title_menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('download_title_download_more')));
    await tester.pumpAndSettle();

    final page = tester.widget<PlayerSourcePage>(find.byType(PlayerSourcePage));
    expect(page.args.magnet, magnet);
    expect(page.args.initialDownloadMode, isTrue);
    expect(find.text('Download files'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('player_episode_1')));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
  });

  for (final branch in [
    (route: 'anime-list', expectedPrefix: '/torrent/watch', homePath: '/'),
    (
      route: 'downloads',
      expectedPrefix: '/downloads/torrent/watch',
      homePath: '/downloads',
    ),
    (
      route: 'profile',
      expectedPrefix: '/profile/torrent/watch',
      homePath: '/profile',
    ),
  ]) {
    testWidgets(
      'direct-resume Choose episode opens release picker in ${branch.route} branch and guards double-tap',
      (tester) async {
        const magnet =
            'magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567';
        final router = AppRouter.createRouter();
        addTearDown(router.dispose);
        await tester.pumpWidget(_app(router));
        await tester.pumpAndSettle();
        if (branch.route != 'anime-list') {
          router.goNamed(branch.route);
          await tester.pumpAndSettle();
        }

        // Request an episode index missing from the mock release -> episodeNotFound.
        router.pushNamed(
          'player',
          extra: AnimePlayerArgs.resume(
            WatchProgress(
              torrentKey: '0123456789abcdef0123456789abcdef01234567',
              fileIndex: 999,
              fileName: 'Episode 999.mkv',
              magnet: magnet,
              sourceTitle: 'Mock release',
              position: const Duration(minutes: 5),
              duration: const Duration(minutes: 24),
              updatedAt: DateTime.utc(2026),
              animeId: '5114',
              animeTitle: 'Fullmetal Alchemist: Brotherhood',
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Episode not found in this release.'), findsOneWidget);
        final choose = find.text('Choose episode');
        expect(choose, findsOneWidget);

        // Rapid double-tap on Choose episode must pop /player only once.
        await tester.tap(choose);
        await tester.tap(choose, warnIfMissed: false);
        await tester.pumpAndSettle();

        expect(find.byType(PlayerSourcePage), findsOneWidget);
        expect(router.state.uri.path, branch.expectedPrefix);
        expect(tester.takeException(), isNull);

        router.pop();
        await tester.pumpAndSettle();
        expect(router.state.uri.path, branch.homePath);
      },
    );
  }
}

/// The router under the session every page can read, as in the app.
Widget _app(GoRouter router) => BlocProvider(
  create: (_) =>
      AuthCubit(repository: serviceLocator<AuthRepository>())..restore(),
  child: testRouterApp(router),
);
