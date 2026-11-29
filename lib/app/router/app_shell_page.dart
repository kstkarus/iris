import 'dart:async';

import 'package:flutter/gestures.dart' show PointerDeviceKind, kBackMouseButton;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'package:iris/entities/watch_progress/presentation/watch_progress_cubit.dart';
import 'package:iris/features/anime_details/domain/repositories/anime_details_repository.dart';
import 'package:iris/features/anime_list/presentation/widgets/continue_watching_button.dart';
import 'package:iris/features/anime_list/presentation/widgets/continue_watching_row.dart';
import 'package:iris/features/app_update/presentation/widgets/update_notice.dart';
import 'package:iris/features/downloads/presentation/cubit/download_activity_cubit.dart';
import 'package:iris/features/settings/presentation/widgets/settings_dialog.dart';
import 'package:iris/features/settings/presentation/widgets/settings_icon_button.dart';
import 'package:iris/l10n/generated/app_localizations.dart';
import 'package:iris/shared/haptics/app_haptics.dart';
import 'package:iris/shared/utils/desktop_platform.dart';
import 'package:iris/shared/utils/motion_duration.dart';
import 'package:iris/shared/widgets/active_layer.dart';
import 'package:iris/shared/widgets/adaptive/desktop_rail_scope.dart';
import 'package:iris/shared/widgets/adaptive/window_size_class.dart';
import 'package:iris/shared/widgets/dither_transition.dart';
import 'package:iris/shared/widgets/modal_escape_guard.dart';
import 'package:iris/shared/widgets/pixel_icon.dart';
import 'package:iris/shared/widgets/search_field.dart';
import 'package:iris/shared/widgets/signal_badge.dart';

export 'package:iris/shared/widgets/adaptive/desktop_rail_scope.dart';

/// Persistent desktop wrapper around the app's routes (except the fullscreen
/// player): keeps the left side rail mounted across detail subpages on medium
/// and wider windows while leaving compact phone layouts untouched.
class DesktopRailShell extends StatefulWidget {
  const DesktopRailShell({
    required this.location,
    required this.child,
    this.shellNavigatorKey,
    this.branchShell,
    this.detailsRepository,
    super.key,
  });

  final String location;
  final Widget child;
  final GlobalKey<NavigatorState>? shellNavigatorKey;
  final StatefulNavigationShell? Function()? branchShell;
  final AnimeDetailsRepository? detailsRepository;

  @override
  State<DesktopRailShell> createState() => _DesktopRailShellState();
}

class _DesktopRailShellState extends State<DesktopRailShell> {
  int _selectedIndex = 0;
  bool _settingsOpen = false;

  @override
  void initState() {
    super.initState();
    _syncBranchFromLocation(widget.location);
  }

  @override
  void didUpdateWidget(covariant DesktopRailShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.location != widget.location) {
      _syncBranchFromLocation(widget.location);
    }
  }

  void _syncBranchFromLocation(String location) {
    final index = _branchIndexForLocation(location);
    if (index != null) _selectedIndex = index;
  }

  void _selectBranch(int index) {
    setState(() => _selectedIndex = index);
    final shell = widget.branchShell?.call();
    final hasPushedSubpage = widget.shellNavigatorKey?.currentState?.canPop();
    if (shell != null && hasPushedSubpage != true) {
      shell.goBranch(index, initialLocation: index == shell.currentIndex);
      return;
    }
    GoRouter.of(context).go(_branchPaths[index]);
  }

  void _goHome() {
    setState(() => _selectedIndex = 0);
    final shell = widget.branchShell?.call();
    final hasPushedSubpage = widget.shellNavigatorKey?.currentState?.canPop();
    if (shell != null && hasPushedSubpage != true) {
      shell.goBranch(0, initialLocation: true);
      return;
    }
    GoRouter.of(context).go(_branchPaths[0]);
  }

  Future<void> _openSettings() async {
    if (_settingsOpen || widget.location == '/settings') return;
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
    return CallbackShortcuts(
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
      child: _ShellBackScope(
        isRouteCurrent: _isRouteCurrent,
        onBack: _handleBack,
        child: compact
            ? widget.child
            : _DesktopRailFrame(
                selectedIndex: _selectedIndex,
                onSelected: _selectBranch,
                onHome: _goHome,
                onOpenSettings: _openSettings,
                detailsRepository: widget.detailsRepository,
                child: widget.child,
              ),
      ),
    );
  }
}

const _branchPaths = ['/', '/downloads', '/profile'];

