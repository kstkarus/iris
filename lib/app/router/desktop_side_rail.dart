import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:iris/entities/watch_progress/presentation/watch_progress_cubit.dart';
import 'package:iris/features/anime_details/domain/repositories/anime_details_repository.dart';
import 'package:iris/features/anime_list/presentation/widgets/continue_watching_rail.dart';
import 'package:iris/features/anime_list/presentation/widgets/continue_watching_row.dart';
import 'package:iris/features/settings/presentation/widgets/settings_icon_button.dart';
import 'package:iris/shared/theme/app_radius.dart';
import 'package:iris/shared/utils/motion_duration.dart';
import 'package:iris/shared/widgets/active_layer.dart';
import 'package:iris/shared/widgets/adaptive/window_size_class.dart';
import 'package:iris/shared/widgets/detail_layout.dart';
import 'package:iris/shared/widgets/dither_transition.dart';
import 'package:iris/shared/widgets/pixel_icon.dart';
import 'package:iris/shared/widgets/rail_tooltip.dart';
import 'package:iris/shared/widgets/search_field.dart';
import 'package:iris/shared/widgets/signal_badge.dart';

const _sectionGlyphs = [
  PixelGlyph.catalog,
  PixelGlyph.download,
  PixelGlyph.profile,
];

/// Persistent left navigation rail used on medium and wider windows.
class DesktopSideRail extends StatelessWidget {
  const DesktopSideRail({
    required this.appName,
    required this.labels,
    required this.selectedIndex,
    required this.signalIndex,
    required this.downloadsSignalLabel,
    required this.onHome,
    required this.onSelected,
    required this.onOpenSettings,
    required this.wordmarkKey,
    required this.downloadsSignalKey,
    required this.settingsButtonKey,
    this.detailsRepository,
    super.key,
  });

  static const width = 58.0;
  static const _sectionHeight = 44.0;
  static const _sectionGap = 4.0;
  static const _indicatorHeight = 22.0;
  static const _dividerHeight = 25.0; // 12 + 1 + 12
  static const _bottomPadding = 16.0;
  static const _settingsGap = 12.0;
  static const _settingsHeight = 48.0;
  static const _continueBreathingRoom = 16.0;

  final String appName;
  final List<String> labels;
  final int selectedIndex;
  final int? signalIndex;
  final String downloadsSignalLabel;
  final AnimeDetailsRepository? detailsRepository;
  final VoidCallback onHome;
  final ValueChanged<int> onSelected;
  final VoidCallback onOpenSettings;
  final Key wordmarkKey;
  final Key downloadsSignalKey;
  final Key settingsButtonKey;

