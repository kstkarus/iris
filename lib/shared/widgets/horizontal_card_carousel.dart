import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:iris/l10n/generated/app_localizations.dart';
import 'package:iris/shared/theme/app_radius.dart';
import 'package:iris/shared/utils/desktop_platform.dart';
import 'package:iris/shared/utils/motion_duration.dart';
import 'package:iris/shared/widgets/adaptive/window_size_class.dart';
import 'package:iris/shared/widgets/app_skeleton.dart';
import 'package:iris/shared/widgets/pixel_icon.dart';
import 'package:iris/shared/widgets/poster_image.dart';

/// Generic horizontal card carousel with desktop edge scroll buttons (`<` / `>`)
/// and natural swipe + peeking next card on touch.
///
/// Uses Flutter's native [SingleChildScrollView] horizontal [Scrollable] for
/// `Shift + mouse wheel` and touchpad scrolling (1× speed, RTL-aware), and a
/// [Row] instead of a fixed-height [ListView] so cards never clip at large
/// accessibility text scales.
class HorizontalCardCarousel extends StatefulWidget {
  const HorizontalCardCarousel({
    required this.itemCount,
    required this.itemBuilder,
    this.firstItemKey,
    this.padding = EdgeInsets.zero,
    this.loading = false,
    this.cardWidth,
    super.key,
  });

  static const itemSpacing = 16.0;

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  /// When this changes between builds (e.g. after shuffling a shelf), the
  /// carousel scrolls back to the start so new cards are visible immediately.
  final Object? firstItemKey;
  final EdgeInsetsGeometry padding;
  final bool loading;
  final double? cardWidth;

  @override
  State<HorizontalCardCarousel> createState() => _HorizontalCardCarouselState();
}

class _HorizontalCardCarouselState extends State<HorizontalCardCarousel> {
  final _scroll = ScrollController();
  bool _canScrollBackward = false;
  bool _canScrollForward = false;
  bool _hovered = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_syncEdges);
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncEdges());
  }

  @override
  void didUpdateWidget(HorizontalCardCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final firstChanged =
        oldWidget.firstItemKey != null &&
        widget.firstItemKey != null &&
        oldWidget.firstItemKey != widget.firstItemKey;
    if (firstChanged && _scroll.hasClients && _scroll.offset > 0) {
      _scroll.jumpTo(0);
    }
    if (oldWidget.itemCount != widget.itemCount ||
        oldWidget.firstItemKey != widget.firstItemKey ||
        oldWidget.loading != widget.loading) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _syncEdges());
    }
  }

  @override
  void dispose() {
    _scroll
      ..removeListener(_syncEdges)
      ..dispose();
    super.dispose();
  }

  void _syncEdges() {
    if (!mounted || !_scroll.hasClients) return;
    final position = _scroll.position;
    if (!position.hasContentDimensions) return;
    final backward = position.pixels > 2;
    final forward = position.pixels < position.maxScrollExtent - 2;
    if (backward != _canScrollBackward || forward != _canScrollForward) {
      setState(() {
        _canScrollBackward = backward;
        _canScrollForward = forward;
      });
    }
  }

  void _scrollByPage(int direction) {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    final step = math.max(position.viewportDimension * 0.8, 240.0);
    final target = (position.pixels + step * direction).clamp(
      0.0,
      position.maxScrollExtent,
    );
    final duration = motionDuration(context, const Duration(milliseconds: 300));
    if (duration == Duration.zero) {
      _scroll.jumpTo(target);
    } else {
      _scroll.animateTo(target, duration: duration, curve: Curves.easeOutCubic);
    }
  }

  @override
  Widget build(BuildContext context) {
    final compact = WindowSizeClass.of(context).isCompact;
    final cardWidth = widget.cardWidth ?? (compact ? 142.0 : 168.0);
    final posterHeight = cardWidth / PosterImage.aspectRatio;
    final showControls = !widget.loading && (isDesktopPlatform || _hovered);
    final l10n = AppLocalizations.of(context);
    final rtl = Directionality.of(context) == TextDirection.rtl;

    final row = NotificationListener<ScrollMetricsNotification>(
      onNotification: (_) {
        _syncEdges();
        return false;
      },
      child: SingleChildScrollView(
        controller: _scroll,
        scrollDirection: Axis.horizontal,
        padding: widget.padding,
        child: AppSkeleton(
          enabled: widget.loading,
          semanticLabel: widget.loading ? l10n.animeListLoading : null,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var index = 0; index < widget.itemCount; index++) ...[
                if (index > 0)
                  const SizedBox(width: HorizontalCardCarousel.itemSpacing),
                SizedBox(
                  width: cardWidth,
                  child: widget.itemBuilder(context, index),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    if (!isDesktopPlatform) return row;

    return MouseRegion(
      onEnter: (_) {
        if (!_hovered) setState(() => _hovered = true);
      },
      onExit: (_) {
        if (_hovered) setState(() => _hovered = false);
      },
      child: Stack(
        children: [
          row,
          if (showControls && _canScrollBackward)
            _EdgeScrollButton(
              isStart: true,
              posterHeight: posterHeight,
              glyph: rtl ? PixelGlyph.arrowRight : PixelGlyph.arrowLeft,
              tooltip: rtl
                  ? l10n.catalogShelfScrollRight
                  : l10n.catalogShelfScrollLeft,
              emphasized: _hovered,
              onPressed: () => _scrollByPage(-1),
            ),
          if (showControls && _canScrollForward)
            _EdgeScrollButton(
              isStart: false,
              posterHeight: posterHeight,
              glyph: rtl ? PixelGlyph.arrowLeft : PixelGlyph.arrowRight,
              tooltip: rtl
                  ? l10n.catalogShelfScrollLeft
                  : l10n.catalogShelfScrollRight,
              emphasized: _hovered,
              onPressed: () => _scrollByPage(1),
            ),
        ],
      ),
    );
  }
}

class _EdgeScrollButton extends StatelessWidget {
  const _EdgeScrollButton({
    required this.isStart,
    required this.posterHeight,
    required this.glyph,
    required this.tooltip,
    required this.emphasized,
    required this.onPressed,
  });

  final bool isStart;
  final double posterHeight;
  final PixelGlyph glyph;
  final String tooltip;
  final bool emphasized;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final anim = motionDuration(context, const Duration(milliseconds: 160));
    final surface = scheme.surface;

    return PositionedDirectional(
      top: 4,
      start: isStart ? 0 : null,
      end: isStart ? null : 0,
      height: posterHeight,
      width: 56,
      child: AnimatedOpacity(
        opacity: emphasized ? 1.0 : 0.88,
        duration: anim,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: isStart
                  ? AlignmentDirectional.centerStart
                  : AlignmentDirectional.centerEnd,
              end: isStart
                  ? AlignmentDirectional.centerEnd
                  : AlignmentDirectional.centerStart,
              colors: [
                surface.withValues(alpha: 0.96),
                surface.withValues(alpha: 0.68),
                surface.withValues(alpha: 0.0),
              ],
            ),
          ),
          child: Center(
            child: Tooltip(
              message: tooltip,
              child: Material(
                color: scheme.surface.withValues(alpha: 0.94),
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                  borderRadius: AppRadius.smBorder,
                  side: BorderSide(
                    color: emphasized ? scheme.onSurface : scheme.outline,
                  ),
                ),
                child: InkWell(
                  onTap: onPressed,
                  mouseCursor: SystemMouseCursors.click,
                  child: SizedBox.square(
                    dimension: 40,
                    child: Center(
                      child: PixelIcon(
                        glyph,
                        size: 14,
                        color: scheme.onSurface,
                      ),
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