int? _branchIndexForLocation(String location) {
  if (location == '/downloads' || location.startsWith('/downloads/')) return 1;
  if (location == '/profile' ||
      location.startsWith('/profile/') ||
      location.startsWith('/user/')) {
    return 2;
  }
  if (location == '/' ||
      location.startsWith('/anime/') ||
      location.startsWith('/character/') ||
      location.startsWith('/torrent/')) {
    return 0;
  }
  return null;
}

bool _showsMobileBottomTabs(String? path) =>
    path == null ||
    path == '/' ||
    path == '/downloads' ||
    path == '/downloads/title' ||
    path == '/profile';

bool _isEditableTextContext(BuildContext? context) {
  if (context == null) return false;
  if (context.widget is EditableText) return true;
  return context.findAncestorWidgetOfExactType<EditableText>() != null;
}

/// Handles shell-level back navigation (`Alt+Left`, `Escape`, and `Mouse4`)
/// without intercepting key repeats, active IME/text editing, or overlays above
/// the shell route.
class _ShellBackScope extends StatelessWidget {
  const _ShellBackScope({
    required this.child,
    this.onBack,
    this.isRouteCurrent,
  });

  final Widget child;
  final VoidCallback? onBack;
  final bool Function()? isRouteCurrent;

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    final back = onBack;
    if (back == null || event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    if (isRouteCurrent != null && !isRouteCurrent!()) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowLeft &&
        keyboard.isAltPressed &&
        !keyboard.isControlPressed &&
        !keyboard.isMetaPressed &&
        !keyboard.isShiftPressed &&
        !_isEditableTextContext(FocusManager.instance.primaryFocus?.context)) {
      back();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape &&
        !keyboard.isAltPressed &&
        !keyboard.isControlPressed &&
        !keyboard.isMetaPressed &&
        !keyboard.isShiftPressed) {
      final editable = focusedEditableTextState();
      if (editable != null) {
        if (editable.currentTextEditingValue.composing.isValid) {
          return KeyEventResult.skipRemainingHandlers;
        }
        FocusManager.instance.primaryFocus?.unfocus();
        return KeyEventResult.handled;
      }
      back();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final back = onBack;
    return FocusScope(
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: back == null
            ? null
            : (event) {
                if (event.kind == PointerDeviceKind.mouse &&
                    (event.buttons & kBackMouseButton) != 0) {
                  back();
                }
              },
        child: child,
      ),
    );
  }
}

/// Keeps each shell branch mounted in an [IndexedStack] while isolating
/// offstage branches from focus/shortcuts and restoring the active branch's
/// focus scope when switching tabs.
class BranchFocusStack extends StatefulWidget {
  const BranchFocusStack({
    required this.currentIndex,
    required this.children,
    super.key,
  });

  final int currentIndex;
  final List<Widget> children;

  @override
  State<BranchFocusStack> createState() => _BranchFocusStackState();
}

class _BranchFocusStackState extends State<BranchFocusStack> {
  late final List<FocusScopeNode> _scopes = [
    for (var i = 0; i < widget.children.length; i++)
      FocusScopeNode(debugLabel: 'shellBranch_$i'),
  ];
  bool _focusRestoreScheduled = false;

  @override
  void didUpdateWidget(covariant BranchFocusStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    while (_scopes.length < widget.children.length) {
      _scopes.add(FocusScopeNode(debugLabel: 'shellBranch_${_scopes.length}'));
    }
    while (_scopes.length > widget.children.length) {
      _scopes.removeLast().dispose();
    }
    if (oldWidget.currentIndex != widget.currentIndex) {
      _scheduleFocusRestore();
    }
  }

  void _scheduleFocusRestore() {
    if (_focusRestoreScheduled) return;
    _focusRestoreScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _restoreActiveBranchFocus();
    });
  }

  void _restoreActiveBranchFocus() {
    _focusRestoreScheduled = false;
    if (!mounted) return;
    if (ModalRoute.of(context)?.isCurrent != true) return;
    final index = widget.currentIndex;
    if (index < 0 || index >= _scopes.length) return;
    final scope = _scopes[index];
    if (!scope.canRequestFocus) return;
    if (!isDesktopPlatformFor(Theme.of(context).platform)) {
      FocusNode leaf = scope;
      while (leaf is FocusScopeNode && leaf.focusedChild != null) {
        leaf = leaf.focusedChild!;
      }
      if (_isEditableTextContext(leaf.context)) {
        (leaf.enclosingScope ?? scope).requestScopeFocus();
        return;
      }
    }
    scope.requestFocus();
  }

  @override
  void dispose() {
    for (final scope in _scopes) {
      scope.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IndexedStack(
      index: widget.currentIndex,
      children: [
        for (var i = 0; i < widget.children.length; i++)
          _BranchScopeSlot(
            isActive: i == widget.currentIndex,
            scope: _scopes[i],
            child: widget.children[i],
          ),
      ],
    );
  }
}

