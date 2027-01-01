import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kBackMouseButton, kSecondaryMouseButton;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:haptic_feedback/haptic_feedback.dart';

import 'package:iris/app/router/app_shell_page.dart';
import 'package:iris/app/router/desktop_side_rail.dart';
import 'package:iris/app/di/service_locator.dart';
import 'package:iris/entities/watch_progress/domain/watch_progress.dart';
import 'package:iris/entities/watch_progress/domain/watch_progress_repository.dart';
import 'package:iris/features/anime_details/presentation/pages/anime_details_page.dart';
import 'package:iris/features/downloads/domain/repositories/downloads_repository.dart';
import 'package:iris/features/downloads/presentation/widgets/download_selection_footer.dart';
import 'package:iris/features/player/presentation/pages/player_page.dart';
import 'package:iris/features/player/presentation/pages/player_source_page.dart';
import 'package:iris/features/downloads/presentation/widgets/download_queue.dart';
import 'package:iris/features/anime_list/presentation/bloc/anime_list_bloc.dart';
import 'package:iris/features/anime_list/domain/entities/anime_list_query.dart';
import 'package:iris/features/anime_list/presentation/widgets/anime_list_view.dart';
import 'package:iris/features/anime_list/presentation/widgets/catalog_showcase_view.dart';
import 'package:iris/features/anime_list/presentation/widgets/continue_watching_button.dart';
import 'package:iris/features/anime_list/presentation/widgets/continue_watching_rail.dart';
import 'package:iris/features/profile/presentation/pages/profile_page.dart';
import 'package:iris/features/settings/presentation/pages/settings_page.dart';
import 'package:iris/features/settings/presentation/widgets/animejoy_account_section.dart';
import 'package:iris/features/watch_sources/presentation/pages/watch_sources_page.dart';
import 'package:iris/l10n/generated/app_localizations.dart';
import 'package:iris/shared/widgets/adaptive/desktop_rail_scope.dart';
import 'package:iris/shared/widgets/adaptive/window_size_class.dart';
import 'package:iris/shared/widgets/page_title.dart';

import '../helpers/mock_app.dart';
import '../helpers/record_haptics.dart';
import '../helpers/test_window.dart';

const _firstTitle = 'Fullmetal Alchemist: Brotherhood';

Future<void> _tapAndSettle(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pump();
}

const _sourceWatchButton = Key('watch_source_watch_button');
const _firstPlayerEpisode = ValueKey('player_episode_0');

Future<void> _openWatchSources(WidgetTester tester) async {
  await _tapAndSettle(
    tester,
    find.widgetWithText(FilledButton, 'Choose source'),
  );
  await pumpUntilVisible(tester, find.text('Watch sources'));
  await tester.pumpAndSettle();
}

/// Russian labels at 2.0 text: the longest section name is the hard case.
void _useRussianAtDoubleText(WidgetTester tester) {
  final dispatcher = tester.platformDispatcher;
  dispatcher
    ..localeTestValue = const Locale('ru')
    ..localesTestValue = const [Locale('ru')]
    ..textScaleFactorTestValue = 2;
  addTearDown(() {
    dispatcher
      ..clearLocaleTestValue()
      ..clearLocalesTestValue()
      ..clearTextScaleFactorTestValue();
  });
}

