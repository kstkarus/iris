import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:iris/app/theme/app_theme.dart';
import 'package:iris/features/downloads/data/repositories/mock_downloads_repository.dart';
import 'package:iris/features/downloads/domain/entities/download_failure.dart';
import 'package:iris/features/downloads/domain/entities/download_item.dart';
import 'package:iris/features/downloads/domain/entities/download_title.dart';
import 'package:iris/features/downloads/domain/entities/download_status.dart';
import 'package:iris/features/downloads/domain/entities/downloadable_file.dart';
import 'package:iris/features/downloads/domain/entities/prepared_download_source.dart';
import 'package:iris/features/downloads/presentation/cubit/download_manager_cubit.dart';
import 'package:iris/features/downloads/presentation/pages/download_manager_page.dart';
import 'package:iris/features/downloads/presentation/pages/download_queue_page.dart';
import 'package:iris/features/downloads/domain/entities/download_queue_order.dart';
import 'package:iris/features/downloads/presentation/pages/download_title_page.dart';
import 'package:iris/features/downloads/presentation/widgets/download_title_widgets.dart';
import 'package:iris/entities/watch_progress/domain/watch_progress.dart';
import 'package:iris/entities/watch_progress/presentation/watch_progress_cubit.dart';
import 'package:iris/shared/online/online_source_link.dart';
import 'package:iris/shared/widgets/dither_switcher.dart';
import 'package:iris/shared/widgets/focusable_list_row.dart';

import '../../../../helpers/test_app.dart';
import '../../../../helpers/test_window.dart';
import '../../../../helpers/fake_watch_progress_repository.dart';