class _BranchScopeSlot extends StatelessWidget {
  const _BranchScopeSlot({
    required this.isActive,
    required this.scope,
    required this.child,
  });

  final bool isActive;
  final FocusScopeNode scope;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Offstage(
      offstage: !isActive,
      child: TickerMode(
        enabled: isActive,
        child: FocusScope(
          node: scope,
          canRequestFocus: isActive,
          skipTraversal: !isActive,
          descendantsAreFocusable: isActive,
          descendantsAreTraversable: isActive,
          child: child,
        ),
      ),
    );
  }
}

/// Top-level shell with adaptive navigation.
///
/// * compact: a row of text tabs along the bottom edge;
/// * medium and wider: a persistent left side rail with the app's mark,
///   sections (`Ctrl+1…3`), Continue Watching when history exists, and
///   Settings (`Ctrl+,`). When hosted inside [DesktopRailShell], the rail is
///   already rendered above this shell so subpages keep it mounted.
class AppShellPage extends StatefulWidget {
  const AppShellPage({required this.navigationShell, this.location, super.key});

  static const navigationBarKey = Key('app_shell_navigation_bar');
  static const sideRailKey = Key('app_shell_side_rail');
  static const wordmarkKey = Key('app_shell_wordmark');
  static const settingsButtonKey = Key('app_shell_settings_button');
  static const downloadsSignalKey = Key('app_shell_downloads_signal');

  final StatefulNavigationShell navigationShell;
  final String? location;

  @override
  State<AppShellPage> createState() => _AppShellPageState();
}

class _AppShellPageState extends State<AppShellPage> {
  void _select(int index) {
    final navigationShell = widget.navigationShell;
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    final navigationShell = widget.navigationShell;
    if (!WindowSizeClass.of(context).isCompact) {
      if (DesktopRailScope.maybeOf(context) != null) {
        return navigationShell;
      }
      return _DesktopRailFrame(
        selectedIndex: navigationShell.currentIndex,
        onSelected: _select,
        onHome: () => _select(0),
        child: navigationShell,
      );
    }

    final showBottomTabs = _showsMobileBottomTabs(widget.location);

    final l10n = AppLocalizations.of(context);
    final labels = [
      l10n.navigationCatalog,
      l10n.navigationDownloads,
      l10n.navigationProfile,
    ];
    final showDownloadsSignal =
        navigationShell.currentIndex != 1 &&
        context.select<DownloadActivityCubit?, bool>(
          (cubit) => cubit?.state ?? false,
        );

    return Scaffold(
      // An update shows over everything, as the app's state rather than
      // a passing message.
      body: UpdateNotice(child: navigationShell),
      // The tabs at the bottom on phones: the top belongs to the status
      // bar and each page's own heading, and the thumb is down here.
      bottomNavigationBar: showBottomTabs
          ? _BottomTabs(
              key: AppShellPage.navigationBarKey,
              labels: labels,
              selectedIndex: navigationShell.currentIndex,
              showDownloadsSignal: showDownloadsSignal,
              downloadsSignalLabel: l10n.navigationDownloadsActive,
              onSelected: _select,
            )
          : null,
    );
  }
}

