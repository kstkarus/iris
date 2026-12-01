import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:iris/entities/watch_progress/domain/watch_progress.dart';
import 'package:iris/entities/watch_progress/presentation/watch_progress_cubit.dart';
import 'package:iris/features/anime_details/domain/repositories/anime_details_repository.dart';
import 'package:iris/features/anime_list/presentation/cubit/continue_watching_posters_cubit.dart';
import 'package:iris/features/anime_list/presentation/widgets/continue_watching_button.dart';
import 'package:iris/features/anime_list/presentation/widgets/continue_watching_row.dart';
import 'package:iris/features/settings/presentation/anime_title_labels.dart';
import 'package:iris/l10n/generated/app_localizations.dart';
import 'package:iris/shared/theme/inverse_theme.dart';
import 'package:iris/shared/utils/duration_formatter.dart';
import 'package:iris/shared/utils/equality.dart';
import 'package:iris/shared/utils/file_display_name.dart';
import 'package:iris/shared/utils/motion_duration.dart';
import 'package:iris/shared/widgets/checked_menu_item.dart';
import 'package:iris/shared/widgets/dither_list.dart';
import 'package:iris/shared/widgets/dither_switcher.dart';
import 'package:iris/shared/widgets/pixel_icon.dart';
import 'package:iris/shared/widgets/poster_image.dart';
import 'package:iris/shared/widgets/rail_tooltip.dart';

/// Desktop side-rail Continue Watching slot: shows up to [maxVisiblePosters]
/// monochrome mini-posters (color on hover/focus) with a bottom progress line
/// for 1-click resume, followed by a `+N` or history icon button that opens
/// the full Continue Watching popover beside the rail.
///
/// When [maxPosters] is `0` (short windows), collapses cleanly to the single
/// history icon button.
class ContinueWatchingRail extends StatefulWidget {
  const ContinueWatchingRail({
    required this.maxPosters,
    this.repository,
    super.key,
  });

  static const maxVisiblePosters = 3;
  static const posterWidth = 36.0;
  static const posterHeight = 54.0;
  static const progressBarHeight = 2.0;
  static const tileHeight = posterHeight + progressBarHeight;
  static const tileGap = 8.0;
  static const triggerHeight = 36.0;
  static const triggerGap = 8.0;

  static Key posterKey(String continueWatchingKey) =>
      ValueKey('rail_continue_poster_$continueWatchingKey');

  final int maxPosters;
  final AnimeDetailsRepository? repository;

  @override
  State<ContinueWatchingRail> createState() => _ContinueWatchingRailState();
}

class _ContinueWatchingRailState extends State<ContinueWatchingRail> {
  final _menu = MenuController();
  ContinueWatchingPostersCubit? _posters;
  List<String> _loadedAnimeIds = const [];

  @override
  void initState() {
    super.initState();
    _createPosters();
  }

  void _createPosters() {
    final repository = widget.repository;
    _posters = repository == null
        ? null
        : ContinueWatchingPostersCubit(repository: repository);
  }