void main() {
  testWidgets(
    'bottom navigation vibrates only for a different tab on mobile',
    (tester) async {
      final effects = recordHaptics();
      await pumpMockApp(tester, size: TestWindowSizes.phone);
      final bar = find.byKey(AppShellPage.navigationBarKey);
      Finder tab(String label) =>
          find.descendant(of: bar, matching: find.text(label));

      await tester.tap(tab('Catalog'));
      await tester.pumpAndSettle();
      expect(effects, isEmpty);

      await tester.tap(tab('Downloads'));
      await tester.pumpAndSettle();
      final router = GoRouter.of(tester.element(find.byType(AppShellPage)));
      expect(router.state.uri.path, '/downloads');
      await tester.tap(tab('Downloads'));
      await tester.pumpAndSettle();
      expect(effects, [
        if (defaultTargetPlatform == TargetPlatform.android)
          HapticsType.selection,
      ]);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.windows,
    }),
  );

  testWidgets('queue Back returns to downloads and Files opens the title', (
    tester,
  ) async {
    await pumpMockApp(tester, size: TestWindowSizes.phone);
    final repository = serviceLocator<DownloadsRepository>();
    final source = await repository.prepareSource(magnet: 'mock');
    final item = await repository.enqueueDownload(
      source: source,
      file: source.files.first,
      animeId: '5114',
      animeTitle: _firstTitle,
      sourceTitle: 'Mock release',
    );
    await repository.resume(id: item.id);
    await tester.tap(find.text('Downloads').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('download_queue_open')));
    await tester.pumpAndSettle();

    expect(find.byKey(ValueKey('queue_handle_${item.id}')), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('download_files_open')), findsOneWidget);
    await tester.tap(find.byKey(const Key('download_queue_open')));
    await tester.pumpAndSettle();
    tester.widget<DownloadQueueView>(find.byType(DownloadQueueView)).onFiles();
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('download_files_sheet')),
        matching: find.text(_firstTitle),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Episode 01'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('download_title_anime:5114')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'desktop gear and shortcut open a single Settings dialog over the tab',
    (tester) async {
      await pumpMockApp(tester, size: TestWindowSizes.desktop);

      Future<void> ctrl(LogicalKeyboardKey key) async {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(key);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();
      }

      await ctrl(LogicalKeyboardKey.digit2);
      final router = GoRouter.of(tester.element(find.byType(AppShellPage)));
      expect(router.state.uri.path, '/downloads');

      await ctrl(LogicalKeyboardKey.digit4);
      expect(tester.takeException(), isNull);
      expect(router.state.uri.path, '/downloads');
      await ctrl(LogicalKeyboardKey.digit3);
      expect(router.state.uri.path, '/profile');
      await ctrl(LogicalKeyboardKey.digit1);
      expect(router.state.uri.path, '/');

      await tester.tap(find.byKey(AppShellPage.settingsButtonKey));
      await tester.pumpAndSettle();
      final dialog = find.byType(Dialog);
      expect(dialog, findsOneWidget);
      expect(router.state.uri.path, '/');
      expect(find.text(_firstTitle), findsOneWidget);

      // Pressing the shortcut again leaves just one route to dismiss.
      await ctrl(LogicalKeyboardKey.comma);
      await ctrl(LogicalKeyboardKey.comma);
      expect(dialog, findsOneWidget);

      final close = find.descendant(
        of: dialog,
        matching: find.byType(CloseButton),
      );
      final dismiss = [
        () => tester.sendKeyEvent(LogicalKeyboardKey.escape),
        () => tester.tap(close),
        () => tester.tapAt(const Offset(8, 8)),
      ];
      for (final closeDialog in dismiss) {
        await closeDialog();
        await tester.pumpAndSettle();
        expect(dialog, findsNothing);
        expect(router.state.uri.path, '/');
        await ctrl(LogicalKeyboardKey.comma);
        expect(dialog, findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'desktop Settings and its playback menu follow the selected theme',
    (tester) async {
      await pumpMockApp(tester, size: const Size(1280, 800));
      await tester.tap(find.byKey(AppShellPage.settingsButtonKey));
      await tester.pumpAndSettle();

      final dialog = find.byType(Dialog);
      for (final (label, brightness) in [
        ('Dark', Brightness.dark),
        ('Light', Brightness.light),
      ]) {
        await tester.tap(
          find.descendant(of: dialog, matching: find.text(label)),
        );
        await tester.pumpAndSettle();
        expect(Theme.of(tester.element(dialog)).brightness, brightness);

        await tester.tap(
          find.byKey(const Key('settings_default_audio_choice')),
        );
        await tester.pumpAndSettle();
        final option = find.widgetWithText(MenuItemButton, 'Japanese');
        expect(option.hitTestable(), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(option, findsNothing);
        expect(dialog, findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'the Settings route renders a full page on desktop with working Back',
    (tester) async {
      await pumpMockApp(tester, size: const Size(1280, 800));
      final router = GoRouter.of(tester.element(find.byType(AppShellPage)));
      router.go('/settings');
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/profile/settings');
      expect(find.byType(SettingsPage), findsOneWidget);
      expect(find.text('Accounts').hitTestable(), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
      expect(find.byType(BackButton), findsOneWidget);

      // Rail gear and Ctrl+, do not stack a Settings dialog over SettingsPage.
      await tester.tap(find.byKey(AppShellPage.settingsButtonKey));
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.comma);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);

      // Escape steps back to Profile instead of trapping the branch.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/profile');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'phone Profile opens Settings in branch and Back returns to Profile',
    (tester) async {
      await pumpMockApp(tester, size: const Size(390, 640));
      final navBar = find.byKey(AppShellPage.navigationBarKey);
      await tester.tap(
        find.descendant(of: navBar, matching: find.text('Profile')),
      );
      await tester.pumpAndSettle();
      final gear = find.byKey(ProfilePage.settingsButtonKey);
      await tester.tap(gear);
      await tester.pumpAndSettle();

      expect(find.byType(SettingsPage), findsOneWidget);
      expect(navBar, findsOneWidget);
      final router = GoRouter.of(tester.element(find.byType(SettingsPage)));
      expect(router.state.uri.path, '/profile/settings');
      expect(find.byType(PageTitle), findsNothing);
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, -350),
      );
      await tester.pumpAndSettle();
      expect(find.widgetWithText(PageTitle, 'Settings'), findsOneWidget);

      // Switching tabs keeps Settings preserved in the Profile branch stack.
      await tester.tap(
        find.descendant(of: navBar, matching: find.text('Catalog')),
      );
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/');

      await tester.tap(
        find.descendant(of: navBar, matching: find.text('Profile')),
      );
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/profile/settings');
      expect(find.byType(SettingsPage), findsOneWidget);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(gear.hitTestable(), findsOneWidget);
    },
  );

  testWidgets(
    'reduced motion makes Settings, the sign-in sheet and theme change immediate',
    (tester) async {
      final dispatcher = tester.platformDispatcher;
      dispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      dispatcher.platformBrightnessTestValue = Brightness.light;
      addTearDown(dispatcher.clearAccessibilityFeaturesTestValue);
      addTearDown(dispatcher.clearPlatformBrightnessTestValue);
      await pumpMockApp(tester, size: TestWindowSizes.phone);

      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ProfilePage.settingsButtonKey));
      final settings = find.byType(SettingsPage);
      await pumpUntilVisible(tester, settings);
      final pageRoute = ModalRoute.of(tester.element(settings))!;
      expect(pageRoute.transitionDuration, Duration.zero);
      expect(pageRoute.reverseTransitionDuration, Duration.zero);
      expect(pageRoute.animation!.isCompleted, isTrue);

      final signIn = find.byKey(AnimejoyAccountSection.signInButtonKey);
      await pumpUntilVisible(tester, signIn);
      await tester.tap(signIn);
      final login = find.byKey(AnimejoyAccountSection.loginFieldKey);
      await pumpUntilVisible(tester, login);
      final sheetRoute = ModalRoute.of(tester.element(login))!;
      expect(sheetRoute.transitionDuration, Duration.zero);
      expect(sheetRoute.reverseTransitionDuration, Duration.zero);
      expect(sheetRoute.animation!.isCompleted, isTrue);
      await _tapAndSettle(tester, find.widgetWithText(TextButton, 'Cancel'));
      expect(login, findsNothing);

      final dark = find.text('Dark');
      await tester.ensureVisible(dark);
      await tester.tap(dark);
      await tester.pump();
      expect(Theme.of(tester.element(settings)).brightness, Brightness.dark);
      expect(tester.takeException(), isNull);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  for (final entry in TestWindowSizes.all.entries) {
    final sizeName = entry.key;
    final size = entry.value;

    testWidgets('catalog to downloads flow has no overflow on $sizeName', (
      tester,
    ) async {
      await pumpMockApp(tester, size: size);

      await tester.ensureVisible(find.text(_firstTitle));
      await tester.pump();
      await tester.tap(find.text(_firstTitle));
      await pumpUntilVisible(
        tester,
        find.widgetWithText(FilledButton, 'Choose source'),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);

      await _openWatchSources(tester);
      expect(tester.takeException(), isNull);

      await _tapAndSettle(tester, find.byKey(_sourceWatchButton).first);
      await pumpUntilVisible(tester, find.byKey(_firstPlayerEpisode));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.longPress(find.byKey(_firstPlayerEpisode));
      await tester.pumpAndSettle();
      await _tapAndSettle(
        tester,
        find.widgetWithText(FilledButton, 'Download 1 file · 700.00 MB'),
      );
      expect(
        find.bySemanticsLabel('File 01, Unwatched, Downloaded'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      GoRouter.of(
        tester.element(find.byType(PlayerSourceHost)),
      ).goNamed('downloads');
      await pumpUntilVisible(
        tester,
        find.byKey(const ValueKey('download_title_anime:5114')),
      );
      await tester.pumpAndSettle();

      await _tapAndSettle(
        tester,
        find.byKey(const ValueKey('download_title_anime:5114')),
      );
      if (size.width >= WindowSizeClass.expandedMinWidth) {
        expect(
          find.byKey(const ValueKey('download_episodes_list_anime:5114')),
          findsOneWidget,
        );
        expect(find.byType(BackButton), findsNothing);
      } else {
        await pumpUntilVisible(tester, find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(find.byType(BackButton), findsOneWidget);
        await _tapAndSettle(tester, find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('download_title_anime:5114')),
          findsOneWidget,
        );
      }
      expect(tester.takeException(), isNull);
    });
  }

  for (final entry in TestWindowSizes.all.entries) {
    testWidgets('catalog to streaming player flow has no overflow on '
        '${entry.key}', (tester) async {
      await pumpMockApp(tester, size: entry.value);
      await tester.ensureVisible(find.text(_firstTitle));
      await tester.pump();
      await tester.tap(find.text(_firstTitle));
      await pumpUntilVisible(
        tester,
        find.widgetWithText(FilledButton, 'Choose source'),
      );
      await tester.pumpAndSettle();

      await _openWatchSources(tester);
      expect(tester.takeException(), isNull);

      await _tapAndSettle(tester, find.byKey(_sourceWatchButton).first);
      await pumpUntilVisible(tester, find.byKey(_firstPlayerEpisode));
      await tester.pumpAndSettle();

      expect(find.text('Choose file'), findsOneWidget);
      expect(find.byKey(const ValueKey('player_episode_1')), findsOneWidget);
      expect(tester.takeException(), isNull);

      await _tapAndSettle(tester, find.byKey(_firstPlayerEpisode));
      await pumpUntilVisible(
        tester,
        find.byKey(const Key('mock_player_surface')),
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the pages under the player turn with the phone without '
      'overflow', (tester) async {
    await pumpMockApp(tester, size: TestWindowSizes.phone);
    await tester.ensureVisible(find.text(_firstTitle));
    await tester.pump();
    await tester.tap(find.text(_firstTitle));
    await pumpUntilVisible(
      tester,
      find.widgetWithText(FilledButton, 'Choose source'),
    );
    await tester.pumpAndSettle();
    await _openWatchSources(tester);
    await _tapAndSettle(tester, find.byKey(_sourceWatchButton).first);
    await pumpUntilVisible(tester, find.byKey(_firstPlayerEpisode));
    await tester.pumpAndSettle();
    await _tapAndSettle(tester, find.byKey(_firstPlayerEpisode));
    await pumpUntilVisible(
      tester,
      find.byKey(const Key('mock_player_surface')),
    );

    // The player turns the phone sideways; the pages below lay out again.
    final landscape = Size(
      TestWindowSizes.phone.height,
      TestWindowSizes.phone.width,
    );
    setTestWindowSize(tester, landscape);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const Key('player_back_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('mock_player_surface')), findsNothing);
    expect(tester.takeException(), isNull);

    setTestWindowSize(tester, TestWindowSizes.phone);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  for (final width in const [600.0, 840.0]) {
    testWidgets('side rail sections stay in reach at ${width.toInt()} dp in '
        'Russian at 2.0 text', (tester) async {
      _useRussianAtDoubleText(tester);
      await pumpMockApp(tester, size: Size(width, 900));

      expect(tester.takeException(), isNull);
      final rail = find.byKey(AppShellPage.sideRailKey);
      final railRect = tester.getRect(rail);
      for (final entry in const {
        'Каталог': '/',
        'Загрузки': '/downloads',
        'Профиль': '/profile',
      }.entries) {
        final label = entry.key;
        final section = find.descendant(
          of: rail,
          matching: find.byTooltip(label),
        );
        await tester.ensureVisible(section);
        await tester.pump();
        final rect = tester.getRect(section);
        expect(rect.left, greaterThanOrEqualTo(railRect.left), reason: label);
        expect(rect.right, lessThanOrEqualTo(railRect.right), reason: label);

        await tester.tap(section);
        await tester.pump(const Duration(milliseconds: 300));
        expect(
          GoRouter.of(tester.element(section)).state.uri.path,
          entry.value,
        );
        expect(tester.takeException(), isNull, reason: label);
      }
    });
  }

  testWidgets(
    'desktop side rail stays visible on anime details, supports Alt+Left and '
    'Mouse4 back, and hides inside the player',
    (tester) async {
      await pumpMockApp(tester, size: TestWindowSizes.desktop);
      final rail = find.byKey(AppShellPage.sideRailKey);
      expect(rail, findsOneWidget);

      await _tapAndSettle(tester, find.text(_firstTitle));
      await tester.pumpAndSettle();
      expect(rail, findsOneWidget);

      // Direct switch from an anime page into Downloads via the persistent rail,
      // then back into Catalog: the anime details page stays preserved in the
      // Catalog branch stack until Catalog is re-tapped or the iris mark is
      // clicked.
      await tester.tap(
        find.descendant(of: rail, matching: find.byTooltip('Downloads')),
      );
      await tester.pumpAndSettle();
      expect(GoRouter.of(tester.element(rail)).state.uri.path, '/downloads');

      await tester.tap(
        find.descendant(of: rail, matching: find.byTooltip('Catalog')),
      );
      await tester.pumpAndSettle();
      expect(
        GoRouter.of(tester.element(rail)).state.uri.path,
        startsWith('/anime/'),
      );

      // Re-tapping the active section resets that branch back to its root.
      await tester.tap(
        find.descendant(of: rail, matching: find.byTooltip('Catalog')),
      );
      await tester.pumpAndSettle();
      expect(GoRouter.of(tester.element(rail)).state.uri.path, '/');

      // Re-open anime details, switch to Profile, then click the iris mark:
      // the mark always returns directly to the Catalog root.
      await _tapAndSettle(tester, find.text(_firstTitle));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: rail, matching: find.byTooltip('Profile')),
      );
      await tester.pumpAndSettle();
      expect(GoRouter.of(tester.element(rail)).state.uri.path, '/profile');

      await tester.tap(find.byKey(AppShellPage.wordmarkKey));
      await tester.pumpAndSettle();
      expect(GoRouter.of(tester.element(rail)).state.uri.path, '/');

      // Open details again and navigate back with Alt+Left.
      await _tapAndSettle(tester, find.text(_firstTitle));
      await tester.pumpAndSettle();
      expect(
        GoRouter.of(tester.element(rail)).state.uri.path,
        startsWith('/anime/'),
      );
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.pumpAndSettle();
      expect(GoRouter.of(tester.element(rail)).state.uri.path, '/');

      // Open details again and navigate back with Mouse4 (back mouse button).
      await _tapAndSettle(tester, find.text(_firstTitle));
      await tester.pumpAndSettle();
      expect(
        GoRouter.of(tester.element(rail)).state.uri.path,
        startsWith('/anime/'),
      );
      final backClick = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        buttons: kBackMouseButton,
      );
      await backClick.down(const Offset(400, 300));
      await backClick.up();
      addTearDown(backClick.removePointer);
      await tester.pumpAndSettle();
      expect(GoRouter.of(tester.element(rail)).state.uri.path, '/');

      // Open details and enter the fullscreen player: player covers full width
      // and obscures the side rail.
      await _tapAndSettle(tester, find.text(_firstTitle));
      await tester.pumpAndSettle();
      await _openWatchSources(tester);
      await _tapAndSettle(tester, find.byKey(_sourceWatchButton).first);
      await pumpUntilVisible(tester, find.byKey(_firstPlayerEpisode));
      await _tapAndSettle(tester, find.byKey(_firstPlayerEpisode));
      final playerSurface = find.byKey(const Key('mock_player_surface'));
      await pumpUntilVisible(tester, playerSurface);
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byType(PlayerPage)).left, 0);
      expect(rail.hitTestable(), findsNothing);

      await tester.tap(find.byKey(const Key('player_back_button')));
      await tester.pumpAndSettle();
      expect(rail.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'mobile bottom navigation stays visible on nested pages, preserves branch '
    'stacks, resets on active tab re-tap, and hides inside the player',
    (tester) async {
      await pumpMockApp(tester, size: TestWindowSizes.phone);
      final navBar = find.byKey(AppShellPage.navigationBarKey);
      Finder tab(String label) =>
          find.descendant(of: navBar, matching: find.text(label));
      final router = GoRouter.of(tester.element(find.byType(AppShellPage)));
      expect(navBar, findsOneWidget);

      await _tapAndSettle(tester, find.text(_firstTitle));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, startsWith('/anime/'));
      expect(navBar, findsOneWidget);

      // Switch to Profile and open Settings; Catalog keeps its anime page.
      await tester.tap(tab('Profile'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ProfilePage.settingsButtonKey));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/profile/settings');
      expect(navBar, findsOneWidget);

      // Return to Catalog: still on anime details.
      await tester.tap(tab('Catalog'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, startsWith('/anime/'));
      expect(navBar, findsOneWidget);

      // Re-tapping active Catalog tab resets it to root.
      await tester.tap(tab('Catalog'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/');

      // Profile still keeps Settings until re-tapped.
      await tester.tap(tab('Profile'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/profile/settings');
      await tester.tap(tab('Profile'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/profile');

      // Enter the fullscreen player: player obscures bottom navigation.
      await tester.tap(tab('Catalog'));
      await tester.pumpAndSettle();
      await _tapAndSettle(tester, find.text(_firstTitle));
      await tester.pumpAndSettle();
      await _openWatchSources(tester);
      await _tapAndSettle(tester, find.byKey(_sourceWatchButton).first);
      await pumpUntilVisible(tester, find.byKey(_firstPlayerEpisode));
      await _tapAndSettle(tester, find.byKey(_firstPlayerEpisode));
      final playerSurface = find.byKey(const Key('mock_player_surface'));
      await pumpUntilVisible(tester, playerSurface);
      await tester.pumpAndSettle();
      expect(navBar.hitTestable(), findsNothing);

      await tester.tap(find.byKey(const Key('player_back_button')));
      await tester.pumpAndSettle();
      expect(navBar.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Escape works in anime episodes after switching tabs and does not leak '
    'while offstage',
    (tester) async {
      await pumpMockApp(tester, size: TestWindowSizes.desktop);
      final rail = find.byKey(AppShellPage.sideRailKey);

      await _tapAndSettle(tester, find.text(_firstTitle));
      await tester.pumpAndSettle();
      await _openWatchSources(tester);
      await _tapAndSettle(tester, find.byKey(_sourceWatchButton).first);
      await pumpUntilVisible(tester, find.byKey(_firstPlayerEpisode));
      await tester.pumpAndSettle();
      expect(find.byKey(AnimeDetailsPage.backFromEpisodesKey), findsOneWidget);

      // Switch to Profile via the rail: Escape while on Profile must NOT leak
      // into the offstage Catalog episodes step.
      await tester.tap(
        find.descendant(of: rail, matching: find.byTooltip('Profile')),
      );
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      // Return to Catalog via the rail: episodes are still open, and Escape
      // immediately steps back to Sources without clicking inside the page.
      await tester.tap(
        find.descendant(of: rail, matching: find.byTooltip('Catalog')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(AnimeDetailsPage.backFromEpisodesKey), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byKey(AnimeDetailsPage.backFromEpisodesKey), findsNothing);
      expect(find.byKey(AnimeDetailsPage.backToDescriptionKey), findsOneWidget);

      // Switch to Profile via Ctrl+3 (already mounted branch): Escape still
      // must NOT leak into the offstage Sources step.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit3);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      // Return to Catalog via Ctrl+1: Sources are still open and Escape steps
      // back to Overview.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(find.byKey(AnimeDetailsPage.backToDescriptionKey), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byKey(AnimeDetailsPage.backToDescriptionKey), findsNothing);

      // A further Escape from Overview returns to the Catalog root, and
      // pressing Escape on the root does nothing.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(GoRouter.of(tester.element(rail)).state.uri.path, '/');

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(GoRouter.of(tester.element(rail)).state.uri.path, '/');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Escape respects torrent search focus, ignores key repeats, closes menus '
    'first, exits unfocused catalog search, and never closes the player',
    (tester) async {
      await pumpMockApp(tester, size: TestWindowSizes.desktop);
      final rail = find.byKey(AppShellPage.sideRailKey);

      await serviceLocator<WatchProgressRepository>().save(
        WatchProgress(
          torrentKey: 'magnet-5114',
          fileIndex: 0,
          fileName: 'FMA - 01.mkv',
          magnet:
              'magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567',
          sourceTitle: 'Subs',
          position: const Duration(minutes: 5),
          duration: const Duration(minutes: 24),
          updatedAt: DateTime(2026),
          animeId: '5114',
          animeTitle: _firstTitle,
        ),
      );
      await tester.pumpAndSettle();

      // Catalog search with active IME composition: Escape must NOT exit search
      // or clear the text.
      final catalogSearch = find.byType(TextField).first;
      await tester.tap(catalogSearch);
      await tester.pumpAndSettle();
      final catalogEditable = tester.widget<EditableText>(
        find.descendant(of: catalogSearch, matching: find.byType(EditableText)),
      );
      catalogEditable.controller.value = const TextEditingValue(
        text: 'fma',
        selection: TextSelection.collapsed(offset: 3),
        composing: TextRange(start: 0, end: 3),
      );
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('search_toolbar_cancel_button')),
        findsOneWidget,
      );
      expect(catalogEditable.controller.text, 'fma');

      // Submitting search clears focus from the field; Escape still exits
      // search via the shell -> PopScope path.
      catalogEditable.controller.value = const TextEditingValue(
        text: 'fma',
        selection: TextSelection.collapsed(offset: 3),
      );
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(catalogEditable.focusNode.hasFocus, isFalse);
      expect(
        find.byKey(const Key('search_toolbar_cancel_button')),
        findsOneWidget,
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('search_toolbar_cancel_button')),
        findsNothing,
      );
      expect(GoRouter.of(tester.element(rail)).state.uri.path, '/');

      // Open AnimeDetails -> Sources, focus the torrent search field and type.
      await _tapAndSettle(tester, find.text(_firstTitle));
      await tester.pumpAndSettle();
      await _openWatchSources(tester);
      final torrentSearch = find.widgetWithText(TextField, 'Search sources');
      expect(torrentSearch, findsOneWidget);
      await tester.tap(torrentSearch);
      await tester.enterText(torrentSearch, '1080p');
      await tester.pumpAndSettle();
      final torrentEditable = tester.widget<EditableText>(
        find.descendant(of: torrentSearch, matching: find.byType(EditableText)),
      );

      // Active IME composition in torrent search: Escape keeps text & focus.
      torrentEditable.controller.value = const TextEditingValue(
        text: '1080p',
        selection: TextSelection.collapsed(offset: 5),
        composing: TextRange(start: 0, end: 5),
      );
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byKey(AnimeDetailsPage.backToDescriptionKey), findsOneWidget);
      expect(torrentEditable.controller.text, '1080p');
      expect(torrentEditable.focusNode.hasFocus, isTrue);

      // After composition finishes, Escape clears the torrent filter and
      // unfocuses without leaving Sources.
      torrentEditable.controller.value = const TextEditingValue(
        text: '1080p',
        selection: TextSelection.collapsed(offset: 5),
      );
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byKey(AnimeDetailsPage.backToDescriptionKey), findsOneWidget);
      expect(torrentEditable.controller.text, isEmpty);
      expect(torrentEditable.focusNode.hasFocus, isFalse);

      // Open Episodes, enter download selection, and open a mouse-clicked
      // MenuAnchor (`Select` presets): Escape closes ONLY the menu, keeping
      // selection active instead of cancelling selection or stepping back.
      await _tapAndSettle(tester, find.byKey(_sourceWatchButton).first);
      await pumpUntilVisible(tester, find.byKey(_firstPlayerEpisode));
      await tester.pumpAndSettle();
      expect(find.byKey(AnimeDetailsPage.backFromEpisodesKey), findsOneWidget);

      await tester.longPress(find.byKey(_firstPlayerEpisode));
      await tester.pumpAndSettle();
      final selectButton = find.widgetWithText(OutlinedButton, 'Select');
      expect(selectButton, findsOneWidget);
      await tester.tap(selectButton);
      await tester.pumpAndSettle();
      final selectAllItem = find.widgetWithText(MenuItemButton, 'Select all');
      expect(selectAllItem, findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(selectAllItem, findsNothing);
      expect(selectButton, findsOneWidget);
      expect(find.byKey(AnimeDetailsPage.backFromEpisodesKey), findsOneWidget);

      // Next Escape exits download selection (still inside Episodes).
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(selectButton, findsNothing);
      expect(find.byKey(AnimeDetailsPage.backFromEpisodesKey), findsOneWidget);

      // Hold Escape (KeyDown + pump + KeyRepeat): must step back only ONE
      // level (to Sources), never cascading to Overview or Catalog even after
      // the Sources step rebuilds.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.escape);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byKey(AnimeDetailsPage.backFromEpisodesKey), findsNothing);
      expect(find.byKey(AnimeDetailsPage.backToDescriptionKey), findsOneWidget);

      // Open Continue Watching menu on the rail while on Sources: Escape closes
      // the menu first without stepping back.
      await tester.tap(find.byKey(ContinueWatchingButton.buttonKey));
      await tester.pumpAndSettle();
      expect(find.text('FMA - 01'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('FMA - 01'), findsNothing);
      expect(find.byKey(AnimeDetailsPage.backToDescriptionKey), findsOneWidget);

      // Enter the player: Escape when windowed with no drawer open must NOT
      // close the player.
      await _tapAndSettle(tester, find.byKey(_sourceWatchButton).first);
      await pumpUntilVisible(tester, find.byKey(_firstPlayerEpisode));
      await _tapAndSettle(tester, find.byKey(_firstPlayerEpisode));
      final playerSurface = find.byKey(const Key('mock_player_surface'));
      await pumpUntilVisible(tester, playerSurface);
      await tester.pumpAndSettle();

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(playerSurface, findsOneWidget);

      await tester.tap(find.byKey(const Key('player_back_button')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Escape steps back one pushed route at a time on compact widths',
    (tester) async {
      await pumpMockApp(tester, size: const Size(500, 800));
      final router = GoRouter.of(tester.element(find.byType(AppShellPage)));

      await _tapAndSettle(tester, find.text(_firstTitle));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, startsWith('/anime/'));

      await _openWatchSources(tester);
      expect(router.state.uri.path, endsWith('/download'));

      await _tapAndSettle(tester, find.byKey(_sourceWatchButton).first);
      await pumpUntilVisible(tester, find.byKey(_firstPlayerEpisode));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/torrent/watch');

      // Episodes -> Sources.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, endsWith('/download'));

      // Sources -> AnimeDetails.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, matches(RegExp(r'^/anime/\d+$')));

      // AnimeDetails -> Catalog.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'mobile tab switch does not refocus catalog search field on return',
    (tester) async {
      await pumpMockApp(tester, size: TestWindowSizes.phone);
      final searchField = find.byType(TextField).first;
      await tester.tap(searchField);
      await tester.pumpAndSettle();
      final searchFocus = tester
          .widget<EditableText>(
            find.descendant(
              of: searchField,
              matching: find.byType(EditableText),
            ),
          )
          .focusNode;
      expect(searchFocus.hasFocus, isTrue);

      final navBar = find.byKey(AppShellPage.navigationBarKey);
      await tester.tap(
        find.descendant(of: navBar, matching: find.text('Downloads')),
      );
      await tester.pumpAndSettle();
      expect(searchFocus.hasFocus, isFalse);

      await tester.tap(
        find.descendant(of: navBar, matching: find.text('Catalog')),
      );
      await tester.pumpAndSettle();
      expect(searchFocus.hasFocus, isFalse);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'desktop side rail hosts Continue Watching once and opens its menu from '
    'any section',
    (tester) async {
      await pumpMockApp(tester, size: TestWindowSizes.desktop);
      final rail = find.byKey(AppShellPage.sideRailKey);
      final continueButton = find.byKey(ContinueWatchingButton.buttonKey);
      expect(continueButton, findsNothing);

      await serviceLocator<WatchProgressRepository>().save(
        WatchProgress(
          torrentKey: 'magnet-5114',
          fileIndex: 0,
          fileName: 'FMA - 01.mkv',
          magnet:
              'magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567',
          sourceTitle: 'Subs',
          position: const Duration(minutes: 5),
          duration: const Duration(minutes: 24),
          updatedAt: DateTime(2026),
          animeId: '5114',
          animeTitle: _firstTitle,
        ),
      );
      await tester.pumpAndSettle();

      // Hosted once in the rail, not duplicated in the catalog search toolbar.
      expect(continueButton, findsOneWidget);
      expect(
        find.descendant(of: rail, matching: continueButton),
        findsOneWidget,
      );
      final poster = find.byKey(ContinueWatchingRail.posterKey('anime:5114'));
      expect(poster, findsOneWidget);

      // Still reachable after switching to Downloads and opens cleanly.
      await tester.tap(
        find.descendant(of: rail, matching: find.byTooltip('Downloads')),
      );
      await tester.pumpAndSettle();
      expect(GoRouter.of(tester.element(rail)).state.uri.path, '/downloads');

      await tester.tap(continueButton);
      await tester.pumpAndSettle();
      expect(find.text(_firstTitle), findsOneWidget);

      // Playback ticks that keep history non-empty must not rebuild the shell
      // on desktop or after resizing down to compact.
      final railBefore = tester.widget(rail);
      await serviceLocator<WatchProgressRepository>().save(
        WatchProgress(
          torrentKey: 'magnet-5114',
          fileIndex: 0,
          fileName: 'FMA - 01.mkv',
          magnet:
              'magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567',
          sourceTitle: 'Subs',
          position: const Duration(minutes: 6),
          duration: const Duration(minutes: 24),
          updatedAt: DateTime(2026, 1, 2),
          animeId: '5114',
          animeTitle: _firstTitle,
        ),
      );
      await tester.pump();
      expect(identical(tester.widget(rail), railBefore), isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      setTestWindowSize(tester, TestWindowSizes.phone);
      await tester.pumpAndSettle();
      final barBefore = tester.widget(
        find.byKey(AppShellPage.navigationBarKey),
      );
      await serviceLocator<WatchProgressRepository>().save(
        WatchProgress(
          torrentKey: 'magnet-5114',
          fileIndex: 0,
          fileName: 'FMA - 01.mkv',
          magnet:
              'magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567',
          sourceTitle: 'Subs',
          position: const Duration(minutes: 7),
          duration: const Duration(minutes: 24),
          updatedAt: DateTime(2026, 1, 3),
          animeId: '5114',
          animeTitle: _firstTitle,
        ),
      );
      await tester.pump();
      expect(
        identical(
          tester.widget(find.byKey(AppShellPage.navigationBarKey)),
          barBefore,
        ),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'resizing across 600 dp preserves Settings page and dismisses Settings dialog',
    (tester) async {
      await pumpMockApp(tester, size: TestWindowSizes.phone);
      final navBar = find.byKey(AppShellPage.navigationBarKey);
      final router = GoRouter.of(tester.element(find.byType(AppShellPage)));

      await tester.tap(
        find.descendant(of: navBar, matching: find.text('Profile')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ProfilePage.settingsButtonKey));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/profile/settings');

      // Resize to desktop: SettingsPage stays open and rail gear does not stack
      // a dialog on top.
      setTestWindowSize(tester, TestWindowSizes.desktop);
      await tester.pumpAndSettle();
      expect(find.byType(SettingsPage), findsOneWidget);
      expect(find.byKey(AppShellPage.sideRailKey), findsOneWidget);
      await tester.tap(find.byKey(AppShellPage.settingsButtonKey));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);

      // Back returns to Profile; opening the desktop Settings dialog and
      // resizing back to phone keeps it cleanly dismissible.
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/profile');

      await tester.tap(find.byKey(AppShellPage.settingsButtonKey));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget);
      setTestWindowSize(tester, TestWindowSizes.phone);
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.byType(CloseButton),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'direct /user/:id route stays in Catalog branch with working Back',
    (tester) async {
      await pumpMockApp(tester, size: TestWindowSizes.desktop);
      final router = GoRouter.of(tester.element(find.byType(AppShellPage)));

      router.go('/user/9001');
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/user/9001');
      expect(find.byType(BackButton), findsOneWidget);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'notched landscape rail strips left padding from content and reports full '
    'rail width',
    (tester) async {
      const leftNotch = 59.0;
      tester.view.padding = const FakeViewPadding(left: leftNotch);
      addTearDown(tester.view.resetPadding);

      await pumpMockApp(tester, size: const Size(844, 390));
      final rail = find.byKey(AppShellPage.sideRailKey);
      expect(rail, findsOneWidget);
      expect(
        tester.getRect(rail).width,
        closeTo(DesktopSideRail.width + leftNotch, 0.01),
      );

      final contentContext = tester.element(find.byType(CatalogShowcaseView));
      expect(MediaQuery.paddingOf(contentContext).left, 0);
      expect(
        DesktopRailScope.railWidthOf(contentContext),
        closeTo(DesktopSideRail.width + leftNotch, 0.01),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'notched landscape rail in RTL strips right padding from content and '
    'reports full rail width',
    (tester) async {
      const rightNotch = 59.0;
      setTestWindowSize(tester, const Size(844, 390));
      tester.view.padding = const FakeViewPadding(right: rightNotch);
      addTearDown(tester.view.resetPadding);

      final router = GoRouter(
        initialLocation: '/',
        routes: [
          StatefulShellRoute.indexedStack(
            builder: (context, state, navigationShell) =>
                AppShellPage(navigationShell: navigationShell),
            branches: [
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/',
                    builder: (context, state) => const Scaffold(
                      body: SizedBox.expand(key: Key('rtl_shell_content')),
                    ),
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/downloads',
                    builder: (context, state) => const Scaffold(),
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/profile',
                    builder: (context, state) => const Scaffold(),
                  ),
                ],
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: router,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) =>
              Directionality(textDirection: TextDirection.rtl, child: child!),
        ),
      );
      await tester.pumpAndSettle();

      final rail = find.byKey(AppShellPage.sideRailKey);
      expect(rail, findsOneWidget);
      expect(
        tester.getRect(rail).width,
        closeTo(DesktopSideRail.width + rightNotch, 0.01),
      );
      expect(tester.getRect(rail).right, closeTo(844, 0.01));

      final contentContext = tester.element(
        find.byKey(const Key('rtl_shell_content')),
      );
      expect(MediaQuery.paddingOf(contentContext).right, 0);
      expect(
        DesktopRailScope.railWidthOf(contentContext),
        closeTo(DesktopSideRail.width + rightNotch, 0.01),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'phone bottom tabs strip bottom padding and keyboard viewInsets from '
    'root and pushed pages without double-shrinking',
    (tester) async {
      const bottomInset = 34.0;
      const keyboardHeight = 300.0;
      tester.view.padding = const FakeViewPadding(bottom: bottomInset);
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewInsets);

      await pumpMockApp(tester, size: const Size(390, 844));
      final navBar = find.byKey(AppShellPage.navigationBarKey);
      expect(navBar, findsOneWidget);
      expect(tester.getRect(navBar).height, closeTo(56 + bottomInset, 0.01));

      // Root catalog sees zero bottom padding (consumed by MobileBottomTabs).
      expect(
        MediaQuery.paddingOf(
          tester.element(find.byType(CatalogShowcaseView)),
        ).bottom,
        0,
      );

      // Push AnimeDetails -> WatchSources and open the soft keyboard inside
      // "Search sources": Scaffold strips viewInsets once, not twice.
      await _tapAndSettle(tester, find.text(_firstTitle));
      await tester.pumpAndSettle();
      await _openWatchSources(tester);
      expect(
        MediaQuery.paddingOf(
          tester.element(find.byType(WatchSourcesPage)),
        ).bottom,
        0,
      );

      await tester.tap(find.widgetWithText(TextField, 'Search sources'));
      tester.view.viewInsets = const FakeViewPadding(bottom: keyboardHeight);
      await tester.pumpAndSettle();

      final sourcesContext = tester.element(find.byType(WatchSourcesPage));
      expect(MediaQuery.viewInsetsOf(sourcesContext).bottom, 0);
      expect(tester.getRect(navBar).bottom, closeTo(844, 0.01));
      expect(tester.takeException(), isNull);

      // Close keyboard, open PlayerSourcePage, and enter selection: the sticky
      // DownloadSelectionFooter sits flush on MobileBottomTabs with no extra
      // 34 dp SafeArea gap.
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await _tapAndSettle(tester, find.byKey(_sourceWatchButton).first);
      await pumpUntilVisible(tester, find.byKey(_firstPlayerEpisode));
      await tester.pumpAndSettle();

      await tester.longPress(find.byKey(_firstPlayerEpisode));
      await tester.pumpAndSettle();
      final footer = find.byType(DownloadSelectionFooter);
      expect(footer, findsOneWidget);
      expect(
        MediaQuery.paddingOf(
          tester.element(find.byType(PlayerSourcePage)),
        ).bottom,
        0,
      );
      expect(
        tester.getRect(footer).bottom,
        closeTo(tester.getRect(navBar).top, 1.0),
      );

      // Landscape phone with soft keyboard does not double-shrink or overflow.
      setTestWindowSize(tester, const Size(844, 390));
      tester.view.viewInsets = const FakeViewPadding(bottom: 220);
      await tester.pumpAndSettle();
      expect(
        MediaQuery.viewInsetsOf(
          tester.element(find.byType(PlayerSourcePage)),
        ).bottom,
        0,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'system Back pops within the active branch and stops at its root without '
    'popping offstage branches',
    (tester) async {
      await pumpMockApp(tester, size: TestWindowSizes.phone);
      final navBar = find.byKey(AppShellPage.navigationBarKey);
      final router = GoRouter.of(tester.element(find.byType(AppShellPage)));

      // Push AnimeDetails inside Catalog, then switch to Profile and push
      // Settings.
      await _tapAndSettle(tester, find.text(_firstTitle));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, startsWith('/anime/'));

      await tester.tap(
        find.descendant(of: navBar, matching: find.text('Profile')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ProfilePage.settingsButtonKey));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/profile/settings');

      // First system Back pops Settings -> Profile.
      expect(await router.routerDelegate.popRoute(), isTrue);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/profile');

      // Second system Back at Profile root stays on Profile without popping
      // Catalog's offstage stack or switching tabs.
      await router.routerDelegate.popRoute();
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/profile');

      // Catalog's offstage AnimeDetails stack is untouched.
      await tester.tap(
        find.descendant(of: navBar, matching: find.text('Catalog')),
      );
      await tester.pumpAndSettle();
      expect(router.state.uri.path, startsWith('/anime/'));

      // Popping Catalog back to its root leaves all branches at root, so a
      // further system Back returns false (hands off to the OS).
      expect(await router.routerDelegate.popRoute(), isTrue);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/');
      expect(await router.routerDelegate.popRoute(), isFalse);
      expect(router.state.uri.path, '/');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'pushed phone pages place SnackBars above MobileBottomTabs and modal '
    'sheets cover the tab bar',
    (tester) async {
      await pumpMockApp(tester, size: TestWindowSizes.phone);
      final navBar = find.byKey(AppShellPage.navigationBarKey);

      await tester.tap(
        find.descendant(of: navBar, matching: find.text('Profile')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ProfilePage.settingsButtonKey));
      await tester.pumpAndSettle();

      final settingsContext = tester.element(find.byType(SettingsPage));
      ScaffoldMessenger.of(
        settingsContext,
      ).showSnackBar(const SnackBar(content: Text('Saved')));
      await tester.pumpAndSettle();

      final snackBar = find.byType(SnackBar);
      expect(snackBar, findsOneWidget);
      expect(
        tester.getRect(snackBar).bottom,
        lessThanOrEqualTo(tester.getRect(navBar).top + 0.5),
      );

      // Opening an adaptive modal sheet (AnimeJoy sign-in) covers the bottom
      // navigation bar completely.
      final signIn = find.byKey(AnimejoyAccountSection.signInButtonKey);
      await tester.ensureVisible(signIn);
      await tester.pumpAndSettle();
      await tester.tap(signIn);
      await tester.pumpAndSettle();
      expect(find.byKey(AnimejoyAccountSection.loginFieldKey), findsOneWidget);
      expect(navBar.hitTestable(), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'rail Continue Watching caps at 3 posters with +N overflow, supports '
    '1-click resume, right-click menu, and collapses on short windows',
    (tester) async {
      await pumpMockApp(tester, size: TestWindowSizes.desktop);
      final rail = find.byKey(AppShellPage.sideRailKey);
      final repo = serviceLocator<WatchProgressRepository>();
      for (var i = 1; i <= 5; i++) {
        await repo.save(
          WatchProgress(
            torrentKey: 'magnet-$i',
            fileIndex: 0,
            fileName: 'Anime $i - 01.mkv',
            magnet:
                'magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef0123456$i',
            sourceTitle: 'Subs',
            position: const Duration(minutes: 5),
            duration: const Duration(minutes: 24),
            updatedAt: DateTime(2026, 1, i),
            animeId: '$i',
            animeTitle: 'Title $i',
          ),
        );
      }
      await tester.pumpAndSettle();

      // Shows newest 3 posters (5, 4, 3) plus "+2" overflow trigger.
      expect(
        find.byKey(ContinueWatchingRail.posterKey('anime:5')),
        findsOneWidget,
      );
      expect(
        find.byKey(ContinueWatchingRail.posterKey('anime:4')),
        findsOneWidget,
      );
      expect(
        find.byKey(ContinueWatchingRail.posterKey('anime:3')),
        findsOneWidget,
      );
      expect(
        find.byKey(ContinueWatchingRail.posterKey('anime:2')),
        findsNothing,
      );
      expect(
        find.descendant(of: rail, matching: find.text('+2')),
        findsOneWidget,
      );

      // Right-click on a poster opens the context menu and removes it.
      final poster5 = find.byKey(ContinueWatchingRail.posterKey('anime:5'));
      await tester.tap(poster5, buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();
      expect(find.text('Open anime'), findsOneWidget);
      await tester.tap(find.text('Remove from list'));
      await tester.pumpAndSettle();
      expect(poster5, findsNothing);
      expect(
        find.descendant(of: rail, matching: find.text('+1')),
        findsOneWidget,
      );

      // Left-click on a poster resumes playback directly in 1 click.
      final poster4 = find.byKey(ContinueWatchingRail.posterKey('anime:4'));
      await tester.tap(poster4);
      final playerSurface = find.byKey(const Key('mock_player_surface'));
      await pumpUntilVisible(tester, playerSurface);
      await tester.pumpAndSettle();
      expect(playerSurface, findsOneWidget);
      await tester.tap(find.byKey(const Key('player_back_button')));
      await tester.pumpAndSettle();
      expect(playerSurface, findsNothing);

      // Short window collapses posters to the single history icon button.
      setTestWindowSize(tester, const Size(844, 390));
      await tester.pumpAndSettle();
      expect(poster4, findsNothing);
      expect(
        find.descendant(
          of: rail,
          matching: find.byKey(ContinueWatchingButton.buttonKey),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'desktop side rail tooltips open to the right and switch warmly between '
    'items',
    (tester) async {
      await pumpMockApp(tester, size: TestWindowSizes.desktop);
      final rail = find.byKey(AppShellPage.sideRailKey);
      final railRect = tester.getRect(rail);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer();
      addTearDown(mouse.removePointer);

      final downloads = find.descendant(
        of: rail,
        matching: find.byTooltip('Downloads'),
      );
      final profile = find.descendant(
        of: rail,
        matching: find.byTooltip('Profile'),
      );

      await mouse.moveTo(tester.getCenter(downloads));
      await tester.pump(const Duration(milliseconds: 360));
      await tester.pumpAndSettle();
      final downloadsLabel = find.text('Downloads');
      expect(downloadsLabel, findsOneWidget);
      expect(tester.getRect(downloadsLabel).left, greaterThan(railRect.right));

      // Moving directly to an adjacent rail item switches immediately (warm).
      await mouse.moveTo(tester.getCenter(profile));
      await tester.pump();
      expect(find.text('Profile'), findsOneWidget);
      expect(
        tester.getRect(find.text('Profile')).left,
        greaterThan(railRect.right),
      );

      await mouse.moveTo(const Offset(500, 500));
      await tester.pumpAndSettle();
      expect(find.text('Profile'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('bottom tabs show whole words at 320 dp in Russian at 2.0 '
      'text', (tester) async {
    _useRussianAtDoubleText(tester);
    await pumpMockApp(tester, size: const Size(320, 720));

    final bar = find.byKey(AppShellPage.navigationBarKey);
    for (final entry in const {
      'Каталог': '/',
      'Загрузки': '/downloads',
      'Профиль': '/profile',
    }.entries) {
      final label = entry.key;
      final text = find.descendant(of: bar, matching: find.text(label));
      final paragraph = tester.renderObject<RenderParagraph>(text);
      expect(paragraph.didExceedMaxLines, isFalse, reason: label);
      final tab = find.ancestor(of: text, matching: find.byType(InkWell));
      expect(tab.hitTestable(), findsOneWidget);
      await tester.tap(tab);
      await tester.pumpAndSettle();
      expect(GoRouter.of(tester.element(tab)).state.uri.path, entry.value);
    }
    expect(tester.takeException(), isNull);
  });

  for (final size in [TestWindowSizes.phone, TestWindowSizes.desktop]) {
    testWidgets('catalog applies filters at ${size.width.toInt()} dp', (
      tester,
    ) async {
      await pumpMockApp(tester, size: size);
      await tester.tap(
        size.width < 600
            ? find.byTooltip('Filter & sort')
            : find.text('Filter & sort'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Movie'));
      await tester.tap(find.widgetWithText(FilledButton, 'Show'));
      await tester.pumpAndSettle();
      final bloc = tester
          .element(find.byType(AnimeListView))
          .read<AnimeListBloc>();
      expect(bloc.state.filters.kinds, {AnimeKindFilter.movie});
      expect(find.text('Movie'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