class _DesktopRailFrame extends StatefulWidget {
  const _DesktopRailFrame({
    required this.selectedIndex,
    required this.onSelected,
    required this.onHome,
    required this.child,
    this.onOpenSettings,
    this.detailsRepository,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final VoidCallback onHome;
  final VoidCallback? onOpenSettings;
  final AnimeDetailsRepository? detailsRepository;
  final Widget child;

  @override
  State<_DesktopRailFrame> createState() => _DesktopRailFrameState();
}

class _DesktopRailFrameState extends State<_DesktopRailFrame> {
  bool _settingsOpen = false;

  Future<void> _openSettings() async {
    if (_settingsOpen) return;
    _settingsOpen = true;
    try {
      await showSettingsDialog(context);
    } finally {
      _settingsOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final labels = [
      l10n.navigationCatalog,
      l10n.navigationDownloads,
      l10n.navigationProfile,
    ];
    final showDownloadsSignal =
        widget.selectedIndex != 1 &&
        context.select<DownloadActivityCubit?, bool>(
          (cubit) => cubit?.state ?? false,
        );
    final watchProgressCubit = context.watch<WatchProgressCubit?>();
    final hasHistory =
        watchProgressCubit != null &&
        continueWatchingItems(watchProgressCubit.state).isNotEmpty;
    final openSettings = widget.onOpenSettings ?? _openSettings;

    final content = DesktopRailScope(
      hostsContinueWatching: watchProgressCubit != null,
      railWidth: _SideRail.width,
      child: Scaffold(
        body: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SideRail(
              key: AppShellPage.sideRailKey,
              appName: l10n.appName,
              labels: labels,
              selectedIndex: widget.selectedIndex,
              showDownloadsSignal: showDownloadsSignal,
              downloadsSignalLabel: l10n.navigationDownloadsActive,
              showContinueWatching: hasHistory,
              detailsRepository: widget.detailsRepository,
              onHome: widget.onHome,
              onSelected: widget.onSelected,
              onOpenSettings: openSettings,
            ),
            Expanded(
              child: Semantics(
                container: true,
                explicitChildNodes: true,
                child: UpdateNotice(child: widget.child),
              ),
            ),
          ],
        ),
      ),
    );
    if (widget.onOpenSettings != null) return content;
    return CallbackShortcuts(
      bindings: {
        for (final (index, key) in _sectionKeys.take(labels.length).indexed)
          SingleActivator(key, control: true, includeRepeats: false): () =>
              widget.onSelected(index),
        const SingleActivator(
          LogicalKeyboardKey.comma,
          control: true,
          includeRepeats: false,
        ): openSettings,
      },
      child: FocusScope(autofocus: true, child: content),
    );
  }
}

const _sectionKeys = [
  LogicalKeyboardKey.digit1,
  LogicalKeyboardKey.digit2,
  LogicalKeyboardKey.digit3,
];

const _sectionGlyphs = [
  PixelGlyph.catalog,
  PixelGlyph.download,
  PixelGlyph.profile,
];

class _SideRail extends StatelessWidget {
  const _SideRail({
    required this.appName,
    required this.labels,
    required this.selectedIndex,
    required this.showDownloadsSignal,
    required this.downloadsSignalLabel,
    required this.showContinueWatching,
    required this.onHome,
    required this.onSelected,
    required this.onOpenSettings,
    this.detailsRepository,
    super.key,
  });

  static const width = 58.0;
  static const _sectionHeight = 44.0;
  static const _sectionGap = 4.0;
  static const _indicatorHeight = 22.0;