  @override
  void didUpdateWidget(ContinueWatchingRail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.repository != widget.repository) {
      _posters?.close();
      _loadedAnimeIds = const [];
      _createPosters();
    }
  }

  @override
  void dispose() {
    _posters?.close();
    super.dispose();
  }

  void _schedulePosterLoad(List<WatchProgress> items) {
    final posters = _posters;
    if (posters == null || items.isEmpty) return;
    final ids = [
      for (final item in items)
        if (item.hasAnime) item.animeId,
    ];
    if (sameList(ids, _loadedAnimeIds)) return;
    _loadedAnimeIds = ids;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final currentCubit = _posters;
      if (currentCubit == null) return;
      unawaited(currentCubit.load(items, knownCatalogPosters(context)));
    });
  }

  void _loadAllPosters() {
    final cubit = context.read<WatchProgressCubit?>();
    if (cubit == null) return;
    final items = continueWatchingItems(cubit.state);
    final posters = _posters;
    if (posters != null) {
      unawaited(posters.load(items, knownCatalogPosters(context)));
    }
  }

  Widget _historyMenuContents(VoidCallback close) {
    return MultiBlocProvider(
      providers: [
        BlocProvider.value(value: context.read<WatchProgressCubit>()),
        if (_posters case final posters?) BlocProvider.value(value: posters),
      ],
      child: ContinueWatchingHistoryContents(
        onEmpty: close,
        onOpen: (progress) {
          close();
          openContinueWatchingEpisode(context, progress);
        },
        onOpenAnime: (progress) {
          close();
          openContinueWatchingAnime(context, progress);
        },
      ),
    );
  }

  Future<void> _showPosterContextMenu(
    BuildContext tileContext,
    Offset globalPosition,
    WatchProgress progress,
  ) async {
    RailTooltipGroup.maybeOf(context)?.dismissAll();
    final l10n = AppLocalizations.of(context);
    final inverse = InverseTheme.of(Theme.of(context));
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (overlay == null) return;
    final local = overlay.globalToLocal(globalPosition);
    final rect = Rect.fromLTWH(local.dx, local.dy, 0, 0);
    final itemStyle = WidgetStatePropertyAll(
      inverse.textTheme.bodyMedium?.copyWith(
        color: inverse.colorScheme.onSurface,
      ),
    );
    final action = await showMenu<_PosterMenuAction>(
      context: context,
      position: RelativeRect.fromRect(rect, Offset.zero & overlay.size),
      popUpAnimationStyle: AnimationStyle.noAnimation,
      color: inverse.colorScheme.surface,
      shape: RoundedRectangleBorder(
        side: BorderSide(
          color: inverse.colorScheme.onSurface.withValues(alpha: 0.22),
        ),
      ),
      items: [
        if (progress.hasAnime)
          PopupMenuItem(
            value: _PosterMenuAction.openAnime,
            labelTextStyle: itemStyle,
            child: Text(l10n.downloadOpenAnime),
          ),
        PopupMenuItem(
          value: _PosterMenuAction.remove,
          labelTextStyle: itemStyle,
          child: Text(l10n.continueWatchingRemove),
        ),
      ],
    );
    if (!mounted || action == null) return;
    switch (action) {
      case _PosterMenuAction.openAnime:
        openContinueWatchingAnime(context, progress);
      case _PosterMenuAction.remove:
        unawaited(
          context.read<WatchProgressCubit>().dismissFromContinueWatching(
            progress,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = continueWatchingItems(context.watchWatchProgress());
    if (items.isEmpty) return const SizedBox.shrink();

    final maxShown = math.min(
      widget.maxPosters,
      ContinueWatchingRail.maxVisiblePosters,
    );
    final shownCount = math.min(items.length, maxShown.clamp(0, items.length));
    final shownItems = items.take(shownCount).toList(growable: false);
    final overflowCount = items.length - shownCount;

    if (shownCount > 0) _schedulePosterLoad(items);

    final inverse = InverseTheme.of(Theme.of(context));
    final l10n = AppLocalizations.of(context);
    const popupWidth = 360.0;

    final trigger = AppMenuAnchor(
      controller: _menu,
      onOpen: () {
        RailTooltipGroup.maybeOf(context)?.dismissAll();
        _loadAllPosters();
      },
      alignmentOffset: Offset(shownCount > 0 ? 50 : 54, 0),
      crossAxisUnconstrained: false,
      style: MenuStyle(
        alignment: AlignmentDirectional.topStart,
        backgroundColor: WidgetStatePropertyAll(
          inverse.colorScheme.surfaceContainerLow,
        ),
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
        minimumSize: const WidgetStatePropertyAll(Size(popupWidth, 0)),
        maximumSize: const WidgetStatePropertyAll(
          Size(popupWidth, double.infinity),
        ),
      ),
      menuChildren: [
        Theme(
          data: inverse,
          child: Focus(
            autofocus: true,
            child: _historyMenuContents(_menu.close),
          ),
        ),
      ],
      builder: (_, controller, _) => _RailHistoryTrigger(
        label: l10n.continueWatchingTitle,
        overflowCount: overflowCount,
        compact: shownCount > 0,
        menuOpen: controller.isOpen,
        onPressed: controller.toggle,
      ),
    );

    if (shownCount == 0) return trigger;

    Widget buildPosters(Map<String, String> posters) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: ContinueWatchingRail.posterWidth,
          child: DitherList<WatchProgress>.column(
            items: shownItems,
            keyOf: (item) => item.continueWatchingKey,
            separator: const SizedBox(height: ContinueWatchingRail.tileGap),
            removalDuration: const Duration(milliseconds: 240),
            itemBuilder: (_, item) => _RailPosterTile(
              key: ContinueWatchingRail.posterKey(item.continueWatchingKey),
              progress: item,
              posterUrl: posters[item.animeId] ?? '',
              onOpen: () {
                RailTooltipGroup.maybeOf(context)?.dismissAll();
                openContinueWatchingEpisode(context, item);
              },
              onContextMenu: (tileContext, position) =>
                  _showPosterContextMenu(tileContext, position, item),
            ),
          ),
        ),
        const SizedBox(height: ContinueWatchingRail.triggerGap),
        trigger,
      ],
    );

    final postersCubit = _posters;
    if (postersCubit == null) return buildPosters(const {});
    return BlocBuilder<ContinueWatchingPostersCubit, Map<String, String>>(
      bloc: postersCubit,
      builder: (_, posters) => buildPosters(posters),
    );
  }
}

