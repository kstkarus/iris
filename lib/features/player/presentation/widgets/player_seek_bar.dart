import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:iris/features/player/domain/entities/player_skip_segment.dart';
import 'package:iris/features/player/domain/player_timeline_parts.dart';
import 'package:iris/l10n/generated/app_localizations.dart';
import 'package:iris/shared/haptics/app_haptics.dart';
import 'package:iris/shared/utils/duration_formatter.dart';
import 'package:iris/shared/utils/equality.dart';
import 'package:iris/shared/utils/motion_duration.dart';
import 'package:iris/shared/widgets/detail_layout.dart';
import 'package:iris/shared/widgets/pixel_separated_text.dart';

/// Times over the video: beside the timeline and above its thumb.
const playerTimeStyle = TextStyle(
  fontFamily: DetailLayout.monoFont,
  color: Colors.white,
  fontSize: 15,
  fontWeight: FontWeight.w500,
  fontFeatures: [FontFeature.tabularFigures()],
  shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
);

/// Lines up with the centre of 40 px buttons aligned to the bar's bottom.
const _trackTop = 32.0;

const _restTrackHeight = 4.0;
const _unsegmentedActiveTrackHeight = 6.0;
const _raisedTrackHeight = 7.0;

enum _ScrubPrecision {
  normal(scale: 1.0, thumbWidth: 18.0, thumbHeight: 18.0),
  half(scale: 0.5, thumbWidth: 6.0, thumbHeight: 18.0),
  fine(scale: 0.25, thumbWidth: 3.0, thumbHeight: 20.0);

  const _ScrubPrecision({
    required this.scale,
    required this.thumbWidth,
    required this.thumbHeight,
  });

  final double scale;
  final double thumbWidth;
  final double thumbHeight;
}

/// The immersive player's timeline: played and buffered parts, a thumb,
/// and the time under the pointer while hovering or dragging. Seeks on tap
/// and when a drag ends.
///
/// Cut into [parts] when the file's chapters or its opening and ending are
/// known, with the part's name beside the time under the pointer. Cuts that
/// arrive while the bar is up run in from left to right.
class PlayerSeekBar extends StatefulWidget {
  const PlayerSeekBar({
    required this.position,
    required this.duration,
    required this.buffered,
    required this.onSeek,
    required this.color,
    this.parts = const [],
    this.onActiveChanged,
    super.key,
  });

  static const height = 52.0;

  final Duration position;
  final Duration duration;

  /// How far the stream is buffered, from the start of the file.
  final Duration buffered;
  final ValueChanged<Duration> onSeek;
  final Color color;
  final List<PlayerTimelinePart> parts;

  /// Whether the pointer hovers or drags the bar, so the controls around it
  /// stay visible meanwhile.
  final ValueChanged<bool>? onActiveChanged;

  /// How far a screen reader's increase or decrease moves the position.
  static const _step = Duration(seconds: 10);

  @override
  State<PlayerSeekBar> createState() => _PlayerSeekBarState();
}