  final String appName;
  final List<String> labels;
  final int selectedIndex;
  final bool showDownloadsSignal;
  final String downloadsSignalLabel;
  final bool showContinueWatching;
  final AnimeDetailsRepository? detailsRepository;
  final VoidCallback onHome;
  final ValueChanged<int> onSelected;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final pageTop = WindowSizeClass.of(context).pageTop;
    final railSurface = Color.lerp(
      scheme.surface,
      scheme.surfaceContainerLow,
      0.4,
    )!;
    final indicatorTop =
        selectedIndex * (_sectionHeight + _sectionGap) +
        (_sectionHeight - _indicatorHeight) / 2;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: railSurface,
        border: Border(right: BorderSide(color: scheme.outlineVariant)),
      ),
      child: SafeArea(
        right: false,
        child: SizedBox(
          width: width,
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: IntrinsicHeight(
                  child: Padding(
                    padding: EdgeInsets.only(top: pageTop, bottom: 16),
                    child: Column(
                      children: [
                        _RailBrand(
                          key: AppShellPage.wordmarkKey,
                          appName: appName,
                          onTap: onHome,
                        ),
                        const _RailDivider(verticalPadding: 12),
                        Stack(
                          children: [
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                for (
                                  var index = 0;
                                  index < labels.length;
                                  index++
                                ) ...[
                                  if (index > 0)
                                    const SizedBox(height: _sectionGap),
                                  _RailSectionButton(
                                    glyph: _sectionGlyphs[index],
                                    label: labels[index],
                                    selected: index == selectedIndex,
                                    signal: index == 1 && showDownloadsSignal,
                                    signalLabel: index == 1
                                        ? downloadsSignalLabel
                                        : null,
                                    signalKey: index == 1
                                        ? AppShellPage.downloadsSignalKey
                                        : null,
                                    onTap: () => onSelected(index),
                                  ),
                                ],
                              ],
                            ),
                            // One vertical marker that travels to the chosen
                            // section, matching the mobile bottom bar.
                            AnimatedPositionedDirectional(
                              start: 0,
                              top: indicatorTop,
                              duration: _markerDuration(context),
                              curve: Curves.easeOutCubic,
                              child: ExcludeSemantics(
                                child: SizedBox(
                                  width: 2,
                                  height: _indicatorHeight,
                                  child: ColoredBox(color: scheme.onSurface),
                                ),
                              ),
                            ),
                          ],
                        ),
                        _RailContinueSlot(
                          visible: showContinueWatching,
                          detailsRepository: detailsRepository,
                        ),
                        const Spacer(),
                        const SizedBox(height: 12),
                        SettingsIconButton(
                          key: AppShellPage.settingsButtonKey,
                          inTopBar: true,
                          onPressed: onOpenSettings,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RailContinueSlot extends StatefulWidget {
  const _RailContinueSlot({
    required this.visible,
    required this.detailsRepository,
  });

  final bool visible;
  final AnimeDetailsRepository? detailsRepository;

  @override
  State<_RailContinueSlot> createState() => _RailContinueSlotState();
}

class _RailContinueSlotState extends State<_RailContinueSlot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  );
  late final CurvedAnimation _curve = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
  );
  bool _initialized = false;
  bool _visible = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync(widget.visible);
  }

  @override
  void didUpdateWidget(covariant _RailContinueSlot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.visible != widget.visible) {
      _sync(widget.visible);
    }
  }

  void _sync(bool visible) {
    final animate = !MediaQuery.disableAnimationsOf(context);
    if (!_initialized || !animate) {
      _initialized = true;
      _visible = visible;
      _controller.value = visible ? 1 : 0;
      return;
    }
    if (visible == _visible) return;
    _visible = visible;
    if (visible) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        if (!_visible && _controller.isDismissed) {
          return const SizedBox.shrink();
        }
        return DitherTransition.verticalReveal(
          ActiveLayer(
            active: _visible,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const _RailDivider(verticalPadding: 12),
                ContinueWatchingButton(
                  repository: widget.detailsRepository,
                  inRail: true,
                ),
              ],
            ),
          ),
          _curve.value,
        );
      },
    );
  }
}

class _RailDivider extends StatelessWidget {
  const _RailDivider({required this.verticalPadding});

  final double verticalPadding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: verticalPadding),
      child: SizedBox(
        width: 24,
        height: 1,
        child: ColoredBox(color: scheme.outline.withValues(alpha: 0.55)),
      ),
    );
  }
}

class _RailBrand extends StatelessWidget {
  const _RailBrand({required this.appName, required this.onTap, super.key});

  final String appName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: appName,
      onPressed: onTap,
      padding: EdgeInsets.zero,
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(42, SearchField.height)),
        fixedSize: const WidgetStatePropertyAll(Size(42, SearchField.height)),
        foregroundColor: WidgetStatePropertyAll(scheme.onSurface),
        overlayColor: WidgetStatePropertyAll(
          scheme.onSurface.withValues(alpha: 0.08),
        ),
      ),
      icon: PixelIcon(PixelGlyph.eye, size: 17, color: scheme.onSurface),
    );
  }
}

class _RailSectionButton extends StatefulWidget {
  const _RailSectionButton({
    required this.glyph,
    required this.label,
    required this.selected,
    required this.onTap,
    this.signal = false,
    this.signalLabel,
    this.signalKey,
  });

  final PixelGlyph glyph;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool signal;
  final String? signalLabel;
  final Key? signalKey;

  @override
  State<_RailSectionButton> createState() => _RailSectionButtonState();
}