enum _PosterMenuAction { openAnime, remove }

class _RailHistoryTrigger extends StatefulWidget {
  const _RailHistoryTrigger({
    required this.label,
    required this.overflowCount,
    required this.compact,
    required this.menuOpen,
    required this.onPressed,
  });

  final String label;
  final int overflowCount;
  final bool compact;
  final bool menuOpen;
  final VoidCallback onPressed;

  @override
  State<_RailHistoryTrigger> createState() => _RailHistoryTriggerState();
}

class _RailHistoryTriggerState extends State<_RailHistoryTrigger> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hoverAnim = motionDuration(
      context,
      const Duration(milliseconds: 160),
    );
    final active = _hovered || _focused || widget.menuOpen;
    final foreground = active ? scheme.onSurface : scheme.onSurfaceVariant;
    final width = widget.compact ? ContinueWatchingRail.posterWidth : 42.0;
    final height = widget.compact ? ContinueWatchingRail.triggerHeight : 40.0;
    final gap = widget.compact ? 17.0 : 14.0;
    final hasOverflow = widget.overflowCount > 0;

    final borderColor = _focused
        ? scheme.onSurface
        : hasOverflow
        ? (active ? scheme.outline : scheme.outlineVariant)
        : Colors.transparent;

    return Semantics(
      container: true,
      button: true,
      label: widget.label,
      child: RailTooltip(
        message: widget.label,
        gap: gap,
        enabled: !widget.menuOpen,
        child: SizedBox(
          width: width,
          height: height,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              key: ContinueWatchingButton.buttonKey,
              mouseCursor: SystemMouseCursors.click,
              onTap: widget.onPressed,
              onHover: (hovered) {
                if (_hovered != hovered) setState(() => _hovered = hovered);
              },
              onFocusChange: (focused) {
                final showFocus =
                    focused &&
                    FocusManager.instance.highlightMode ==
                        FocusHighlightMode.traditional;
                if (_focused != showFocus) setState(() => _focused = showFocus);
              },
              child: AnimatedContainer(
                duration: hoverAnim,
                curve: Curves.easeOutCubic,
                decoration: BoxDecoration(
                  color: _hovered || widget.menuOpen
                      ? scheme.surfaceContainerLow
                      : Colors.transparent,
                  border: Border.all(
                    color: borderColor,
                    width: _focused ? 2 : 1,
                  ),
                ),
                alignment: Alignment.center,
                child: ExcludeSemantics(
                  child: DitherSwitcher(
                    duration: const Duration(milliseconds: 180),
                    alignment: Alignment.center,
                    child: hasOverflow
                        ? Padding(
                            key: ValueKey(widget.overflowCount),
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                '+${widget.overflowCount}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: foreground,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                          )
                        : PixelIcon(
                            PixelGlyph.continueWatching,
                            key: const ValueKey(0),
                            size: 16,
                            color: foreground,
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

class _RailPosterTile extends StatefulWidget {
  const _RailPosterTile({
    required this.progress,
    required this.posterUrl,
    required this.onOpen,
    required this.onContextMenu,
    super.key,
  });

  final WatchProgress progress;
  final String posterUrl;
  final VoidCallback onOpen;
  final void Function(BuildContext context, Offset globalPosition)
  onContextMenu;

  @override
  State<_RailPosterTile> createState() => _RailPosterTileState();
}

class _RailPosterTileState extends State<_RailPosterTile> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context);
    final progress = widget.progress;
    final title = watchAnimeTitleLabels(
      context,
      progress.displayTitles,
    ).primary;
    final action = progress.isFinished
        ? l10n.watchProgressPlayNextButton
        : l10n.watchProgressContinueButton;
    final fileName = fileDisplayName(progress.fileName);
    final timeSummary = progress.isFinished
        ? l10n.watchProgressWatched
        : '${formatPlaybackPosition(progress.position)} / '
              '${formatPlaybackPosition(progress.duration)}';
    final subtitle = fileName.isEmpty
        ? timeSummary
        : '$fileName · $timeSummary';
    final active = _hovered || _focused;
    final anim = motionDuration(context, const Duration(milliseconds: 180));
    final fraction = progress.isFinished
        ? 1.0
        : progress.fraction.clamp(0.0, 1.0);

    Widget buildPoster(double saturation) {
      final image = PosterImage(
        url: widget.posterUrl,
        fallback: ColoredBox(
          color: scheme.surfaceContainer,
          child: Center(
            child: PixelIcon(
              PixelGlyph.file,
              size: 15,
              color: active ? scheme.onSurface : scheme.onSurfaceVariant,
            ),
          ),
        ),
      );
      if (widget.posterUrl.isEmpty || saturation >= 0.999) return image;
      final opacity = 0.86 + 0.14 * saturation;
      return Opacity(
        opacity: opacity,
        child: ColorFiltered(
          colorFilter: ColorFilter.matrix(_saturationMatrix(saturation)),
          child: image,
        ),
      );
    }

    return Semantics(
      container: true,
      button: true,
      label: '$action: $title, $subtitle',
      child: RailTooltip(
        eyebrow: action,
        message: title,
        subtitle: subtitle,
        gap: 17,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onSecondaryTapUp: (details) =>
              widget.onContextMenu(context, details.globalPosition),
          child: SizedBox(
            width: ContinueWatchingRail.posterWidth,
            height: ContinueWatchingRail.tileHeight,
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                mouseCursor: SystemMouseCursors.click,
                onTap: widget.onOpen,
                onHover: (hovered) {
                  if (_hovered != hovered) setState(() => _hovered = hovered);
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
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedContainer(
                      duration: anim,
                      curve: Curves.easeOutCubic,
                      width: ContinueWatchingRail.posterWidth,
                      height: ContinueWatchingRail.posterHeight,
                      foregroundDecoration: BoxDecoration(
                        border: Border.all(
                          color: _focused
                              ? scheme.onSurface
                              : _hovered
                              ? scheme.outline
                              : scheme.outlineVariant,
                          width: _focused ? 2 : 1,
                        ),
                      ),
                      child: anim == Duration.zero
                          ? buildPoster(active ? 1.0 : 0.0)
                          : TweenAnimationBuilder<double>(
                              tween: Tween(end: active ? 1.0 : 0.0),
                              duration: anim,
                              curve: Curves.easeOutCubic,
                              builder: (_, saturation, _) =>
                                  buildPoster(saturation),
                            ),
                    ),
                    ExcludeSemantics(
                      child: SizedBox(
                        width: ContinueWatchingRail.posterWidth,
                        height: ContinueWatchingRail.progressBarHeight,
                        child: ColoredBox(
                          color: scheme.outlineVariant.withValues(alpha: 0.6),
                          child: Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: AnimatedFractionallySizedBox(
                              duration: motionDuration(
                                context,
                                const Duration(milliseconds: 200),
                              ),
                              curve: Curves.easeOutCubic,
                              widthFactor: fraction,
                              heightFactor: 1,
                              child: ColoredBox(
                                color: progress.isFinished
                                    ? scheme.onSurfaceVariant
                                    : scheme.onSurface,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Rec.709 saturation matrix: `0.0` is monochrome, `1.0` is full color.
List<double> _saturationMatrix(double s) {
  const r = 0.2126;
  const g = 0.7152;
  const b = 0.0722;
  final inv = 1.0 - s;
  return [
    r * inv + s,
    g * inv,
    b * inv,
    0,
    0,
    r * inv,
    g * inv + s,
    b * inv,
    0,
    0,
    r * inv,
    g * inv,
    b * inv + s,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
  ];
}
