import 'dart:async';

import 'package:flutter/material.dart';

import 'package:iris/shared/theme/app_radius.dart';

/// Coordinates tooltip timing across items in the desktop side rail so
/// moving between adjacent rail buttons switches tooltips without re-waiting.
class RailTooltipGroup extends StatefulWidget {
  const RailTooltipGroup({required this.child, super.key});

  final Widget child;

  static RailTooltipGroupController? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_RailTooltipGroupScope>()
      ?.controller;

  @override
  State<RailTooltipGroup> createState() => _RailTooltipGroupState();
}

class _RailTooltipGroupState extends State<RailTooltipGroup> {
  final _controller = RailTooltipGroupController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _RailTooltipGroupScope(controller: _controller, child: widget.child);
}

class _RailTooltipGroupScope extends InheritedWidget {
  const _RailTooltipGroupScope({
    required this.controller,
    required super.child,
  });

  final RailTooltipGroupController controller;

  @override
  bool updateShouldNotify(_RailTooltipGroupScope oldWidget) =>
      oldWidget.controller != controller;
}

class RailTooltipGroupController {
  static const warmWindow = Duration(milliseconds: 400);

  Object? _activeOwner;
  VoidCallback? _hideActive;
  DateTime? _lastHiddenAt;

  bool get isWarm {
    if (_activeOwner != null) return true;
    final hiddenAt = _lastHiddenAt;
    if (hiddenAt == null) return false;
    return DateTime.now().difference(hiddenAt) < warmWindow;
  }

  void show(Object owner, VoidCallback hide) {
    if (_activeOwner != null && _activeOwner != owner) {
      _hideActive?.call();
    }
    _activeOwner = owner;
    _hideActive = hide;
  }

  void hide(Object owner) {
    if (_activeOwner == owner) {
      _activeOwner = null;
      _hideActive = null;
      _lastHiddenAt = DateTime.now();
    }
  }

  void dismissAll() {
    final hide = _hideActive;
    _activeOwner = null;
    _hideActive = null;
    _lastHiddenAt = null;
    hide?.call();
  }

  void dispose() {
    _activeOwner = null;
    _hideActive = null;
    _lastHiddenAt = null;
  }
}

/// A right-positioned (left in RTL) monochrome tooltip anchored beside the
/// desktop side rail.
///
/// Cold hovers enter with a short fade and 4 px slide; warm moves between
/// adjacent rail icons switch immediately without re-waiting; exits fade out
/// briefly. All motion is immediate when reduced motion is enabled.
///
/// Wraps [child] in a manual-trigger [Tooltip] so Flutter's default above/below
/// popup never obscures neighbouring rail icons while keeping `find.byTooltip`
/// matchers working as expected.
class RailTooltip extends StatefulWidget {
  const RailTooltip({
    required this.message,
    required this.child,
    this.eyebrow,
    this.subtitle,
    this.gap = 14.0,
    this.waitDuration = const Duration(milliseconds: 350),
    this.enabled = true,
    super.key,
  });

  /// Primary text shown in the tooltip and exposed via [Tooltip.message].
  final String message;

  /// Optional short action label above [message] (e.g. "Continue").
  final String? eyebrow;

  /// Optional secondary metadata line below [message].
  final String? subtitle;

  /// Horizontal distance from the target's trailing edge to the tooltip card.
  final double gap;

  /// Delay before showing when entering the rail from idle.
  final Duration waitDuration;

  /// Suppresses showing while an attached menu or popover is already open.
  final bool enabled;

  final Widget child;

  @override
  State<RailTooltip> createState() => _RailTooltipState();
}

