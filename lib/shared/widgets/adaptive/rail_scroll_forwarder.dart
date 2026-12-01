import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Forwards excess wheel and trackpad scroll from a desktop left dossier rail
/// into the adjacent main column once the rail reaches either end (or when the
/// rail does not overflow at all).
class RailScrollForwarder extends StatefulWidget {
  const RailScrollForwarder({
    required this.railController,
    required this.targetController,
    required this.child,
    this.enabled = true,
    super.key,
  });

  final ScrollController railController;
  final ScrollController targetController;
  final bool enabled;
  final Widget child;

  @override
  State<RailScrollForwarder> createState() => _RailScrollForwarderState();
}

enum _PanAxis { vertical, horizontal }

class _RailScrollForwarderState extends State<RailScrollForwarder> {
  int? _panPointer;
  _PanAxis? _panAxis;
  VelocityTracker? _panVelocity;
  Drag? _activeDrag;

  @override
  void didUpdateWidget(covariant RailScrollForwarder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled ||
        oldWidget.targetController != widget.targetController ||
        oldWidget.railController != widget.railController) {
      _cancelPan();
    }
  }

  @override
  void dispose() {
    _cancelPan();
    super.dispose();
  }

  ScrollPosition? get _railPosition =>
      widget.railController.positions.length == 1
      ? widget.railController.position
      : null;

  ScrollPosition? get _targetPosition =>
      widget.targetController.positions.isNotEmpty
      // During a rapid Overview -> Step -> Overview switch, DitherSwitcher may
      // briefly keep the outgoing overview mounted; target the newest position.
      ? widget.targetController.positions.last
      : null;

  void _onDragDisposed() {
    _activeDrag = null;
  }

  void _cancelPan() {
    _activeDrag?.cancel();
    _activeDrag = null;
    _panVelocity = null;
    _panPointer = null;
    _panAxis = null;
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (!widget.enabled || event is! PointerScrollEvent) return;
    final rail = _railPosition;
    final target = _targetPosition;
    if (rail == null || target == null) return;

    final railPixels = rail.pixels.clamp(
      rail.minScrollExtent,
      rail.maxScrollExtent,
    );
    final flipAxes =
        event.kind == PointerDeviceKind.mouse &&
        HardwareKeyboard.instance.logicalKeysPressed.any(
          ScrollConfiguration.of(context).pointerAxisModifiers.contains,
        );
    final delta = flipAxes ? event.scrollDelta.dx : event.scrollDelta.dy;
    final railDelta = delta.clamp(
      rail.minScrollExtent - railPixels,
      rail.maxScrollExtent - railPixels,
    );
    final remainder = delta - railDelta;
    if (remainder == 0) return;

    final next = (target.pixels + remainder).clamp(
      target.minScrollExtent,
      target.maxScrollExtent,
    );
    if (next == target.pixels) return;

    if (railDelta != 0) {
      // The rail has already claimed this event and will use its share.
      target.pointerScroll(remainder);
    } else {
      GestureBinding.instance.pointerSignalResolver.register(event, (_) {
        target.pointerScroll(remainder);
        event.respond(allowPlatformDefault: false);
      });
    }
  }

  bool _handleOverscroll(OverscrollNotification notification) {
    if (!widget.enabled || notification.depth != 0) return false;
    final target = _targetPosition;
    if (target == null) return false;

    final overscroll = notification.overscroll;
    if (overscroll != 0) {
      final next = (target.pixels + overscroll).clamp(
        target.minScrollExtent,
        target.maxScrollExtent,
      );
      if (next != target.pixels) {
        target.pointerScroll(overscroll);
        return true;
      }
    }
    final velocity = notification.velocity;
    if (velocity != 0 && target is ScrollPositionWithSingleContext) {
      final canMove = velocity > 0
          ? target.pixels < target.maxScrollExtent
          : target.pixels > target.minScrollExtent;
      if (canMove) {
        target.goBallistic(velocity);
        return true;
      }
    }
    return false;
  }

  void _handlePanZoomStart(PointerPanZoomStartEvent event) {
    if (!widget.enabled) return;
    final rail = _railPosition;
    if (rail == null || rail.maxScrollExtent > rail.minScrollExtent) return;
    _cancelPan();
    _panPointer = event.pointer;
    _panVelocity = VelocityTracker.withKind(PointerDeviceKind.trackpad)
      ..addPosition(event.timeStamp, Offset.zero);
  }

  void _handlePanZoomUpdate(PointerPanZoomUpdateEvent event) {
    if (!widget.enabled || event.pointer != _panPointer) return;
    if ((event.scale - 1.0).abs() > 0.01 || event.rotation.abs() > 0.01) {
      _cancelPan();
      return;
    }
    final rail = _railPosition;
    final target = _targetPosition;
    if (rail == null ||
        target == null ||
        rail.maxScrollExtent > rail.minScrollExtent) {
      _cancelPan();
      return;
    }

    _panVelocity?.addPosition(event.timeStamp, event.pan);
    final delta = event.panDelta;
    if (_panAxis == null) {
      if (delta == Offset.zero) return;
      _panAxis = delta.dy.abs() >= delta.dx.abs()
          ? _PanAxis.vertical
          : _PanAxis.horizontal;
    }
    if (_panAxis != _PanAxis.vertical) return;

    _activeDrag ??= target.drag(
      DragStartDetails(
        sourceTimeStamp: event.timeStamp,
        globalPosition: event.position,
        localPosition: event.localPosition,
      ),
      _onDragDisposed,
    );
    if (delta.dy == 0) return;
    _activeDrag?.update(
      DragUpdateDetails(
        sourceTimeStamp: event.timeStamp,
        delta: Offset(0, delta.dy),
        primaryDelta: delta.dy,
        globalPosition: event.position + event.pan,
        localPosition: event.localPosition + event.localPan,
      ),
    );
  }

  void _handlePanZoomEnd(PointerPanZoomEndEvent event) {
    if (event.pointer != _panPointer) return;
    final drag = _activeDrag;
    final velocity = _panVelocity?.getVelocity() ?? Velocity.zero;
    _activeDrag = null;
    _panVelocity = null;
    _panPointer = null;
    _panAxis = null;
    drag?.end(
      DragEndDetails(
        velocity: Velocity(
          pixelsPerSecond: Offset(0, velocity.pixelsPerSecond.dy),
        ),
        primaryVelocity: velocity.pixelsPerSecond.dy,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<OverscrollNotification>(
      onNotification: _handleOverscroll,
      child: Listener(
        onPointerSignal: _handlePointerSignal,
        onPointerPanZoomStart: _handlePanZoomStart,
        onPointerPanZoomUpdate: _handlePanZoomUpdate,
        onPointerPanZoomEnd: _handlePanZoomEnd,
        child: widget.child,
      ),
    );
  }
}