class _RailSectionButtonState extends State<_RailSectionButton> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hoverAnim = motionDuration(
      context,
      const Duration(milliseconds: 160),
    );
    final markerAnim = _markerDuration(context);
    final selected = widget.selected;
    final semanticLabel = widget.signal && widget.signalLabel != null
        ? '${widget.label}, ${widget.signalLabel}'
        : widget.label;
    final iconColor = selected || _hovered || _focused
        ? scheme.onSurface
        : scheme.onSurfaceVariant;
    final background = _hovered
        ? scheme.surfaceContainerLow
        : Colors.transparent;
    final focusBorder = Border.all(
      color: _focused ? scheme.onSurface : Colors.transparent,
      width: 2,
    );

    Widget buildIcon(Color color) => ExcludeSemantics(
      child: SignalBadge(
        visible: widget.signal,
        size: 5,
        top: -3,
        end: -4,
        dotKey: widget.signalKey,
        child: PixelIcon(widget.glyph, size: 16, color: color),
      ),
    );

    return SizedBox(
      width: _SideRail.width,
      height: _SideRail._sectionHeight,
      child: Center(
        child: Semantics(
          container: true,
          selected: selected,
          button: true,
          label: semanticLabel,
          child: Tooltip(
            message: semanticLabel,
            excludeFromSemantics: true,
            child: SizedBox(
              width: 42,
              height: 40,
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  mouseCursor: SystemMouseCursors.click,
                  onTap: widget.onTap,
                  onHover: (hovered) {
                    if (_hovered != hovered) {
                      setState(() => _hovered = hovered);
                    }
                  },
                  onFocusChange: (focused) {
                    final showFocus =
                        focused &&
                        FocusManager.instance.highlightMode ==
                            FocusHighlightMode.traditional;
                    if (_focused != showFocus) {
                      setState(() => _focused = showFocus);
                    }
                  },
                  child: AnimatedContainer(
                    duration: hoverAnim,
                    curve: Curves.easeOutCubic,
                    decoration: BoxDecoration(
                      color: background,
                      border: focusBorder,
                    ),
                    alignment: Alignment.center,
                    child: markerAnim == Duration.zero
                        ? buildIcon(iconColor)
                        : TweenAnimationBuilder<Color?>(
                            tween: ColorTween(end: iconColor),
                            duration: markerAnim,
                            curve: Curves.easeOutCubic,
                            builder: (_, color, _) =>
                                buildIcon(color ?? iconColor),
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BottomTabs extends StatelessWidget {
  const _BottomTabs({
    required this.labels,
    required this.selectedIndex,
    required this.showDownloadsSignal,
    required this.downloadsSignalLabel,
    required this.onSelected,
    super.key,
  });

  final List<String> labels;
  final int selectedIndex;
  final bool showDownloadsSignal;
  final String downloadsSignalLabel;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 56,
          child: Stack(
            children: [
              Row(
                children: [
                  for (var index = 0; index < labels.length; index++)
                    Expanded(
                      child: _BottomTab(
                        label: labels[index],
                        selected: index == selectedIndex,
                        signal: index == 1 && showDownloadsSignal,
                        signalLabel: index == 1 ? downloadsSignalLabel : null,
                        signalKey: index == 1
                            ? AppShellPage.downloadsSignalKey
                            : null,
                        onTap: () => onSelected(index),
                      ),
                    ),
                ],
              ),
              // One indicator that travels to the chosen tab.
              AnimatedAlign(
                duration: _markerDuration(context),
                curve: Curves.easeOutCubic,
                alignment: Alignment(
                  labels.length < 2
                      ? 0
                      : -1 + 2 * selectedIndex / (labels.length - 1),
                  -1,
                ),
                child: FractionallySizedBox(
                  widthFactor: 1 / labels.length,
                  child: Container(height: 2, color: scheme.onSurface),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BottomTab extends StatelessWidget {
  const _BottomTab({
    required this.label,
    required this.selected,
    required this.onTap,
    this.signal = false,
    this.signalLabel,
    this.signalKey,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool signal;
  final String? signalLabel;
  final Key? signalKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semanticLabel = signal && signalLabel != null
        ? '$label, $signalLabel'
        : null;
    return Semantics(
      selected: selected,
      button: true,
      label: semanticLabel,
      child: InkWell(
        mouseCursor: SystemMouseCursors.click,
        onTap: () {
          if (!selected) AppHaptics.selection();
          onTap();
        },
        child: Column(
          children: [
            const SizedBox(height: 2),
            Expanded(
              child: Center(
                // Very large text shrinks a label that would not fit, a
                // little, rather than cutting the word off; at usual sizes
                // every label fits as it is.
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SignalBadge(
                      visible: signal,
                      size: 5,
                      top: -1,
                      end: -8,
                      dotKey: signalKey,
                      child: ExcludeSemantics(
                        excluding: semanticLabel != null,
                        child: Text(
                          label,
                          maxLines: 1,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: selected
                                ? scheme.onSurface
                                : scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Duration _markerDuration(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : const Duration(milliseconds: 220);