class _RailTooltipState extends State<RailTooltip>
    with SingleTickerProviderStateMixin {
  static const _enterDuration = Duration(milliseconds: 120);
  static const _exitDuration = Duration(milliseconds: 80);
  static const _slideDistance = 4.0;

  final _link = LayerLink();
  final _overlay = OverlayPortalController();
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _enterDuration,
    reverseDuration: _exitDuration,
  )..addStatusListener(_onAnimationStatus);
  late final CurvedAnimation _curve = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeOut,
  );
  RailTooltipGroupController? _group;
  Timer? _showTimer;
  bool _hovered = false;

  void _onAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.dismissed && mounted && _overlay.isShowing) {
      _overlay.hide();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _group = RailTooltipGroup.maybeOf(context);
  }

  @override
  void didUpdateWidget(covariant RailTooltip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && _overlay.isShowing) {
      _hideImmediate();
    }
  }

  @override
  void dispose() {
    _showTimer?.cancel();
    _group?.hide(this);
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onEnter() {
    _hovered = true;
    if (!widget.enabled) return;
    _showTimer?.cancel();
    if (_group?.isWarm == true || widget.waitDuration == Duration.zero) {
      _showNow(warm: true);
      return;
    }
    _showTimer = Timer(widget.waitDuration, () {
      if (mounted && _hovered && widget.enabled) _showNow(warm: false);
    });
  }

  void _onExit() {
    _hovered = false;
    _showTimer?.cancel();
    _hideAnimated();
  }

  void _showNow({required bool warm}) {
    if (!mounted || !widget.enabled) return;
    _group?.show(this, _hideImmediate);
    if (!_overlay.isShowing) _overlay.show();
    if (warm || MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else {
      _controller.forward(from: _controller.value == 1 ? 0 : null);
    }
  }

  void _hideAnimated() {
    _showTimer?.cancel();
    _group?.hide(this);
    if (!_overlay.isShowing) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 0;
      _overlay.hide();
      return;
    }
    _controller.reverse();
  }

  void _hideImmediate() {
    _showTimer?.cancel();
    _group?.hide(this);
    _controller
      ..stop()
      ..value = 0;
    if (mounted && _overlay.isShowing) _overlay.hide();
  }

  Widget _buildCard(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final eyebrow = widget.eyebrow;
    final subtitle = widget.subtitle;
    final hasDetails = eyebrow != null || subtitle != null;

    final dark = scheme.brightness == Brightness.dark;
    final card = DecoratedBox(
      decoration: BoxDecoration(
        color: dark
            ? scheme.surfaceContainerHigh
            : scheme.surfaceContainerLowest,
        borderRadius: AppRadius.xsBorder,
        border: Border.all(
          color: dark ? scheme.outline : scheme.outlineVariant,
        ),
        boxShadow: dark
            ? null
            : const [
                BoxShadow(
                  color: Color(0x1F161514),
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ],
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: hasDetails ? 260 : 220),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 10,
            vertical: hasDetails ? 7 : 6,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (eyebrow != null) ...[
                Text(
                  eyebrow,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontSize: 10,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: 2),
              ],
              Text(
                widget.message,
                maxLines: hasDetails ? 2 : 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurface,
                  fontSize: 12,
                  letterSpacing: 0.2,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontSize: 11,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    return CompositedTransformFollower(
      link: _link,
      showWhenUnlinked: false,
      targetAnchor: isRtl ? Alignment.centerLeft : Alignment.centerRight,
      followerAnchor: isRtl ? Alignment.centerRight : Alignment.centerLeft,
      offset: Offset(isRtl ? -widget.gap : widget.gap, 0),
      child: Align(
        alignment: isRtl ? Alignment.centerRight : Alignment.centerLeft,
        widthFactor: 1,
        heightFactor: 1,
        child: IgnorePointer(
          child: AnimatedBuilder(
            animation: _curve,
            child: card,
            builder: (_, child) {
              final value = _curve.value;
              final slide = _controller.status == AnimationStatus.reverse
                  ? 0.0
                  : (isRtl ? _slideDistance : -_slideDistance) * (1 - value);
              return Opacity(
                opacity: value,
                child: Transform.translate(
                  offset: Offset(slide, 0),
                  child: child,
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return OverlayPortal(
      controller: _overlay,
      overlayChildBuilder: _buildCard,
      child: CompositedTransformTarget(
        link: _link,
        child: MouseRegion(
          onEnter: (_) => _onEnter(),
          onExit: (_) => _onExit(),
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (_) => _hideImmediate(),
            child: TooltipVisibility(
              visible: false,
              child: Tooltip(
                message: widget.message,
                excludeFromSemantics: true,
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