void main() {
  testWidgets('the queue shows active first and supports priority, pause and '
      'confirmed deletion', (tester) async {
    setTestWindowSize(tester, const Size(390, 844));
    final items = [
      for (var index = 0; index < 3; index++)
        _libraryDownload(
          id: 'queue-$index',
          animeId: '$index',
          animeTitle: 'Anime $index',
          fileName: 'episode-01.mkv',
          status: index == 1
              ? DownloadStatus.downloading
              : DownloadStatus.queued,
          createdAt: DateTime(2026),
        ),
    ];
    final repository = _QueueDownloadsRepository(items);
    final cubit = DownloadManagerCubit(repository: repository)..load();
    await _pumpApp(
      tester,
      BlocProvider(
        create: (_) => cubit,
        child: DownloadQueuePage(onOpenTitle: (_) {}),
      ),
    );
    expect(cubit.state.queue.map((item) => item.id), [
      'queue-1',
      'queue-0',
      'queue-2',
    ]);
    final sheet = find.byKey(const Key('download_queue_page'));
    expect(sheet, findsOneWidget);
    expect(
      tester
          .getTopLeft(
            find.descendant(
              of: sheet,
              matching: find.byKey(const ValueKey('queue-1')),
            ),
          )
          .dy,
      lessThan(
        tester
            .getTopLeft(
              find.descendant(
                of: sheet,
                matching: find.byKey(const ValueKey('queue-0')),
              ),
            )
            .dy,
      ),
    );

    await tester.tap(find.byKey(const ValueKey('queue_menu_queue-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('queue_next_queue-2')));
    await tester.pumpAndSettle();
    expect(repository.prioritized, ['queue-2']);
    expect(cubit.state.queue.map((item) => item.id), [
      'queue-1',
      'queue-2',
      'queue-0',
    ]);

    await tester.tap(find.byKey(const ValueKey('queue_pause_queue-1')));
    await tester.pumpAndSettle();
    expect(cubit.state.queue.map((item) => item.id), ['queue-2', 'queue-0']);
    expect(repository.paused, ['queue-1']);

    await tester.tap(find.byKey(const ValueKey('queue_menu_queue-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('queue_delete_queue-0')));
    await tester.pumpAndSettle();
    expect(repository.deleted, isEmpty);
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(repository.deleted, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('download more keeps the chosen release on phone and desktop', (
    tester,
  ) async {
    final first = _libraryDownload(
      id: 'release-a',
      animeId: '52991',
      animeTitle: 'Frieren',
      fileName: 'episode-01.mkv',
      status: DownloadStatus.completed,
      createdAt: DateTime(2026),
    );
    final second = first.copyWith(
      id: 'release-b',
      sourceTitle: 'Another dub',
      magnet: 'online:anilibria/9542?anime=52991',
    );
    final title = DownloadTitle(downloadTitleKey(first), [first, second]);
    for (final platform in [TargetPlatform.android, TargetPlatform.windows]) {
      await _withTargetPlatform(platform, () async {
        setTestWindowSize(
          tester,
          platform == TargetPlatform.windows
              ? const Size(1440, 900)
              : const Size(390, 844),
        );
        DownloadItem? chosen;
        final repository = _ScriptedDownloadsRepository([first, second]);
        await _pumpApp(
          tester,
          BlocProvider(
            create: (_) => DownloadManagerCubit(repository: repository)..load(),
            child: platform == TargetPlatform.windows
                ? DownloadManagerPage(
                    onWatch: (_) {},
                    onBrowseCatalog: () {},
                    onOpenTitle: (_) {},
                    onDownloadMore: (item) => chosen = item,
                  )
                : DownloadTitlePage(
                    title: title,
                    onWatch: (_) {},
                    onDownloadMore: (item) => chosen = item,
                  ),
          ),
        );
        expect(find.text('Download more'), findsNWidgets(2));
        await tester.tap(find.byKey(const Key('download_title_menu')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('download_title_download_more')),
          findsNothing,
        );
        tester
            .widget<MenuAnchor>(
              find.descendant(
                of: find.byKey(const Key('download_title_menu')),
                matching: find.byType(MenuAnchor),
              ),
            )
            .controller!
            .close();
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('download_more_online:anilibria/9542')),
        );
        expect(chosen, same(second));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  });

  testWidgets('one release puts download more only in the title menu, even '
      'with one file and no linked anime', (tester) async {
    final first = _libraryDownload(
      id: 'single-source-1',
      animeId: '',
      animeTitle: 'Frieren',
      fileName: 'episode-01.mkv',
      status: DownloadStatus.completed,
      createdAt: DateTime(2026),
    );
    for (final platform in [TargetPlatform.android, TargetPlatform.windows]) {
      await _withTargetPlatform(platform, () async {
        setTestWindowSize(
          tester,
          platform == TargetPlatform.windows
              ? const Size(1440, 900)
              : const Size(390, 844),
        );
        for (final count in [1, 2]) {
          final items = [
            first,
            if (count == 2)
              first.copyWith(
                id: 'single-source-2',
                fileName: 'episode-02.mkv',
                fileIndex: 1,
              ),
          ];
          final title = DownloadTitle(downloadTitleKey(first), items);
          final repository = _ScriptedDownloadsRepository(items);
          DownloadItem? chosen;
          await _pumpApp(
            tester,
            BlocProvider(
              create: (_) =>
                  DownloadManagerCubit(repository: repository)..load(),
              child: platform == TargetPlatform.windows
                  ? DownloadManagerPage(
                      onWatch: (_) {},
                      onBrowseCatalog: () {},
                      onOpenTitle: (_) {},
                      onDownloadMore: (item) => chosen = item,
                    )
                  : DownloadTitlePage(
                      title: title,
                      onWatch: (_) {},
                      onDownloadMore: (item) => chosen = item,
                    ),
            ),
          );
          await tester.tap(find.byKey(const Key('download_title_menu')));
          await tester.pumpAndSettle();
          await tester.tap(
            find.byKey(const Key('download_title_download_more')),
          );
          await tester.pumpAndSettle();
          expect(chosen, same(first));
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
        }
      });
    }
  });

  for (final entry in TestWindowSizes.all.entries) {
    testWidgets('empty library leads to the catalog on ${entry.key}', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      try {
        setTestWindowSize(tester, entry.value);
        var browsed = 0;

        await _pumpApp(
          tester,
          BlocProvider(
            create: (_) =>
                DownloadManagerCubit(repository: MockDownloadsRepository())
                  ..load(),
            child: DownloadManagerPage(
              onOpenTitle: (_) {},
              onWatch: (_) {},
              onBrowseCatalog: () => browsed++,
            ),
          ),
        );

        expect(
          tester
              .getSemantics(find.text('No downloads yet'))
              .flagsCollection
              .isHeader,
          isTrue,
        );
        await tester.tap(find.text('Browse the catalog'));
        expect(browsed, 1);
        expect(tester.takeException(), isNull);
      } finally {
        semantics.dispose();
      }
    });
  }

  testWidgets('the library opens one title containing all its episodes', (
    tester,
  ) async {
    await _withTargetPlatform(TargetPlatform.android, () async {
      final repository = await _repositoryWithDownloads(count: 3);
      DownloadTitle? opened;
      await _pumpApp(
        tester,
        BlocProvider(
          create: (_) => DownloadManagerCubit(repository: repository)..load(),
          child: DownloadManagerPage(
            onWatch: (_) {},
            onBrowseCatalog: () {},
            onOpenTitle: (title) => opened = title,
          ),
        ),
      );
      expect(
        find.text('Fullmetal Alchemist: Brotherhood'),
        findsAtLeastNWidgets(1),
      );
      await tester.tap(find.byKey(const ValueKey('download_title_anime:5114')));
      expect(opened?.items, hasLength(3));
    });
  });

  testWidgets('gallery announces download activity for a title', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      await _withTargetPlatform(TargetPlatform.android, () async {
        setTestWindowSize(tester, const Size(390, 844));
        final active = _libraryDownload(
          id: 'long-1',
          animeId: 'long',
          animeTitle: 'A Very Long Anime Title That Wraps Across Two Lines',
          fileName: 'Long - 01.mkv',
          status: DownloadStatus.downloading,
          createdAt: DateTime(2026, 10, 9),
        );
        final failed = active.copyWith(
          id: 'long-2',
          fileName: 'Long - 02.mkv',
          status: DownloadStatus.failed,
        );
        await _pumpApp(
          tester,
          BlocProvider(
            create: (_) => DownloadManagerCubit(
              repository: _ScriptedDownloadsRepository([active, failed]),
            )..load(),
            child: DownloadManagerPage(
              onOpenTitle: (_) {},
              onWatch: (_) {},
              onBrowseCatalog: () {},
            ),
          ),
        );

        final data = tester
            .getSemantics(
              find.byKey(const ValueKey('download_title_anime:long')),
            )
            .getSemanticsData();
        expect(data.label, contains(active.animeTitle));
        expect(data.label, contains('0 of 2 episodes'));
        expect(data.label, contains('Downloading: 1 · Failed: 1'));
        expect(data.flagsCollection.isButton, isTrue);
        expect(data.hasAction(SemanticsAction.tap), isTrue);
      });
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('Windows keeps its selected title by key across list changes', (
    tester,
  ) async {
    await _withTargetPlatform(TargetPlatform.windows, () async {
      setTestWindowSize(tester, const Size(1440, 1000));
      final alpha = _libraryDownload(
        id: 'alpha-1',
        animeId: 'alpha',
        animeTitle: 'Alpha',
        fileName: 'Alpha - 01.mkv',
        status: DownloadStatus.completed,
        createdAt: DateTime(2026, 10, 10),
      ).copyWith(posterUrl: '');
      final beta = _libraryDownload(
        id: 'beta-1',
        animeId: 'beta',
        animeTitle: 'Beta',
        fileName: 'Beta - 01.mkv',
        status: DownloadStatus.paused,
        createdAt: DateTime(2026, 10, 9),
      );
      final repository = _ScriptedDownloadsRepository([alpha, beta]);
      await _pumpApp(
        tester,
        BlocProvider(
          create: (_) => DownloadManagerCubit(repository: repository)..load(),
          child: DownloadManagerPage(
            onOpenTitle: (_) {},
            onWatch: (_) {},
            onBrowseCatalog: () {},
          ),
        ),
      );

      final alphaKey = const ValueKey('download_title_anime:alpha');
      final betaKey = const ValueKey('download_title_anime:beta');
      await tester.tap(find.byKey(alphaKey));
      await tester.pumpAndSettle();
      expect(find.byType(DownloadTitleIdentity), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(DownloadTitleIdentity),
          matching: find.text('Alpha'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(DownloadPosterOption),
          matching: find.text('Alpha'),
        ),
        findsOneWidget,
      );
      expect(find.byType(DownloadPosterOption), findsNWidgets(2));
      expect(
        find.byKey(const ValueKey('download_episodes_list_anime:alpha')),
        findsOneWidget,
      );
      expect(
        tester
            .getSemantics(find.byKey(alphaKey))
            .getSemanticsData()
            .flagsCollection
            .isSelected,
        Tristate.isTrue,
      );

      // Beta becomes active and moves ahead of Alpha in the library ordering.
      repository.push([
        alpha,
        beta.copyWith(status: DownloadStatus.downloading),
      ]);
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(DownloadTitleIdentity),
          matching: find.text('Alpha'),
        ),
        findsOneWidget,
      );
      expect(
        tester
            .getSemantics(find.byKey(alphaKey))
            .getSemanticsData()
            .flagsCollection
            .isSelected,
        Tristate.isTrue,
      );
      expect(
        tester
            .getSemantics(find.byKey(betaKey))
            .getSemanticsData()
            .flagsCollection
            .isSelected,
        Tristate.isFalse,
      );

      repository.push([
        alpha.copyWith(downloadedBytes: 1),
        beta.copyWith(status: DownloadStatus.downloading),
      ]);
      await tester.pumpAndSettle();
      repository.push([alpha.copyWith(downloadedBytes: 1)]);
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(DownloadTitleIdentity),
          matching: find.text('Alpha'),
        ),
        findsOneWidget,
      );
      expect(find.byType(DownloadTitleIdentity), findsOneWidget);
    });
  });

  testWidgets('Windows poster and episode lists scroll independently', (
    tester,
  ) async {
    await _withTargetPlatform(TargetPlatform.windows, () async {
      setTestWindowSize(tester, const Size(1440, 700));
      final items = <DownloadItem>[];
      for (var title = 0; title < 12; title++) {
        final animeId = 'show-$title';
        final titleName = 'Show $title';
        final date = DateTime(2026, 10, 1, title);
        if (title == 11) {
          for (var episode = 1; episode <= 12; episode++) {
            final fileName =
                '$titleName - ${episode.toString().padLeft(2, '0')}.mkv';
            items.add(
              _libraryDownload(
                id: '$animeId-$episode',
                animeId: animeId,
                animeTitle: titleName,
                fileName: fileName,
                status: DownloadStatus.completed,
                createdAt: date,
              ).copyWith(fileIndex: episode - 1),
            );
          }
        } else {
          items.add(
            _libraryDownload(
              id: '$animeId-1',
              animeId: animeId,
              animeTitle: titleName,
              fileName: '$titleName - 01.mkv',
              status: DownloadStatus.completed,
              createdAt: date,
            ),
          );
        }
      }
      await _pumpApp(
        tester,
        BlocProvider(
          create: (_) => DownloadManagerCubit(
            repository: _ScriptedDownloadsRepository(items),
          )..load(),
          child: DownloadManagerPage(
            onOpenTitle: (_) {},
            onWatch: (_) {},
            onBrowseCatalog: () {},
          ),
        ),
      );
      await tester.tap(
        find.byKey(const ValueKey('download_title_anime:show-11')),
      );
      await tester.pumpAndSettle();

      final posterScroll = find.descendant(
        of: find.byKey(const Key('download_poster_list')),
        matching: find.byType(Scrollable),
      );
      final episodeScroll = find.descendant(
        of: find.byKey(const ValueKey('download_episodes_list_anime:show-11')),
        matching: find.byType(Scrollable),
      );
      expect(posterScroll, findsOneWidget);
      expect(episodeScroll, findsOneWidget);
      final posterPosition = tester
          .state<ScrollableState>(posterScroll)
          .position;
      final episodePosition = tester
          .state<ScrollableState>(episodeScroll)
          .position;

      await tester.drag(episodeScroll, const Offset(0, -420));
      await tester.pumpAndSettle();
      final episodeOffset = episodePosition.pixels;
      expect(episodeOffset, greaterThan(0));
      await tester.drag(posterScroll, const Offset(0, -420));
      await tester.pumpAndSettle();
      expect(posterPosition.pixels, greaterThan(0));
      expect(episodePosition.pixels, episodeOffset);
    });
  });

  testWidgets('phone title header collapses, stays pinned, and restores', (
    tester,
  ) async {
    await _withTargetPlatform(TargetPlatform.android, () async {
      setTestWindowSize(tester, const Size(390, 844));
      final items = [
        for (var episode = 1; episode <= 20; episode++)
          _libraryDownload(
            id: 'header-$episode',
            animeId: 'header',
            animeTitle: 'A title with a long identity',
            fileName: 'Episode $episode.mkv',
            status: DownloadStatus.completed,
            createdAt: DateTime(2026, 10, 1, episode),
          ),
      ];
      final title = downloadTitles(items).single;
      await _pumpApp(
        tester,
        BlocProvider(
          create: (_) => DownloadManagerCubit(
            repository: _ScriptedDownloadsRepository(items),
          )..load(),
          child: DownloadTitlePage(title: title, onWatch: (_) {}),
        ),
      );

      const listKey = ValueKey('download_episodes_list_anime:header');
      const expandedKey = Key('download_header_expanded_identity');
      const compactKey = Key('download_header_compact_identity');
      final headerSwitcher = find.descendant(
        of: find.byKey(const Key('download_header_bar')),
        matching: find.byType(DitherSwitcher),
      );
      final initialSwitcher = tester.element(headerSwitcher.first);
      expect(find.byKey(expandedKey), findsOneWidget);
      expect(find.byKey(compactKey), findsNothing);
      final scrollable = find.descendant(
        of: find.byKey(listKey),
        matching: find.byType(Scrollable),
      );
      for (var step = 0; step < 5; step++) {
        await tester.drag(scrollable, const Offset(0, -500));
        await tester.pumpAndSettle();
      }

      expect(find.byKey(expandedKey), findsNothing);
      expect(find.byKey(compactKey), findsOneWidget);
      expect(tester.element(headerSwitcher.first), same(initialSwitcher));
      for (var step = 0; step < 2; step++) {
        await tester.drag(scrollable, const Offset(0, -500));
        await tester.pumpAndSettle();
      }
      expect(find.byKey(compactKey), findsOneWidget);

      await tester.fling(scrollable, const Offset(0, 1400), 4000);
      await tester.pumpAndSettle();
      expect(find.byKey(compactKey), findsNothing);
      expect(find.byKey(expandedKey), findsOneWidget);
      expect(tester.element(headerSwitcher.first), same(initialSwitcher));
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('desktop title header stays fixed in height while scrolling', (
    tester,
  ) async {
    setTestWindowSize(tester, TestWindowSizes.desktop);
    final items = [
      for (var index = 1; index <= 24; index++)
        _libraryDownload(
          id: 'desk-$index',
          animeId: 'desk-header',
          animeTitle: 'Desktop Header Anime',
          fileName: 'Episode ${index.toString().padLeft(2, '0')}.mkv',
          status: DownloadStatus.completed,
          createdAt: DateTime(2026, 10, index),
        ),
    ];

    await _pumpApp(
      tester,
      BlocProvider(
        create: (_) => DownloadManagerCubit(
          repository: _ScriptedDownloadsRepository(items),
        )..load(),
        child: DownloadManagerPage(
          onWatch: (_) {},
          onOpenTitle: (_) {},
          onBrowseCatalog: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    final bar = find.byKey(const Key('download_header_bar'));
    final initialHeight = tester.getSize(bar).height;
    expect(
      find.byKey(const Key('download_header_expanded_identity')),
      findsOneWidget,
    );

    final scrollable = find.descendant(
      of: find.byKey(
        const ValueKey('download_episodes_list_anime:desk-header'),
      ),
      matching: find.byType(Scrollable),
    );
    await tester.drag(scrollable, const Offset(0, -400));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const Key('download_header_expanded_identity')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('download_header_compact_identity')),
      findsNothing,
    );
    expect(tester.getSize(bar).height, initialHeight);
    expect(tester.takeException(), isNull);
  });

  test('downloadTitleProgress reflects the whole anime across torrent and '
      'unsized online queues', () {
    final onlineQueue = downloadTitles([
      _libraryDownload(
        id: 'on-1',
        animeId: 'online',
        animeTitle: 'Death Note',
        fileName: 'Episode 01',
        status: DownloadStatus.downloading,
        downloadedBytes: 64,
        totalBytes: 100,
        createdAt: DateTime(2026, 10, 1),
      ),
      for (var i = 2; i <= 4; i++)
        _libraryDownload(
          id: 'on-$i',
          animeId: 'online',
          animeTitle: 'Death Note',
          fileName: 'Episode 0$i',
          status: DownloadStatus.queued,
          downloadedBytes: 0,
          totalBytes: 0,
          createdAt: DateTime(2026, 10, i),
        ),
    ]).single;
    expect(downloadTitleProgress(onlineQueue), closeTo(0.16, 0.001));

    final torrentQueue = downloadTitles([
      _libraryDownload(
        id: 'tor-1',
        animeId: 'torrent',
        animeTitle: 'Frieren',
        fileName: '01.mkv',
        status: DownloadStatus.completed,
        downloadedBytes: 500,
        totalBytes: 500,
        createdAt: DateTime(2026, 10, 1),
      ),
      _libraryDownload(
        id: 'tor-2',
        animeId: 'torrent',
        animeTitle: 'Frieren',
        fileName: '02.mkv',
        status: DownloadStatus.downloading,
        downloadedBytes: 250,
        totalBytes: 500,
        createdAt: DateTime(2026, 10, 2),
      ),
      _libraryDownload(
        id: 'tor-3',
        animeId: 'torrent',
        animeTitle: 'Frieren',
        fileName: '03.mkv',
        status: DownloadStatus.queued,
        downloadedBytes: 0,
        totalBytes: 1000,
        createdAt: DateTime(2026, 10, 3),
      ),
    ]).single;
    expect(downloadTitleProgress(torrentQueue), closeTo(750 / 2000, 0.001));
  });

  testWidgets(
    'desktop sidebar title omits bottom progress bar beside selection stripe',
    (tester) async {
      setTestWindowSize(tester, TestWindowSizes.desktop);
      final items = [
        _libraryDownload(
          id: 'dl-1',
          animeId: 'dn',
          animeTitle: 'Death Note',
          fileName: 'Episode 01',
          status: DownloadStatus.downloading,
          downloadedBytes: 64,
          totalBytes: 100,
          createdAt: DateTime(2026, 10, 1),
        ),
        _libraryDownload(
          id: 'dl-2',
          animeId: 'dn',
          animeTitle: 'Death Note',
          fileName: 'Episode 02',
          status: DownloadStatus.queued,
          downloadedBytes: 0,
          totalBytes: 0,
          createdAt: DateTime(2026, 10, 2),
        ),
      ];

      await _pumpApp(
        tester,
        BlocProvider(
          create: (_) => DownloadManagerCubit(
            repository: _ScriptedDownloadsRepository(items),
          )..load(),
          child: DownloadManagerPage(
            onWatch: (_) {},
            onOpenTitle: (_) {},
            onBrowseCatalog: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      final sidebarOption = find.byType(DownloadPosterOption);
      expect(sidebarOption, findsOneWidget);
      expect(
        find.descendant(
          of: sidebarOption,
          matching: find.byType(FractionallySizedBox),
        ),
        findsNothing,
      );
      expect(
        find.byTooltip('Death Note\n0 of 2 episodes · 64 B'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'phone title header survives resize, large text, and reduced motion',
    (tester) async {
      await _withTargetPlatform(TargetPlatform.android, () async {
        setTestWindowSize(tester, const Size(320, 844));
        tester.platformDispatcher.textScaleFactorTestValue = 2.5;
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        final item = _libraryDownload(
          id: 'resize-1',
          animeId: 'resize',
          animeTitle: 'A very long title that should wrap without overflow',
          fileName: 'Episode 01.mkv',
          status: DownloadStatus.completed,
          createdAt: DateTime(2026, 10, 1),
        );
        final title = downloadTitles([item]).single;
        await _pumpApp(
          tester,
          BlocProvider(
            create: (_) => DownloadManagerCubit(
              repository: _ScriptedDownloadsRepository([item]),
            )..load(),
            child: DownloadTitlePage(title: title, onWatch: (_) {}),
          ),
        );
        expect(
          find.byKey(const Key('download_header_expanded_identity')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        setTestWindowSize(tester, const Size(600, 844));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(tester.hasRunningAnimations, isFalse);
      });
    },
  );

  testWidgets('phone title identity updates while its anime key stays stable', (
    tester,
  ) async {
    await _withTargetPlatform(TargetPlatform.android, () async {
      setTestWindowSize(tester, const Size(390, 844));
      final item = _libraryDownload(
        id: 'identity-1',
        animeId: 'identity',
        animeTitle: 'Old title',
        fileName: 'Episode 01.mkv',
        status: DownloadStatus.completed,
        createdAt: DateTime(2026, 10, 1),
      );
      final repository = _ScriptedDownloadsRepository([item]);
      await _pumpApp(
        tester,
        BlocProvider(
          create: (_) => DownloadManagerCubit(repository: repository)..load(),
          child: DownloadManagerPage(
            onOpenTitle: (_) {},
            titleKey: 'anime:identity',
            onWatch: (_) {},
            onBrowseCatalog: () {},
          ),
        ),
      );
      repository.push([item.copyWith(animeTitle: 'Updated title')]);
      await tester.pumpAndSettle();

      expect(find.text('Updated title'), findsOneWidget);
      expect(find.text('Old title'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('desktop title change resets to the remaining title', (
    tester,
  ) async {
    await _withTargetPlatform(TargetPlatform.windows, () async {
      setTestWindowSize(tester, const Size(1440, 900));
      final alpha = _libraryDownload(
        id: 'reset-alpha',
        animeId: 'reset-alpha',
        animeTitle: 'Alpha',
        fileName: 'Alpha - 01.mkv',
        status: DownloadStatus.completed,
        createdAt: DateTime(2026, 10, 1),
      );
      final beta = _libraryDownload(
        id: 'reset-beta',
        animeId: 'reset-beta',
        animeTitle: 'Beta',
        fileName: 'Beta - 01.mkv',
        status: DownloadStatus.completed,
        createdAt: DateTime(2026, 10, 2),
      );
      final repository = _ScriptedDownloadsRepository([alpha, beta]);
      await _pumpApp(
        tester,
        BlocProvider(
          create: (_) => DownloadManagerCubit(repository: repository)..load(),
          child: DownloadManagerPage(
            onOpenTitle: (_) {},
            onWatch: (_) {},
            onBrowseCatalog: () {},
          ),
        ),
      );
      expect(
        find.descendant(
          of: find.byType(DownloadTitleIdentity),
          matching: find.text('Beta'),
        ),
        findsOneWidget,
      );

      repository.push([alpha]);
      await tester.pumpAndSettle();

      expect(find.text('Beta'), findsNothing);
      expect(
        find.descendant(
          of: find.byType(DownloadTitleIdentity),
          matching: find.text('Alpha'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('deleting a title asks once and removes all its episodes', (
    tester,
  ) async {
    final repository = await _repositoryWithDownloads(count: 3);
    const source = PreparedDownloadSource(
      sourceToken: 'other-source',
      files: [],
    );
    await repository.enqueueDownload(
      source: source,
      file: const DownloadableFile(
        index: 100,
        name: 'other.mkv',
        relativePath: 'other.mkv',
        size: 10,
      ),
      animeId: 'other-anime',
      animeTitle: 'Other title',
      sourceTitle: 'Other release',
    );
    final title = downloadTitles(
      await repository.watchDownloads().first,
    ).singleWhere((title) => title.key == 'anime:5114');
    await _pumpApp(
      tester,
      BlocProvider(
        create: (_) => DownloadManagerCubit(repository: repository)..load(),
        child: DownloadTitlePage(title: title, onWatch: (_) {}),
      ),
    );
    await tester.tap(find.byKey(const Key('download_title_menu')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('download_title_delete_all')), findsOneWidget);

    await tester.tap(find.byKey(const Key('download_title_delete_all')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(await repository.watchDownloads().first, hasLength(4));
    await tester.tap(find.byKey(const Key('download_title_menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('download_title_delete_all')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    final remaining = await repository.watchDownloads().first;
    expect(remaining, hasLength(1));
    expect(remaining.single.animeId, 'other-anime');
  });

  testWidgets('a row names the episode and its buttons name the row', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final repository = await _repositoryWithDownloads(count: 1);
    await repository.pause(id: 'mock-0');
    await _pumpApp(
      tester,
      BlocProvider(
        create: (_) => DownloadManagerCubit(repository: repository)..load(),
        child: DownloadManagerPage(
          onOpenTitle: (_) {},
          titleKey: 'anime:5114',
          onWatch: (_) {},
          onBrowseCatalog: () {},
        ),
      ),
    );

    expect(
      find.bySemanticsLabel(
        RegExp('^Resume: Fullmetal Alchemist: Brotherhood, '),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('download_action_mock-0')), findsOneWidget);
    expect(find.byKey(const Key('download_delete')), findsNothing);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            widget.properties.customSemanticsActions?.keys.any(
                  (action) => action.label == 'More actions',
                ) ==
                true,
      ),
      findsOneWidget,
    );
    semantics.dispose();
  });

  group('a row', () {
    DownloadItem download({
      DownloadStatus status = DownloadStatus.downloading,
      int downloaded = 300 * 1024 * 1024,
      int rate = 1024 * 1024,
      int peers = 3,
      int total = 600 * 1024 * 1024,
      String magnet = 'magnet:?xt=urn:btih:frieren',
      String? error,
      int? quality,
      int? videoHeight,
    }) => DownloadItem(
      id: 'frieren-6',
      animeId: '52991',
      animeTitle: 'Frieren',
      sourceTitle: 'Frieren batch',
      magnet: magnet,
      fileIndex: magnet.startsWith('online:') ? 6 : 5,
      fileName: magnet.startsWith('online:')
          ? '06 Frieren'
          : 'Frieren - 06.mkv',
      relativePath: 'Frieren - 06.mkv',
      localPath: 'Frieren - 06.mkv',
      totalBytes: total,
      downloadedBytes: downloaded,
      downloadRateBytesPerSecond: rate,
      peers: peers,
      status: status,
      createdAt: DateTime(2026, 10, 10),
      errorMessage: error,
      quality: quality,
      videoHeight: videoHeight,
    );

    Future<_ScriptedDownloadsRepository> pump(
      WidgetTester tester,
      DownloadItem item,
    ) async {
      final repository = _ScriptedDownloadsRepository([item]);
      await _pumpApp(
        tester,
        BlocProvider(
          create: (_) => DownloadManagerCubit(repository: repository)..load(),
          child: DownloadManagerPage(
            onOpenTitle: (_) {},
            titleKey: downloadTitleKey(item),
            onWatch: (_) {},
            onBrowseCatalog: () {},
          ),
        ),
      );
      return repository;
    }

    testWidgets('multiple releases retain their headings', (tester) async {
      final first = download().copyWith(
        id: 'first-release',
        magnet: 'magnet:?xt=urn:btih:first-release',
        sourceTitle: 'First release',
      );
      final second = download().copyWith(
        id: 'second-release',
        fileIndex: 6,
        fileName: 'Frieren - 07.mkv',
        magnet: 'magnet:?xt=urn:btih:second-release',
        sourceTitle: 'Second release',
      );
      await _pumpApp(
        tester,
        BlocProvider(
          create: (_) => DownloadManagerCubit(
            repository: _ScriptedDownloadsRepository([first, second]),
          )..load(),
          child: DownloadManagerPage(
            onOpenTitle: (_) {},
            titleKey: 'anime:52991',
            onWatch: (_) {},
            onBrowseCatalog: () {},
          ),
        ),
      );

      expect(find.textContaining('First release'), findsOneWidget);
      expect(find.textContaining('Second release'), findsOneWidget);
    });

    testWidgets('episode order is stable when a release has unnamed extras', (
      tester,
    ) async {
      final secondEpisode = download(
        status: DownloadStatus.completed,
      ).copyWith(fileName: 'A - 02.mkv');
      final extra = secondEpisode.copyWith(
        id: 'extra',
        fileName: 'M feature.mkv',
        fileIndex: 7,
      );
      final firstEpisode = secondEpisode.copyWith(
        id: 'first',
        fileName: 'Z - 01.mkv',
        fileIndex: 8,
      );
      final repository = _ScriptedDownloadsRepository([
        secondEpisode,
        extra,
        firstEpisode,
      ]);
      await _pumpApp(
        tester,
        BlocProvider(
          create: (_) => DownloadManagerCubit(repository: repository)..load(),
          child: DownloadManagerPage(
            titleKey: downloadTitleKey(firstEpisode),
            onOpenTitle: (_) {},
            onBrowseCatalog: () {},
            onWatch: (_) {},
          ),
        ),
      );

      void expectOrder() {
        final first = tester.getTopLeft(find.text('Episode 01')).dy;
        final second = tester.getTopLeft(find.text('Episode 02')).dy;
        final feature = tester.getTopLeft(find.text('M feature')).dy;
        expect(first, lessThan(second));
        expect(second, lessThan(feature));
      }

      expectOrder();
      repository.push([firstEpisode, secondEpisode, extra]);
      await tester.pumpAndSettle();
      expectOrder();
    });

    testWidgets('shows known heights per episode when a release disagrees', (
      tester,
    ) async {
      await _withTargetPlatform(TargetPlatform.android, () async {
        final first = download(quality: 1440, videoHeight: 1080).copyWith(
          fileName:
              'A very long special featurette with release details [1080p].mkv',
        );
        final second = first.copyWith(
          id: 'frieren-7',
          fileIndex: 6,
          fileName: 'Frieren - 07.mkv',
          videoHeight: 720,
          quality: 1440,
        );
        final unknown = first.copyWith(
          id: 'frieren-8',
          fileIndex: 7,
          fileName: 'Frieren - 08.mkv',
          videoHeight: null,
        );
        await _pumpApp(
          tester,
          BlocProvider(
            create: (_) => DownloadManagerCubit(
              repository: _ScriptedDownloadsRepository([
                first,
                second,
                unknown,
              ]),
            )..load(),
            child: DownloadManagerPage(
              onOpenTitle: (_) {},
              titleKey: 'anime:52991',
              onWatch: (_) {},
              onBrowseCatalog: () {},
            ),
          ),
        );

        expect(find.text('1080p', findRichText: true), findsOneWidget);
        expect(find.text('720p', findRichText: true), findsOneWidget);
        expect(find.text('1440p', findRichText: true), findsNothing);
        expect(tester.takeException(), isNull);
      });
    });

    Finder rowFor(WidgetTester tester, String id) => find.ancestor(
      of: find.byKey(Key('download_action_$id')),
      matching: find.byType(FocusableListRow),
    );

    testWidgets(
      'download actions stay usable on a narrow screen with large text',
      (tester) async {
        final semantics = tester.ensureSemantics();
        try {
          await _withTargetPlatform(TargetPlatform.android, () async {
            setTestWindowSize(tester, const Size(320, 844));
            tester.platformDispatcher.textScaleFactorTestValue = 2;
            addTearDown(
              tester.platformDispatcher.clearTextScaleFactorTestValue,
            );
            final item = download(status: DownloadStatus.completed);
            final repository = await pump(tester, item);
            final action = find.byKey(const Key('download_action_frieren-6'));

            for (final status in DownloadStatus.values) {
              repository.push([item.copyWith(status: status)]);
              await tester.pumpAndSettle();
              if (status == DownloadStatus.completed) {
                expect(action, findsNothing);
                final menu = find.byKey(
                  const Key('download_row_menu_frieren-6'),
                );
                expect(
                  tester.getSize(menu).shortestSide,
                  greaterThanOrEqualTo(48),
                );
              } else {
                expect(
                  tester.getSize(action).shortestSide,
                  greaterThanOrEqualTo(48),
                );
                expect(
                  tester
                      .getSemantics(action)
                      .getSemanticsData()
                      .hasAction(SemanticsAction.tap),
                  isTrue,
                  reason: status.name,
                );
              }
              expect(tester.takeException(), isNull);
            }
          });
        } finally {
          semantics.dispose();
        }
      },
    );

    testWidgets('a long watch position fits a narrow row at large text', (
      tester,
    ) async {
      await _withTargetPlatform(TargetPlatform.android, () async {
        setTestWindowSize(tester, const Size(280, 844));
        tester.platformDispatcher.textScaleFactorTestValue = 3.2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.runAsync(() {
          final mono = FontLoader('Medeo Mono')
            ..addFont(rootBundle.load('assets/fonts/MedeoMono-Regular.ttf'));
          final sans = FontLoader('Medeo Sans')
            ..addFont(rootBundle.load('assets/fonts/MedeoSans-Regular.ttf'))
            ..addFont(rootBundle.load('assets/fonts/MedeoSans-Medium.ttf'))
            ..addFont(rootBundle.load('assets/fonts/MedeoSans-SemiBold.ttf'));
          return Future.wait([mono.load(), sans.load()]);
        });
        final item = download(
          status: DownloadStatus.paused,
        ).copyWith(fileName: List.filled(8, 'Long unmatched filename ').join());
        final repository = _ScriptedDownloadsRepository([item]);
        final progress = WatchProgress(
          torrentKey: sourceProgressKey(item.magnet),
          fileIndex: item.fileIndex,
          fileName: item.fileName,
          magnet: item.magnet,
          sourceTitle: item.sourceTitle,
          position: const Duration(hours: 10),
          duration: const Duration(hours: 24),
          updatedAt: DateTime(2026, 10, 10),
        );
        await tester.pumpWidget(
          testApp(
            MultiBlocProvider(
              providers: [
                BlocProvider(
                  create: (_) =>
                      DownloadManagerCubit(repository: repository)..load(),
                ),
                BlocProvider(
                  create: (_) => WatchProgressCubit(
                    repository: FixedWatchProgressRepository([progress]),
                  )..load(),
                ),
              ],
              child: DownloadTitlePage(
                title: DownloadTitle(downloadTitleKey(item), [item]),
                onWatch: (_) {},
              ),
            ),
            theme: buildAppTheme(brightness: Brightness.dark),
          ),
        );
        await tester.pumpAndSettle();
        final action = find.byKey(const Key('download_action_frieren-6'));
        await tester.scrollUntilVisible(action, 240);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final position = find.descendant(
          of: rowFor(tester, item.id),
          matching: find.text('10:00:00 / 24:00:00'),
        );
        expect(
          tester.getRect(position).right,
          lessThanOrEqualTo(tester.getRect(action).left),
        );
        expect(tester.getSize(action).shortestSide, greaterThanOrEqualTo(48));
        repository.push([
          item.copyWith(
            status: DownloadStatus.downloading,
            downloadedBytes: item.totalBytes,
          ),
        ]);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final percent = find.descendant(
          of: rowFor(tester, item.id),
          matching: find.text('100%'),
        );
        final percentText = tester.widget<Text>(percent);
        final percentPainter = TextPainter(
          text: TextSpan(text: percentText.data, style: percentText.style),
          textDirection: TextDirection.ltr,
          textScaler: MediaQuery.textScalerOf(tester.element(percent)),
          maxLines: 1,
        )..layout();
        expect(
          tester.getSize(percent).width,
          closeTo(percentPainter.width, .01),
        );
        percentPainter.dispose();
        expect(
          tester.getRect(position).right,
          lessThanOrEqualTo(tester.getRect(action).left),
        );
        tester.view.physicalSize = const Size(320, 844);
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        repository.push([item]);
        await tester.pumpAndSettle();
        expect(find.text('10:00:00 / 24:00:00'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    });

    testWidgets(
      'without motion the last title leaves for the empty state at once',
      (tester) async {
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        final first = download();
        final repository = _ScriptedDownloadsRepository([first]);
        await _pumpApp(
          tester,
          BlocProvider(
            create: (_) => DownloadManagerCubit(repository: repository)..load(),
            child: DownloadManagerPage(
              onOpenTitle: (_) {},
              onWatch: (_) {},
              onBrowseCatalog: () {},
            ),
          ),
        );
        expect(
          MediaQuery.disableAnimationsOf(
            tester.element(
              find.byKey(const ValueKey('download_title_anime:52991')),
            ),
          ),
          isTrue,
        );
        repository.push([]);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('download_title_anime:52991')),
          findsNothing,
        );
        expect(find.text('Browse the catalog'), findsOneWidget);
        expect(tester.hasRunningAnimations, isFalse);
        repository.push([first]);
        await tester.pumpAndSettle();
        expect(find.text('Browse the catalog'), findsNothing);
        expect(
          find.byKey(const ValueKey('download_title_anime:52991')),
          findsOneWidget,
        );
        expect(tester.hasRunningAnimations, isFalse);
      },
    );

    testWidgets('inline row shows speed and compact sizes', (tester) async {
      await pump(tester, download(rate: (12.3 * 1024 * 1024).round()));
      final row = rowFor(tester, 'frieren-6');

      expect(
        find.descendant(of: row, matching: find.textContaining('12 MB/s')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: row, matching: find.textContaining('12.3')),
        findsNothing,
      );
      expect(
        find.descendant(of: row, matching: find.text('300 MB / 600 MB')),
        findsOneWidget,
      );
    });

    testWidgets('inline row names a missing swarm instead of zero speed', (
      tester,
    ) async {
      await pump(tester, download(rate: 0, peers: 0));
      final row = rowFor(tester, 'frieren-6');

      expect(
        find.descendant(of: row, matching: find.text('no peers yet')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: row, matching: find.textContaining('/s')),
        findsNothing,
      );
    });

    testWidgets(
      'inline row shows online estimates and speed without no-peers label',
      (tester) async {
        await pump(
          tester,
          download(
            peers: 0,
            quality: 1080,
            magnet: 'online:anilibria/9542?anime=52991',
          ),
        );
        final row = rowFor(tester, 'frieren-6');

        expect(
          find.descendant(of: row, matching: find.text('no peers yet')),
          findsNothing,
        );
        expect(
          find.descendant(of: row, matching: find.text('300 MB / ~600 MB')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: row, matching: find.textContaining('MB/s')),
          findsOneWidget,
        );
      },
    );

    testWidgets('a full estimate is shown as 99% until the episode is ready', (
      tester,
    ) async {
      final active = download(
        downloaded: 120,
        total: 100,
        magnet: 'online:anilibria/9542?anime=52991',
      );
      await pump(tester, active);

      expect(find.text('99%'), findsOneWidget);
      expect(find.byTooltip('Pause'), findsOneWidget);
    });

    testWidgets(
      'an active online episode with unknown size shows no fake zero',
      (tester) async {
        await pump(
          tester,
          download(
            status: DownloadStatus.downloading,
            downloaded: 0,
            rate: 0,
            peers: 0,
            total: 0,
            magnet: 'online:anilibria/9542?anime=52991',
          ),
        );

        expect(find.text('Downloading'), findsOneWidget);
        final row = rowFor(tester, 'frieren-6');
        expect(
          find.descendant(of: row, matching: find.textContaining('0%')),
          findsNothing,
        );
        expect(
          find.descendant(of: row, matching: find.textContaining('0 B')),
          findsNothing,
        );
        expect(
          find.descendant(of: row, matching: find.textContaining('~')),
          findsNothing,
        );
      },
    );

    testWidgets('paused watch history and live progress update inline', (
      tester,
    ) async {
      final item = download(status: DownloadStatus.paused);
      final repository = _ScriptedDownloadsRepository([item]);
      final watchProgress = WatchProgress(
        torrentKey: sourceProgressKey(item.magnet),
        fileIndex: item.fileIndex,
        fileName: item.fileName,
        magnet: item.magnet,
        sourceTitle: item.sourceTitle,
        position: const Duration(minutes: 12, seconds: 34),
        duration: const Duration(minutes: 24),
        updatedAt: DateTime(2026, 10, 10),
      );

      await _pumpApp(
        tester,
        MultiBlocProvider(
          providers: [
            BlocProvider(
              create: (_) =>
                  DownloadManagerCubit(repository: repository)..load(),
            ),
            BlocProvider(
              create: (_) => WatchProgressCubit(
                repository: FixedWatchProgressRepository([watchProgress]),
              )..load(),
            ),
          ],
          child: DownloadManagerPage(
            onOpenTitle: (_) {},
            titleKey: downloadTitleKey(item),
            onWatch: (_) {},
            onBrowseCatalog: () {},
          ),
        ),
      );

      final row = rowFor(tester, item.id);
      expect(
        find.descendant(of: row, matching: find.text('12:34 / 24:00')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: row, matching: find.text('300 MB / 600 MB')),
        findsOneWidget,
      );

      repository.push([item.copyWith(downloadedBytes: 400 * 1024 * 1024)]);
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: row, matching: find.text('400 MB / 600 MB')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: row, matching: find.text('300 MB / 600 MB')),
        findsNothing,
      );

      repository.push([]);
      await tester.pumpAndSettle();
      expect(find.byType(FocusableListRow), findsNothing);
    });

    testWidgets('unknown watch duration shows only the current position', (
      tester,
    ) async {
      final item = download(status: DownloadStatus.paused);
      final progress = WatchProgress(
        torrentKey: sourceProgressKey(item.magnet),
        fileIndex: item.fileIndex,
        fileName: item.fileName,
        magnet: item.magnet,
        sourceTitle: item.sourceTitle,
        position: const Duration(minutes: 12, seconds: 34),
        duration: Duration.zero,
        updatedAt: DateTime(2026, 10, 10),
      );

      await _pumpApp(
        tester,
        MultiBlocProvider(
          providers: [
            BlocProvider(
              create: (_) => DownloadManagerCubit(
                repository: _ScriptedDownloadsRepository([item]),
              )..load(),
            ),
            BlocProvider(
              create: (_) => WatchProgressCubit(
                repository: FixedWatchProgressRepository([progress]),
              )..load(),
            ),
          ],
          child: DownloadManagerPage(
            onOpenTitle: (_) {},
            titleKey: downloadTitleKey(item),
            onWatch: (_) {},
            onBrowseCatalog: () {},
          ),
        ),
      );

      final row = rowFor(tester, item.id);
      expect(
        find.descendant(of: row, matching: find.text('12:34')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: row, matching: find.textContaining('/ 0:00')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('queued file row shows its known size inline', (tester) async {
      await pump(
        tester,
        download(status: DownloadStatus.queued, downloaded: 0, rate: 0),
      );
      final row = rowFor(tester, 'frieren-6');

      expect(
        find.descendant(of: row, matching: find.textContaining('0 B /')),
        findsNothing,
      );
      expect(
        find.descendant(of: row, matching: find.text('600 MB')),
        findsOneWidget,
      );
    });

    testWidgets('failed row shows concise failure reason inline', (
      tester,
    ) async {
      await pump(
        tester,
        download(
          status: DownloadStatus.failed,
          error: 'No space left on device',
        ),
      );
      final row = rowFor(tester, 'frieren-6');

      expect(
        find.descendant(of: row, matching: find.text('Out of storage space')),
        findsOneWidget,
      );
    });

    testWidgets('failed online row shows connection lost reason inline', (
      tester,
    ) async {
      await pump(
        tester,
        download(
          status: DownloadStatus.failed,
          magnet: 'online:anilibria/9542?anime=52991',
          error: downloadConnectionLostMessage,
        ),
      );
      final row = rowFor(tester, 'frieren-6');

      expect(
        find.descendant(
          of: row,
          matching: find.text('Connection to server lost'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('opens its menu on a long press and a right click', (
      tester,
    ) async {
      await pump(tester, download());

      await tester.longPress(find.text('Episode 06'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('download_delete')), findsOneWidget);

      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('download_delete')), findsNothing);

      await tester.tap(find.text('Episode 06'), buttons: kSecondaryButton);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('download_delete')), findsOneWidget);
    });

    testWidgets('completed downloads offer deletion from the row menu', (
      tester,
    ) async {
      await pump(
        tester,
        download(
          status: DownloadStatus.completed,
          downloaded: 600 * 1024 * 1024,
        ),
      );

      await tester.longPress(find.text('Episode 06'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('download_delete')), findsOneWidget);
    });

    testWidgets('asks to delete on the Delete key', (tester) async {
      await pump(tester, download());

      Focus.of(tester.element(find.text('Episode 06'))).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();

      expect(find.widgetWithText(FilledButton, 'Delete'), findsOneWidget);
    });

    testWidgets('episode rows and their actions name the release', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      try {
        final first = download().copyWith(
          id: 'first',
          magnet: 'magnet:?xt=urn:btih:first',
          sourceTitle: 'First release',
        );
        final second = download().copyWith(
          id: 'second',
          magnet: 'magnet:?xt=urn:btih:second',
          sourceTitle: 'Second release',
          status: DownloadStatus.paused,
        );
        await _pumpApp(
          tester,
          BlocProvider(
            create: (_) => DownloadManagerCubit(
              repository: _ScriptedDownloadsRepository([first, second]),
            )..load(),
            child: DownloadManagerPage(
              onOpenTitle: (_) {},
              titleKey: downloadTitleKey(first),
              onWatch: (_) {},
              onBrowseCatalog: () {},
            ),
          ),
        );

        expect(
          find.bySemanticsLabel(
            RegExp(r'^Frieren, Episode 06, First release, Downloading'),
          ),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel(
            RegExp(r'^Frieren, Episode 06, Second release, Paused'),
          ),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel(
            'Frieren, Episode 06, First release, More actions',
          ),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel(
            'Frieren, Episode 06, Second release, More actions',
          ),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel('Pause: Frieren, Episode 06, First release'),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel('Resume: Frieren, Episode 06, Second release'),
          findsOneWidget,
        );

        tester.semantics.customAction(
          find.semantics.byLabel(
            RegExp(r'^Frieren, Episode 06, First release, Downloading'),
          ),
          const CustomSemanticsAction(label: 'More actions'),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('download_delete')), findsOneWidget);
      } finally {
        semantics.dispose();
      }
    });
  });

  for (final deletable in const [true, false]) {
    testWidgets(
      deletable
          ? 'a deleted download leaves without a message'
          : 'a download that cannot be deleted says so',
      (tester) async {
        final repository = await _repositoryWithDownloads(
          count: 1,
          deletable: deletable,
        );
        await _pumpApp(
          tester,
          BlocProvider(
            create: (_) => DownloadManagerCubit(repository: repository)..load(),
            child: DownloadManagerPage(
              onOpenTitle: (_) {},
              titleKey: 'anime:5114',
              onWatch: (_) {},
              onBrowseCatalog: () {},
            ),
          ),
        );

        await tester.longPress(find.byType(FocusableListRow));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('download_delete')));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
        await tester.pumpAndSettle();

        expect(
          find.text('Couldn’t delete the files. One may still be open.'),
          deletable ? findsNothing : findsOneWidget,
        );
      },
    );
  }

  group('downloadTitles', () {
    DownloadItem item(
      String id,
      String title,
      String file,
      DownloadStatus status,
      int hour,
    ) => DownloadItem(
      id: id,
      animeId: title,
      animeTitle: title,
      sourceTitle: title,
      magnet: 'magnet:?xt=urn:btih:$id',
      fileIndex: 0,
      fileName: file,
      relativePath: file,
      localPath: file,
      totalBytes: 1,
      downloadedBytes: 1,
      downloadRateBytesPerSecond: 0,
      peers: 0,
      status: status,
      createdAt: DateTime(2026, 10, 10, hour),
    );

    test(
      'names do not merge titles and unlinked releases keep their identity',
      () {
        final first = item('a', 'Same name', '01', DownloadStatus.completed, 1);
        final titles = downloadTitles([
          first.copyWith(animeId: '1'),
          first.copyWith(id: 'b', animeId: '2'),
          first.copyWith(id: 'c', animeId: '', magnet: 'online:anilibria/42'),
          first.copyWith(
            id: 'd',
            animeId: '',
            magnet: 'online:anilibria/42?anime=1',
          ),
        ]);
        expect(
          titles.map((title) => title.key),
          unorderedEquals(['anime:1', 'anime:2', 'online:anilibria/42']),
        );
        expect(
          titles.singleWhere((title) => title.key.startsWith('online:')).items,
          hasLength(2),
        );
      },
    );

    test('active titles stay together across episode statuses', () {
      final ordered = downloadTitles([
        item(
          'k18',
          'Kusuriya',
          'Kusuriya - 18.mkv',
          DownloadStatus.completed,
          3,
        ),
        item('f', 'Frieren', 'Frieren - 06.mkv', DownloadStatus.downloading, 1),
        item('k17', 'Kusuriya', 'Kusuriya - 17.mkv', DownloadStatus.queued, 4),
        item('a', 'AoT', 'AoT - 01.mkv', DownloadStatus.completed, 2),
      ]);

      expect(ordered.map((title) => title.animeTitles.name), [
        'Kusuriya',
        'Frieren',
        'AoT',
      ]);
      expect(ordered.first.items, hasLength(2));
    });
  });

  group('failures', () {
    test('the engine’s words become a reason to act on', () {
      expect(
        downloadFailureFrom('No space left on device'),
        DownloadFailure.noSpace,
      );
      expect(
        downloadFailureFrom('There is not enough space on the disk.'),
        DownloadFailure.noSpace,
      );
      expect(
        downloadFailureFrom('Access is denied.'),
        DownloadFailure.noAccess,
      );
      expect(
        downloadFailureFrom(downloadFileMissingMessage),
        DownloadFailure.fileMissing,
      );
      expect(
        downloadFailureFrom(downloadCouldNotStartMessage),
        DownloadFailure.couldNotStart,
      );
      expect(downloadFailureFrom('tracker timed out'), DownloadFailure.other);
    });
  });

  testWidgets(
    'gallery lets the last title dissolve before empty state and updates row action key',
    (tester) async {
      await _withTargetPlatform(TargetPlatform.android, () async {
        final first = _libraryDownload(
          id: 'ep-1',
          animeId: '52991',
          animeTitle: 'Frieren',
          fileName: 'Episode 01.mkv',
          status: DownloadStatus.downloading,
          createdAt: DateTime(2026, 10, 1),
        );
        final repository = _ScriptedDownloadsRepository([first]);
        await _pumpApp(
          tester,
          BlocProvider(
            create: (_) => DownloadManagerCubit(repository: repository)..load(),
            child: DownloadManagerPage(
              onOpenTitle: (_) {},
              onWatch: (_) {},
              onBrowseCatalog: () {},
            ),
          ),
        );

        expect(
          find.byKey(const ValueKey('download_title_anime:52991')),
          findsOneWidget,
        );
        repository.push([]);
        await tester.pump(const Duration(milliseconds: 120));
        expect(find.text('Browse the catalog'), findsNothing);
        await tester.pumpAndSettle();
        expect(find.text('Browse the catalog'), findsOneWidget);
      });
    },
  );
}

Future<void> _pumpApp(WidgetTester tester, Widget home) async {
  await tester.pumpWidget(testApp(home));
  await tester.pumpAndSettle();
}

Future<void> _withTargetPlatform(
  TargetPlatform platform,
  Future<void> Function() run,
) async {
  debugDefaultTargetPlatformOverride = platform;
  try {
    await run();
  } finally {
    debugDefaultTargetPlatformOverride = null;
  }
}

DownloadItem _libraryDownload({
  required String id,
  required String animeId,
  required String animeTitle,
  required String fileName,
  required DownloadStatus status,
  required DateTime createdAt,
  int totalBytes = 100,
  int? downloadedBytes,
}) => DownloadItem(
  id: id,
  animeId: animeId,
  animeTitle: animeTitle,
  sourceTitle: '$animeTitle release',
  magnet: 'magnet:?xt=urn:btih:$animeId',
  fileIndex: 0,
  fileName: fileName,
  relativePath: fileName,
  localPath: fileName,
  totalBytes: totalBytes,
  downloadedBytes:
      downloadedBytes ?? (status == DownloadStatus.completed ? totalBytes : 50),
  downloadRateBytesPerSecond: 10,
  peers: 2,
  status: status,
  createdAt: createdAt,
  posterUrl: 'https://example.test/$animeId.jpg',
);

Future<MockDownloadsRepository> _repositoryWithDownloads({
  required int count,
  bool deletable = true,
}) async {
  final repository = deletable
      ? MockDownloadsRepository()
      : _LockedDownloadsRepository();
  const source = PreparedDownloadSource(sourceToken: 'mock-source', files: []);
  for (var index = 0; index < count; index++) {
    await repository.enqueueDownload(
      source: source,
      file: DownloadableFile(
        index: index,
        name: 'episode-0$index.mkv',
        relativePath: 'episode-0$index.mkv',
        size: 734003200,
      ),
      animeId: '5114',
      animeTitle: 'Fullmetal Alchemist: Brotherhood',
      sourceTitle: '[Mock] Fullmetal Alchemist: Brotherhood Batch',
    );
  }
  return repository;
}

/// Files that stay open elsewhere, so they cannot be removed.
class _LockedDownloadsRepository extends MockDownloadsRepository {
  @override
  Future<bool> delete({required String id}) async => false;
}

/// Hands the screen exactly the downloads a test describes.
class _ScriptedDownloadsRepository extends MockDownloadsRepository {
  _ScriptedDownloadsRepository(this._items);

  final _changes = StreamController<List<DownloadItem>>.broadcast();
  List<DownloadItem> _items;

  void push(List<DownloadItem> items) => _changes.add(_items = items);

  @override
  Stream<List<DownloadItem>> watchDownloads() async* {
    yield _items;
    yield* _changes.stream;
  }
}

class _QueueDownloadsRepository extends _ScriptedDownloadsRepository {
  _QueueDownloadsRepository(super.items);

  final prioritized = <String>[];
  final paused = <String>[];
  final deleted = <String>[];

  @override
  Future<void> reorderQueue({required List<String> ids}) async {
    prioritized.add(ids.first);
    push(reorderQueuedDownloads(_items, ids));
  }

  @override
  Future<void> pause({required String id}) async {
    paused.add(id);
    push([
      for (final item in _items)
        if (item.id == id)
          item.copyWith(status: DownloadStatus.paused)
        else
          item,
    ]);
  }

  @override
  Future<bool> delete({required String id}) async {
    deleted.add(id);
    push(_items.where((item) => item.id != id).toList());
    return true;
  }
}
