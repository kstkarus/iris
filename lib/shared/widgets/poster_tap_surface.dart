import 'package:flutter/material.dart';

import 'package:iris/shared/theme/app_radius.dart';
import 'package:iris/shared/utils/motion_duration.dart';

/// Interactive wrapper for vertical poster cards (catalog, characters,
/// download gallery).
///
/// Unlike list rows, vertical poster cards do not paint a flat rectangular
/// gray hover slab behind their text; instead they switch to a click cursor
/// and pass [hovered] / [focused] to [builder] so the poster frame itself
/// responds cleanly.
class PosterTapSurface extends StatefulWidget {
  const PosterTapSurface({
    required this.builder,
    this.onTap,
    this.onLongPress,
    this.inkKey,
    super.key,
  });

  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Key? inkKey;
  final Widget Function(BuildContext context, bool hovered, bool focused)
  builder;

  @override
  State<PosterTapSurface> createState() => _PosterTapSurfaceState();
}

class _PosterTapSurfaceState extends State<PosterTapSurface> {
  bool _hovered = false;
  bool _focused = false;

  @override
  void didUpdateWidget(covariant PosterTapSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onTap == null && widget.onLongPress == null) {
      _hovered = false;
      _focused = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final interactive = widget.onTap != null || widget.onLongPress != null;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        key: widget.inkKey,
        enableFeedback: widget.onLongPress == null,
        mouseCursor: interactive
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        hoverColor: Colors.transparent,
        highlightColor: Colors.transparent,
        focusColor: Colors.transparent,
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        onHover: interactive
            ? (hovered) {
                if (_hovered != hovered) setState(() => _hovered = hovered);
              }
            : null,
        onFocusChange: (focused) {
          final showFocus =
              interactive &&
              focused &&
              FocusManager.instance.highlightMode ==
                  FocusHighlightMode.traditional;
          if (_focused != showFocus) setState(() => _focused = showFocus);
        },
        child: widget.builder(
          context,
          interactive && _hovered,
          interactive && _focused,
        ),
      ),
    );
  }
}

/// Frames a poster with a hairline border that brightens on hover/focus while
/// keeping optional [overlay] widgets (e.g., list badges or progress bars)
/// anchored.
class PosterHoverFrame extends StatelessWidget {
  const PosterHoverFrame({
    required this.poster,
    required this.hovered,
    required this.focused,
    this.overlay,
    this.borderRadius = AppRadius.smBorder,
    super.key,
  });

  final Widget poster;
  final bool hovered;
  final bool focused;
  final Widget? overlay;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final anim = motionDuration(context, const Duration(milliseconds: 160));
    final borderColor = focused
        ? scheme.onSurface
        : hovered
        ? scheme.outline
        : scheme.outlineVariant;

    return AnimatedContainer(
      duration: anim,
      curve: Curves.easeOutCubic,
      foregroundDecoration: BoxDecoration(
        borderRadius: borderRadius,
        border: Border.all(color: borderColor, width: focused ? 2 : 1),
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        clipBehavior: Clip.antiAlias,
        child: Stack(children: [poster, ?overlay]),
      ),
    );
  }
}