class _PlayerSeekBarState extends State<PlayerSeekBar>
    with TickerProviderStateMixin {
  /// The gap a cut leaves in the track.
  static const _cutWidth = 2.0;

  /// How long one cut takes to open, and how much later the next starts.
  static const _cutOpening = Duration(milliseconds: 240);
  static const _cutStagger = Duration(milliseconds: 50);

  /// How quickly the hovered or scrubbed chapter segment rises and settles.
  static const _segmentLiftDuration = Duration(milliseconds: 110);

  /// How quickly the vernier scale zooms between 0.5× and 0.25× around the
  /// needle.
  static const _vernierZoomDuration = Duration(milliseconds: 160);

  /// Vertical distance above the track centre for touch precision gears, with
  /// hysteresis so hovering near a boundary does not chatter.
  static const _halfSpeedEnterLift = 48.0;
  static const _halfSpeedExitLift = 36.0;
  static const _fineSpeedEnterLift = 104.0;
  static const _fineSpeedExitLift = 90.0;

  static const _thumbRestSize = 14.0;
  static const _thumbMaxBox = 24.0;
  static const _vernierTop = 40.0;
  static const _vernierHeight = 9.0;

  /// Visible over a bright frame, still apart from the buffered part.
  static const _unplayedColor = Color(0x52FFFFFF);
  static const _bufferedColor = Color(0x80FFFFFF);

  double? _hoverFraction;
  double? _dragFraction;
  bool _isTouchDrag = false;
  bool _usedPrecisionInDrag = false;
  _ScrubPrecision _precision = _ScrubPrecision.normal;
  int? _lastDragSegment;
  int? _activeSegment;
  int? _previousActiveSegment;
  double _previousSegmentStartHeight = _restTrackHeight;
  bool _keyboardListening = false;

  /// Runs the cuts in; at rest at its end, so a bar built with its parts
  /// known shows them at once.
  late final _cuts = AnimationController(vsync: this, value: 1);

  /// Raises the hovered or dragged chapter segment and settles the previous
  /// one without rebuilding the widget on every frame.
  late final _segmentLift = AnimationController(
    vsync: this,
    duration: _segmentLiftDuration,
    value: 1,
  )..addStatusListener(_onSegmentLiftStatus);

  /// Smoothly zooms the vernier scale from 1× (at 0.5× scrub) to 2× (at 0.25×
  /// scrub) anchored on the needle so existing ticks expand instead of jumping.
  late final _vernierZoom = AnimationController(
    vsync: this,
    duration: _vernierZoomDuration,
    value: 0,
  );

  late final Listenable _trackReclip = Listenable.merge([_cuts, _segmentLift]);

  @override
  void didUpdateWidget(PlayerSeekBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.duration <= Duration.zero && _active) {
      _detachKeyboard();
      _hoverFraction = null;
      _dragFraction = null;
      _isTouchDrag = false;
      _usedPrecisionInDrag = false;
      _precision = _ScrubPrecision.normal;
      _activeSegment = null;
      _previousActiveSegment = null;
      _lastDragSegment = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_active) widget.onActiveChanged?.call(false);
      });
    }
    if (widget.parts.length <= 1) {
      _activeSegment = null;
      _previousActiveSegment = null;
      _lastDragSegment = null;
    } else if (_activeSegment != null &&
        _activeSegment! >= widget.parts.length) {
      _activeSegment = widget.parts.length - 1;
      _previousActiveSegment = null;
    }
    final starts = _cutStarts(widget.parts);
    if (sameList(starts, _cutStarts(oldWidget.parts)) || starts.isEmpty) {
      return;
    }
    if (MediaQuery.disableAnimationsOf(context)) {
      _cuts.value = 1;
      return;
    }
    _cuts.duration = _cutOpening + _cutStagger * (starts.length - 1);
    _cuts.forward(from: 0);
  }

  @override
  void dispose() {
    if (_active) widget.onActiveChanged?.call(false);
    _detachKeyboard();
    _cuts.dispose();
    _segmentLift.dispose();
    _vernierZoom.dispose();
    super.dispose();
  }

  void _syncVernierZoom({
    required _ScrubPrecision from,
    required _ScrubPrecision to,
  }) {
    if (to == _ScrubPrecision.normal) return;
    final target = to == _ScrubPrecision.fine ? 1.0 : 0.0;
    if (from == _ScrubPrecision.normal ||
        MediaQuery.disableAnimationsOf(context)) {
      _vernierZoom.value = target;
    } else {
      _vernierZoom.animateTo(target, curve: Curves.easeOutCubic);
    }
  }

  void _onSegmentLiftStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed &&
        _activeSegment == null &&
        _previousActiveSegment != null &&
        mounted) {
      setState(() => _previousActiveSegment = null);
    }
  }

  void _attachKeyboard() {
    if (_keyboardListening) return;
    HardwareKeyboard.instance.addHandler(_onHardwareKey);
    _keyboardListening = true;
  }

  void _detachKeyboard() {
    if (!_keyboardListening) return;
    HardwareKeyboard.instance.removeHandler(_onHardwareKey);
    _keyboardListening = false;
  }

  bool _onHardwareKey(KeyEvent event) {
    if (_dragFraction == null || _isTouchDrag || !mounted) return false;
    final previous = _precision;
    final next = HardwareKeyboard.instance.isShiftPressed
        ? _ScrubPrecision.fine
        : _ScrubPrecision.normal;
    if (next != previous) {
      setState(() {
        _precision = next;
        if (next != _ScrubPrecision.normal) {
          _usedPrecisionInDrag = true;
        }
        _syncVernierZoom(from: previous, to: next);
      });
    }
    return false;
  }

  static List<Duration> _cutStarts(List<PlayerTimelinePart> parts) => [
    for (final part in parts.skip(1)) part.start,
  ];

  /// Each cut's position on the bar and how open it is, the leftmost first.
  List<({double fraction, double width})> _cutsNow() {
    final starts = _cutStarts(widget.parts);
    final elapsed = _cuts.value * (_cuts.duration?.inMicroseconds ?? 0);
    return [
      for (final (index, start) in starts.indexed)
        (
          fraction: _fractionOf(start),
          width:
              _cutWidth *
              (_cuts.duration == null
                  ? 1.0
                  : Curves.easeOut.transform(
                      ((elapsed - _cutStagger.inMicroseconds * index) /
                              _cutOpening.inMicroseconds)
                          .clamp(0.0, 1.0),
                    )),
        ),
    ];
  }

  int? _segmentIndexAt(double fraction) {
    if (widget.parts.length <= 1) return null;
    var index = 0;
    for (final start in _cutStarts(widget.parts)) {
      if (_fractionOf(start) <= fraction) {
        index++;
      } else {
        break;
      }
    }
    return index;
  }

  double _segmentHeightAt(int index, double maxHeight) {
    final t = Curves.easeOut.transform(_segmentLift.value);
    if (index == _activeSegment) {
      return lerpDouble(_restTrackHeight, maxHeight, t)!;
    }
    if (index == _previousActiveSegment) {
      return lerpDouble(_previousSegmentStartHeight, _restTrackHeight, t)!;
    }
    return _restTrackHeight;
  }

  void _syncActiveSegment(int? next) {
    final target = widget.parts.length > 1 ? next : null;
    if (target == _activeSegment) return;
    _previousSegmentStartHeight = _activeSegment == null
        ? _restTrackHeight
        : _segmentHeightAt(_activeSegment!, _raisedTrackHeight);
    _previousActiveSegment = _activeSegment;
    _activeSegment = target;
    if (MediaQuery.disableAnimationsOf(context)) {
      _previousActiveSegment = null;
      _previousSegmentStartHeight = _restTrackHeight;
      _segmentLift.value = 1;
      return;
    }
    _segmentLift.forward(from: 0);
  }

  static _ScrubPrecision _touchPrecisionFor(
    double lift,
    _ScrubPrecision current,
  ) {
    return switch (current) {
      _ScrubPrecision.normal =>
        lift >= _fineSpeedEnterLift
            ? _ScrubPrecision.fine
            : lift >= _halfSpeedEnterLift
            ? _ScrubPrecision.half
            : _ScrubPrecision.normal,
      _ScrubPrecision.half =>
        lift >= _fineSpeedEnterLift
            ? _ScrubPrecision.fine
            : lift < _halfSpeedExitLift
            ? _ScrubPrecision.normal
            : _ScrubPrecision.half,
      _ScrubPrecision.fine =>
        lift < _halfSpeedExitLift
            ? _ScrubPrecision.normal
            : lift < _fineSpeedExitLift
            ? _ScrubPrecision.half
            : _ScrubPrecision.fine,
    };
  }

  /// The name of the part at [fraction], when it has one.
  String? _partNameAt(double fraction, AppLocalizations l10n) {
    final position = _durationAt(fraction);
    for (final part in widget.parts) {
      final atEnd = part == widget.parts.last && position == part.end;
      if (!part.contains(position) && !atEnd) continue;
      return part.title ??
          switch (part.kind) {
            PlayerSkipKind.opening => l10n.playerPartOpening,
            PlayerSkipKind.ending => l10n.playerPartEnding,
            PlayerSkipKind.recap => l10n.playerPartRecap,
            null => null,
          };
    }
    return null;
  }

  String _pointText(double fraction, AppLocalizations l10n) {
    final time = formatPlaybackPosition(_durationAt(fraction));
    final name = _partNameAt(fraction, l10n);
    return name == null ? time : '$name · $time';
  }

  bool get _active => _hoverFraction != null || _dragFraction != null;

  double _fractionOf(Duration value) {
    final total = widget.duration.inMilliseconds;
    if (total <= 0) return 0;
    return (value.inMilliseconds / total).clamp(0.0, 1.0);
  }

  Duration _durationAt(double fraction) {
    return Duration(
      milliseconds: (widget.duration.inMilliseconds * fraction).round(),
    );
  }

  /// The position [delta] away from the current one, kept within the video.
  Duration _positionBy(Duration delta) {
    final target = widget.position + delta;
    if (target < Duration.zero) return Duration.zero;
    if (target > widget.duration) return widget.duration;
    return target;
  }

  double _fractionAt(double dx, double width) {
    if (width <= 0) return 0;
    return (dx / width).clamp(0.0, 1.0);
  }

  void _update(VoidCallback change) {
    final wasActive = _active;
    setState(change);
    if (wasActive != _active) widget.onActiveChanged?.call(_active);
  }

  void _seekTo(double fraction) {
    if (widget.duration <= Duration.zero) return;
    widget.onSeek(_durationAt(fraction));
  }

  void _startDrag(DragStartDetails details, double width) {
    if (widget.duration <= Duration.zero) return;
    final isTouch =
        details.kind == PointerDeviceKind.touch ||
        details.kind == PointerDeviceKind.stylus;
    final startFraction = _fractionAt(details.localPosition.dx, width);
    final initialPrecision =
        !isTouch && HardwareKeyboard.instance.isShiftPressed
        ? _ScrubPrecision.fine
        : _ScrubPrecision.normal;
    if (!isTouch) _attachKeyboard();
    _update(() {
      _isTouchDrag = isTouch;
      _precision = initialPrecision;
      _usedPrecisionInDrag = initialPrecision != _ScrubPrecision.normal;
      _syncVernierZoom(from: _ScrubPrecision.normal, to: initialPrecision);
      _dragFraction = startFraction;
      _lastDragSegment = _segmentIndexAt(startFraction);
      _syncActiveSegment(_lastDragSegment);
    });
  }

  void _updateDrag(DragUpdateDetails details, double width) {
    final current = _dragFraction;
    if (current == null) return;
    final previousPrecision = _precision;
    final nextPrecision = _isTouchDrag
        ? _touchPrecisionFor(_trackTop - details.localPosition.dy, _precision)
        : HardwareKeyboard.instance.isShiftPressed
        ? _ScrubPrecision.fine
        : _ScrubPrecision.normal;
    final precisionChanged = nextPrecision != previousPrecision;
    final usedPrecision =
        _usedPrecisionInDrag || nextPrecision != _ScrubPrecision.normal;
    final double nextFraction;
    if (usedPrecision) {
      final delta = width <= 0
          ? 0.0
          : (details.delta.dx / width) * nextPrecision.scale;
      nextFraction = (current + delta).clamp(0.0, 1.0);
    } else {
      nextFraction = _fractionAt(details.localPosition.dx, width);
    }
    final nextSegment = _segmentIndexAt(nextFraction);
    final crossedCut =
        widget.parts.length > 1 &&
        _lastDragSegment != null &&
        nextSegment != _lastDragSegment;

    if (precisionChanged && _isTouchDrag) {
      AppHaptics.light();
    } else if (crossedCut && _isTouchDrag) {
      AppHaptics.selection();
    }

    _update(() {
      _precision = nextPrecision;
      _usedPrecisionInDrag = usedPrecision;
      if (precisionChanged) {
        _syncVernierZoom(from: previousPrecision, to: nextPrecision);
      }
      if (!_isTouchDrag) {
        final dx = details.localPosition.dx;
        final dy = details.localPosition.dy;
        final insideBar =
            dx >= 0 && dx <= width && dy >= 0 && dy <= PlayerSeekBar.height;
        _hoverFraction = insideBar ? _fractionAt(dx, width) : null;
      }
      _dragFraction = nextFraction;
      _lastDragSegment = nextSegment;
      _syncActiveSegment(nextSegment);
    });
  }

  void _endDrag({required bool commit}) {
    _detachKeyboard();
    final fraction = _dragFraction;
    _update(() {
      _dragFraction = null;
      _isTouchDrag = false;
      _usedPrecisionInDrag = false;
      _precision = _ScrubPrecision.normal;
      _lastDragSegment = null;
      _syncActiveSegment(
        _hoverFraction == null ? null : _segmentIndexAt(_hoverFraction!),
      );
    });
    if (commit && fraction != null) _seekTo(fraction);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final seekable = widget.duration > Duration.zero;
    final partName = _partNameAt(_fractionOf(widget.position), l10n);
    final value = formatPlaybackPosition(widget.position);
    return Semantics(
      slider: true,
      label: l10n.playerSeekBarLabel,
      value: partName == null ? value : '$partName, $value',
      increasedValue: formatPlaybackPosition(_positionBy(PlayerSeekBar._step)),
      decreasedValue: formatPlaybackPosition(_positionBy(-PlayerSeekBar._step)),
      onIncrease: seekable
          ? () => widget.onSeek(_positionBy(PlayerSeekBar._step))
          : null,
      onDecrease: seekable
          ? () => widget.onSeek(_positionBy(-PlayerSeekBar._step))
          : null,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final played = _dragFraction ?? _fractionOf(widget.position);
          final buffered = _fractionOf(widget.buffered);
          final hover = _dragFraction == null ? _hoverFraction : null;
          final segmented = widget.parts.length > 1;
          final trackHeight = segmented
              ? (_activeSegment != null || _previousActiveSegment != null)
                    ? _raisedTrackHeight
                    : _restTrackHeight
              : _active
              ? _unsegmentedActiveTrackHeight
              : _restTrackHeight;
          final thumbWidth = _active ? _precision.thumbWidth : _thumbRestSize;
          final thumbHeight = _active ? _precision.thumbHeight : _thumbRestSize;
          final showVernier =
              _dragFraction != null && _precision != _ScrubPrecision.normal;

          return MouseRegion(
            cursor: seekable ? SystemMouseCursors.click : MouseCursor.defer,
            onHover: seekable
                ? (event) => _update(() {
                    _hoverFraction = _fractionAt(event.localPosition.dx, width);
                    if (_dragFraction == null) {
                      _syncActiveSegment(_segmentIndexAt(_hoverFraction!));
                    }
                  })
                : null,
            onExit: (_) => _update(() {
              _hoverFraction = null;
              if (_dragFraction == null) _syncActiveSegment(null);
            }),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              dragStartBehavior: DragStartBehavior.down,
              // Screen readers use the slider above; a tap action here would
              // seek to the middle of the bar.
              excludeFromSemantics: true,
              onTapUp: (details) =>
                  _seekTo(_fractionAt(details.localPosition.dx, width)),
              onPanStart: (details) => _startDrag(details, width),
              onPanUpdate: (details) => _updateDrag(details, width),
              onPanEnd: (_) => _endDrag(commit: true),
              onPanCancel: () => _endDrag(commit: false),
              child: SizedBox(
                key: const Key('player_seek_bar'),
                height: PlayerSeekBar.height,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // The time shows where a click or the drag would go;
                    // at rest the readout beside the bar has it.
                    if (_active && seekable)
                      _timeLabel(
                        fraction: hover ?? played,
                        text: _pointText(hover ?? played, l10n),
                        key: const Key('player_seek_bar_time'),
                      ),
                    Positioned(
                      left: 0,
                      right: 0,
                      top: _trackTop - trackHeight / 2,
                      height: trackHeight,
                      child: ClipRRect(
                        borderRadius: const BorderRadius.all(
                          Radius.circular(2),
                        ),
                        child: ClipPath(
                          key: const Key('player_seek_bar_track'),
                          clipBehavior: Clip.antiAlias,
                          clipper: SeekBarCuts(
                            cuts: _cutsNow(),
                            cutsAt: _cutsNow,
                            activeSegment: segmented ? _activeSegment : null,
                            previousActiveSegment: segmented
                                ? _previousActiveSegment
                                : null,
                            segmentHeightAt: segmented
                                ? _segmentHeightAt
                                : null,
                            reclip: _trackReclip,
                          ),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              const ColoredBox(color: _unplayedColor),
                              FractionallySizedBox(
                                alignment: Alignment.centerLeft,
                                widthFactor: buffered,
                                child: const ColoredBox(color: _bufferedColor),
                              ),
                              if (hover != null)
                                FractionallySizedBox(
                                  alignment: Alignment.centerLeft,
                                  widthFactor: hover,
                                  child: const ColoredBox(
                                    color: Colors.white24,
                                  ),
                                ),
                              FractionallySizedBox(
                                alignment: Alignment.centerLeft,
                                widthFactor: played,
                                child: ColoredBox(color: widget.color),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      top: _vernierTop,
                      height: _vernierHeight,
                      child: IgnorePointer(
                        child: ExcludeSemantics(
                          child: AnimatedOpacity(
                            key: const Key('player_seek_bar_vernier'),
                            opacity: showVernier ? 1 : 0,
                            duration: motionDuration(
                              context,
                              const Duration(milliseconds: 130),
                            ),
                            curve: Curves.easeOut,
                            child: CustomPaint(
                              painter: _VernierScalePainter(
                                fraction: played,
                                zoomProgress: _vernierZoom,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: played * width - _thumbMaxBox / 2,
                      top: _trackTop - _thumbMaxBox / 2,
                      width: _thumbMaxBox,
                      height: _thumbMaxBox,
                      child: Center(
                        child: AnimatedContainer(
                          key: const Key('player_seek_bar_thumb'),
                          duration: motionDuration(
                            context,
                            const Duration(milliseconds: 130),
                          ),
                          curve: Curves.easeOutCubic,
                          width: thumbWidth,
                          height: thumbHeight,
                          decoration: BoxDecoration(
                            color: widget.color,
                            borderRadius: const BorderRadius.all(
                              Radius.circular(2),
                            ),
                            boxShadow: const [
                              BoxShadow(color: Colors.black45, blurRadius: 6),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _timeLabel({
    required double fraction,
    required String text,
    Key? key,
  }) {
    return Positioned.fill(
      child: CustomSingleChildLayout(
        delegate: _TimeLabelPosition(fraction),
        // A pointer preview; the slider's value is where playback is.
        child: ExcludeSemantics(
          child: PixelSeparatedText(
            text,
            key: key,
            textAlign: TextAlign.center,
            style: playerTimeStyle,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }
}

class _TimeLabelPosition extends SingleChildLayoutDelegate {
  const _TimeLabelPosition(this.fraction);

  final double fraction;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(maxWidth: constraints.maxWidth);

  @override
  Offset getPositionForChild(Size size, Size childSize) => Offset(
    (fraction * size.width - childSize.width / 2).clamp(
      0.0,
      math.max(0.0, size.width - childSize.width),
    ),
    math.min(0.0, _trackTop - _raisedTrackHeight / 2 - childSize.height - 4),
  );

  @override
  bool shouldRelayout(_TimeLabelPosition oldDelegate) =>
      oldDelegate.fraction != fraction;
}

class _VernierScalePainter extends CustomPainter {
  const _VernierScalePainter({
    required this.fraction,
    required this.zoomProgress,
  }) : super(repaint: zoomProgress);

  static const _windowHalf = 88.0;

  /// Base tick spacing at 0.5× (zoom = 1.0); at 0.25× (zoom = 2.0) base ticks
  /// expand smoothly to 36 px while intermediate half (18 px) and quarter
  /// (9 px) ticks emerge between them.
  static const _baseStep = 18.0;
  static const _quarterStep = _baseStep / 4.0;

  final double fraction;

  /// 0.0 at 0.5× precision, 1.0 at 0.25× precision.
  final Animation<double> zoomProgress;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final t = zoomProgress.value.clamp(0.0, 1.0);
    final zoom = 1.0 + t;
    final thumbX = fraction * size.width;
    // Anchored to the timeline (independent of gear), so zooming around the
    // needle keeps the tick under the needle pinned while moving 1:1 with the
    // pointer in both 0.5× (zoom 1) and 0.25× (zoom 2).
    final basePos = thumbX * 2.0;
    final screenQuarterStep = _quarterStep * zoom;
    final centerTick = (basePos / _quarterStep).round();
    final radiusTicks = (_windowHalf / screenQuarterStep).ceil() + 2;
    final maxH = size.height - 1.0;
    final halfReveal = ((t - 0.08) / 0.72).clamp(0.0, 1.0);
    final quarterReveal = ((t - 0.25) / 0.75).clamp(0.0, 1.0);
    final paint = Paint()..strokeWidth = 1;

    for (var m = centerTick - radiusTicks; m <= centerTick + radiusTicks; m++) {
      final isBase = m % 4 == 0;
      final isHalf = !isBase && m % 2 == 0;
      if (isHalf && halfReveal <= 0.01) continue;
      if (!isBase && !isHalf && quarterReveal <= 0.01) continue;

      final tickX = thumbX + (m * _quarterStep - basePos) * zoom;
      if (tickX < 0 || tickX > size.width) continue;
      final dist = (tickX - thumbX).abs();
      if (dist > _windowHalf) continue;
      final falloff = math.pow(1.0 - dist / _windowHalf, 1.4).toDouble();

      final double baseAlpha;
      final double h;
      if (m % 20 == 0) {
        // Major tick (every 5th base tick).
        baseAlpha = 0.85;
        h = maxH;
      } else if (isBase) {
        baseAlpha = lerpDouble(0.42, 0.58, t)!;
        h = lerpDouble(maxH * 0.50, maxH * 0.68, t)!;
      } else if (isHalf) {
        baseAlpha = 0.48 * halfReveal;
        h = maxH * 0.50 * halfReveal;
      } else {
        baseAlpha = 0.30 * quarterReveal;
        h = maxH * 0.34 * quarterReveal;
      }

      final alpha = baseAlpha * falloff;
      if (alpha <= 0.01 || h <= 0.5) continue;
      paint.color = Colors.white.withValues(alpha: alpha);
      final x = tickX.roundToDouble() + 0.5;
      canvas.drawLine(Offset(x, 0), Offset(x, h), paint);
    }
  }

  @override
  bool shouldRepaint(_VernierScalePainter oldDelegate) =>
      oldDelegate.fraction != fraction ||
      oldDelegate.zoomProgress != zoomProgress;
}

/// The track with a gap at each cut, where the video shows through.
class SeekBarCuts extends CustomClipper<Path> {
  SeekBarCuts({
    required this.cuts,
    required this.cutsAt,
    this.activeSegment,
    this.previousActiveSegment,
    this.segmentHeightAt,
    super.reclip,
  });

  /// Where each cut is, as a share of the track, and how wide it is open.
  final List<({double fraction, double width})> cuts;

  /// The cuts as they are now, read again while they run in.
  final List<({double fraction, double width})> Function() cutsAt;

  /// Which chapter segment is currently raised, if any.
  final int? activeSegment;

  /// Which chapter segment is settling back to rest, if any.
  final int? previousActiveSegment;

  /// Height of each segment inside the clipped track box.
  final double Function(int index, double maxHeight)? segmentHeightAt;

  @override
  Path getClip(Size size) {
    final path = Path();
    final currentCuts = cutsAt();
    var left = 0.0;
    for (var i = 0; i <= currentCuts.length; i++) {
      final double right;
      if (i < currentCuts.length) {
        final cut = currentCuts[i];
        final x = cut.fraction * size.width;
        right = (x - cut.width / 2).clamp(0.0, size.width);
      } else {
        right = size.width;
      }
      if (right > left) {
        final height = (segmentHeightAt?.call(i, size.height) ?? size.height)
            .clamp(0.0, size.height);
        final top = (size.height - height) / 2;
        path.addRect(Rect.fromLTRB(left, top, right, top + height));
      }
      if (i < currentCuts.length) {
        final cut = currentCuts[i];
        final x = cut.fraction * size.width;
        left = math.max(left, (x + cut.width / 2).clamp(0.0, size.width));
      }
    }
    return path;
  }

  @override
  bool shouldReclip(SeekBarCuts oldClipper) =>
      !_sameCuts(oldClipper.cuts, cuts) ||
      oldClipper.activeSegment != activeSegment ||
      oldClipper.previousActiveSegment != previousActiveSegment;

  static bool _sameCuts(
    List<({double fraction, double width})> a,
    List<({double fraction, double width})> b,
  ) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