  int _maxContinuePosters(double maxHeight, double pageTop) {
    final sectionsHeight =
        labels.length * _sectionHeight +
        math.max(0, labels.length - 1) * _sectionGap;
    final fixedHeight =
        pageTop +
        _bottomPadding +
        SearchField.height +
        _dividerHeight +
        sectionsHeight +
        _dividerHeight +
        ContinueWatchingRail.triggerHeight +
        _settingsGap +
        _settingsHeight +
        _continueBreathingRoom;
    final available = maxHeight - fixedHeight;
    if (available <= 0) return 0;
    const step = ContinueWatchingRail.tileHeight + ContinueWatchingRail.tileGap;
    final count =
        ((available -
                    ContinueWatchingRail.triggerGap +
                    ContinueWatchingRail.tileGap) /
                step)
            .floor();
    return count.clamp(0, ContinueWatchingRail.maxVisiblePosters);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final pageTop = WindowSizeClass.of(context).pageTop;
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final railSurface = scheme.surfaceDim;
    final indicatorTop =
        selectedIndex * (_sectionHeight + _sectionGap) +
        (_sectionHeight - _indicatorHeight) / 2;

    return RailTooltipGroup(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: railSurface,
          border: Border(
            right: isRtl
                ? BorderSide.none
                : BorderSide(color: scheme.outlineVariant),
            left: isRtl
                ? BorderSide(color: scheme.outlineVariant)
                : BorderSide.none,
          ),
        ),
        child: SafeArea(
          left: !isRtl,
          right: isRtl,
          child: SizedBox(
            width: width,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final maxPosters = _maxContinuePosters(
                  constraints.maxHeight,
                  pageTop,
                );
                return SingleChildScrollView(
                  physics: const ClampingScrollPhysics(),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: IntrinsicHeight(
                      child: Padding(
                        padding: EdgeInsets.only(
                          top: pageTop,
                          bottom: _bottomPadding,
                        ),
                        child: Column(
                          children: [
                            _RailBrand(
                              key: wordmarkKey,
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
                                        signal: index == signalIndex,
                                        signalLabel: index == signalIndex
                                            ? downloadsSignalLabel
                                            : null,
                                        signalKey: index == signalIndex
                                            ? downloadsSignalKey
                                            : null,
                                        onTap: () => onSelected(index),
                                      ),
                                    ],
                                  ],
                                ),
                                // One vertical marker that travels to the
                                // chosen section, matching the mobile bottom
                                // bar.
                                AnimatedPositionedDirectional(
                                  start: 0,
                                  top: indicatorTop,
                                  duration: _markerDuration(context),
                                  curve: Curves.easeOutCubic,
                                  child: ExcludeSemantics(
                                    child: SizedBox(
                                      width: 2,
                                      height: _indicatorHeight,
                                      child: ColoredBox(
                                        color: scheme.onSurface,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            _RailContinueSlot(
                              detailsRepository: detailsRepository,
                              maxPosters: maxPosters,
                            ),
                            const Spacer(),
                            const SizedBox(height: _settingsGap),
                            SettingsIconButton(
                              key: settingsButtonKey,
                              inTopBar: true,
                              onPressed: onOpenSettings,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _RailContinueSlot extends StatelessWidget {
  const _RailContinueSlot({
    required this.detailsRepository,
    required this.maxPosters,
  });

  final AnimeDetailsRepository? detailsRepository;
  final int maxPosters;

  @override
  Widget build(BuildContext context) {
    final visible = context.select<WatchProgressCubit?, bool>(
      (cubit) => cubit != null && continueWatchingItems(cubit.state).isNotEmpty,
    );
    return _AnimatedRailContinueSlot(
      visible: visible,
      detailsRepository: detailsRepository,
      maxPosters: maxPosters,
    );
  }
}

class _AnimatedRailContinueSlot extends StatefulWidget {
  const _AnimatedRailContinueSlot({
    required this.visible,
    required this.detailsRepository,
    required this.maxPosters,
  });

  final bool visible;
  final AnimeDetailsRepository? detailsRepository;
  final int maxPosters;

  @override
  State<_AnimatedRailContinueSlot> createState() =>
      _AnimatedRailContinueSlotState();
}

class _AnimatedRailContinueSlotState extends State<_AnimatedRailContinueSlot>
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
  void didUpdateWidget(covariant _AnimatedRailContinueSlot oldWidget) {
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
                ContinueWatchingRail(
                  repository: widget.detailsRepository,
                  maxPosters: widget.maxPosters,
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
        child: ColoredBox(color: DetailLayout.subtleRuleColor(scheme)),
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
    return Semantics(
      label: appName,
      child: RailTooltip(
        message: appName,
        child: IconButton(
          onPressed: onTap,
          padding: EdgeInsets.zero,
          style: ButtonStyle(
            minimumSize: const WidgetStatePropertyAll(
              Size(42, SearchField.height),
            ),
            fixedSize: const WidgetStatePropertyAll(
              Size(42, SearchField.height),
            ),
            shape: const WidgetStatePropertyAll(
              RoundedRectangleBorder(borderRadius: AppRadius.xsBorder),
            ),
            foregroundColor: WidgetStatePropertyAll(scheme.onSurface),
            overlayColor: WidgetStatePropertyAll(
              scheme.onSurface.withValues(alpha: 0.08),
            ),
          ),
          icon: PixelIcon(PixelGlyph.eye, size: 17, color: scheme.onSurface),
        ),
      ),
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
      width: DesktopSideRail.width,
      height: DesktopSideRail._sectionHeight,
      child: Center(
        child: Semantics(
          container: true,
          selected: selected,
          button: true,
          label: semanticLabel,
          child: RailTooltip(
            message: semanticLabel,
            child: SizedBox(
              width: 42,
              height: 40,
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  borderRadius: AppRadius.xsBorder,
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
                      borderRadius: AppRadius.xsBorder,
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

Duration _markerDuration(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : const Duration(milliseconds: 220);
