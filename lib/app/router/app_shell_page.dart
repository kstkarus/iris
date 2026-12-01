import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'package:iris/app/router/desktop_side_rail.dart';
import 'package:iris/app/router/mobile_bottom_tabs.dart';
import 'package:iris/app/router/shell_back_scope.dart';
import 'package:iris/entities/watch_progress/presentation/watch_progress_cubit.dart';
import 'package:iris/features/anime_details/domain/repositories/anime_details_repository.dart';
import 'package:iris/features/app_update/presentation/widgets/update_notice.dart';
import 'package:iris/features/downloads/presentation/cubit/download_activity_cubit.dart';
import 'package:iris/features/settings/presentation/widgets/settings_dialog.dart';
import 'package:iris/l10n/generated/app_localizations.dart';
import 'package:iris/shared/navigation/branch_navigation.dart';
import 'package:iris/shared/widgets/adaptive/desktop_rail_scope.dart';
import 'package:iris/shared/widgets/adaptive/window_size_class.dart';

const _downloadsBranchIndex = 1;

const _branchRoutePrefixes = [
  '',
  downloadsBranchRoutePrefix,
  profileBranchRoutePrefix,
];

const _sectionKeys = [
  LogicalKeyboardKey.digit1,
  LogicalKeyboardKey.digit2,
  LogicalKeyboardKey.digit3,
];

/// Top-level adaptive shell hosting the app's three stateful navigation
/// branches across all non-player routes.
///
/// * compact (`< 600 dp`): persistent bottom navigation bar across every branch
///   and its nested pages;
/// * medium and wider (`>= 600 dp`): persistent left side rail with the app's
///   mark, sections (`Ctrl+1…3`), Continue Watching when history exists, and a
///   Settings dialog trigger (`Ctrl+,`).
class AppShellPage extends StatefulWidget {
  const AppShellPage({
    required this.navigationShell,
    this.location,
    this.detailsRepository,
    super.key,
  });

  static const navigationBarKey = Key('app_shell_navigation_bar');
  static const sideRailKey = Key('app_shell_side_rail');
  static const wordmarkKey = Key('app_shell_wordmark');
  static const settingsButtonKey = Key('app_shell_settings_button');
  static const downloadsSignalKey = Key('app_shell_downloads_signal');
  static const _contentSlotKey = ValueKey('app_shell_content');

  final StatefulNavigationShell navigationShell;
  final String? location;
  final AnimeDetailsRepository? detailsRepository;

  @override
  State<AppShellPage> createState() => _AppShellPageState();
}

class _AppShellPageState extends State<AppShellPage> {
  bool _settingsOpen = false;

  void _selectBranch(int index) {
    final shell = widget.navigationShell;
    shell.goBranch(index, initialLocation: index == shell.currentIndex);
  }

  void _goHome() {
    widget.navigationShell.goBranch(0, initialLocation: true);
  }

  bool get _isSettingsLocation {
    final path = widget.location ?? GoRouter.maybeOf(context)?.state.uri.path;
    return path == '/settings' || path == '/profile/settings';
  }

  Future<void> _openSettings() async {
    if (_settingsOpen || _isSettingsLocation) return;
    _settingsOpen = true;
    try {
      await showSettingsDialog(context);
    } finally {
      _settingsOpen = false;
    }
  }

  void _handleBack() {
    if (ModalRoute.of(context)?.isCurrent != true) return;
    final focusContext = FocusManager.instance.primaryFocus?.context;
    final openMenu = focusContext == null
        ? null
        : MenuController.maybeOf(focusContext);
    if (openMenu != null && openMenu.isOpen) {
      openMenu.close();
      return;
    }
    unawaited(
      Router.of(context).routerDelegate.popRoute().then((handled) {
        if (!handled) Tooltip.dismissAllToolTips();
      }),
    );
  }

  bool _isRouteCurrent() => ModalRoute.of(context)?.isCurrent == true;

  @override
  Widget build(BuildContext context) {
    final compact = WindowSizeClass.of(context).isCompact;
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final railStartInset = compact
        ? 0.0
        : (isRtl
              ? MediaQuery.paddingOf(context).right
              : MediaQuery.paddingOf(context).left);
    final navigationShell = widget.navigationShell;
    final selectedIndex = navigationShell.currentIndex;
    final routePrefix =
        selectedIndex >= 0 && selectedIndex < _branchRoutePrefixes.length
        ? _branchRoutePrefixes[selectedIndex]
        : '';
    final l10n = AppLocalizations.of(context);
    final labels = [
      l10n.navigationCatalog,
      l10n.navigationDownloads,
      l10n.navigationProfile,
    ];
    final showDownloadsSignal =
        selectedIndex != _downloadsBranchIndex &&
        context.select<DownloadActivityCubit?, bool>(
          (cubit) => cubit?.state ?? false,
        );
    final signalIndex = showDownloadsSignal ? _downloadsBranchIndex : null;
    final hasWatchProgressCubit = context.select<WatchProgressCubit?, bool>(
      (cubit) => cubit != null,
    );

    return ShellBranchScope(
      routePrefix: routePrefix,
      child: CallbackShortcuts(
        bindings: compact
            ? const {}
            : {
                for (final (index, key) in _sectionKeys.indexed)
                  SingleActivator(
                    key,
                    control: true,
                    includeRepeats: false,
                  ): () =>
                      _selectBranch(index),
                const SingleActivator(
                  LogicalKeyboardKey.comma,
                  control: true,
                  includeRepeats: false,
                ): _openSettings,
              },
        child: ShellBackScope(
          isRouteCurrent: _isRouteCurrent,
          onBack: _handleBack,
          child: DesktopRailScope(
            hostsContinueWatching: !compact && hasWatchProgressCubit,
            railWidth: compact ? 0 : DesktopSideRail.width + railStartInset,
            child: Scaffold(
              body: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!compact)
                    DesktopSideRail(
                      key: AppShellPage.sideRailKey,
                      wordmarkKey: AppShellPage.wordmarkKey,
                      downloadsSignalKey: AppShellPage.downloadsSignalKey,
                      settingsButtonKey: AppShellPage.settingsButtonKey,
                      appName: l10n.appName,
                      labels: labels,
                      selectedIndex: selectedIndex,
                      signalIndex: signalIndex,
                      downloadsSignalLabel: l10n.navigationDownloadsActive,
                      detailsRepository: widget.detailsRepository,
                      onHome: _goHome,
                      onSelected: _selectBranch,
                      onOpenSettings: _openSettings,
                    ),
                  Expanded(
                    key: AppShellPage._contentSlotKey,
                    child: Builder(
                      builder: (bodyContext) => MediaQuery.removePadding(
                        context: bodyContext,
                        removeLeft: !compact && !isRtl,
                        removeRight: !compact && isRtl,
                        child: Semantics(
                          container: !compact,
                          explicitChildNodes: !compact,
                          child: UpdateNotice(child: navigationShell),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              bottomNavigationBar: compact
                  ? MobileBottomTabs(
                      key: AppShellPage.navigationBarKey,
                      downloadsSignalKey: AppShellPage.downloadsSignalKey,
                      labels: labels,
                      selectedIndex: selectedIndex,
                      signalIndex: signalIndex,
                      downloadsSignalLabel: l10n.navigationDownloadsActive,
                      onSelected: _selectBranch,
                    )
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}
