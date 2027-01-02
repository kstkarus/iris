import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haptic_feedback/haptic_feedback.dart';

import 'package:iris/features/player/domain/entities/player_skip_segment.dart';
import 'package:iris/features/player/domain/player_timeline_parts.dart';
import 'package:iris/features/player/presentation/widgets/player_seek_bar.dart';

import '../../../../helpers/record_haptics.dart';
import '../../../../helpers/test_app.dart';

void main() {
  testWidgets('shows a time only where the pointer would seek to', (
    tester,
  ) async {
    Duration? seeked;
    await tester.pumpWidget(
      _app(
        PlayerSeekBar(
          position: const Duration(minutes: 5),
          duration: const Duration(minutes: 20),
          buffered: const Duration(minutes: 6),
          color: Colors.blue,
          onSeek: (position) => seeked = position,
        ),
      ),
    );

    final time = find.byKey(const Key('player_seek_bar_time'));
    expect(time, findsNothing, reason: 'the readout beside it has the time');

    final bar = tester.getRect(find.byKey(const Key('player_seek_bar')));
    final middle = Offset(bar.center.dx, bar.bottom - 20);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(middle);
    await tester.pump();
    expect(
      find.descendant(
        of: time,
        matching: find.text('10:00', findRichText: true),
      ),
      findsOneWidget,
    );

    await tester.tapAt(middle);
    expect(seeked, const Duration(minutes: 10));

    await mouse.moveTo(Offset.zero);
    await tester.pump();
    expect(time, findsNothing);
  });

  testWidgets('hides pointer and drag time preview until duration is known', (
    tester,
  ) async {
    Duration? seeked;
    await tester.pumpWidget(
      _app(
        PlayerSeekBar(
          position: Duration.zero,
          duration: Duration.zero,
          buffered: Duration.zero,
          color: Colors.blue,
          onSeek: (position) => seeked = position,
        ),
      ),
    );

    final time = find.byKey(const Key('player_seek_bar_time'));
    final bar = tester.getRect(find.byKey(const Key('player_seek_bar')));
    final middle = Offset(bar.center.dx, bar.bottom - 20);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(middle);
    await tester.pump();
    expect(time, findsNothing);

    await tester.dragFrom(middle, const Offset(40, 0));
    await tester.pump();
    expect(time, findsNothing);
    expect(seeked, isNull);
  });

  testWidgets('screen readers get a slider that moves by a step', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final seeks = <Duration>[];
    await tester.pumpWidget(
      _app(_bar(position: const Duration(minutes: 5), onSeek: seeks.add)),
    );

    final data = _sliderData(tester);
    expect(data.flagsCollection.isSlider, isTrue);
    expect(data.label, 'Playback position');
    expect(data.value, '5:00');
    expect(data.increasedValue, '5:10');
    expect(data.decreasedValue, '4:50');
    expect(
      data.hasAction(SemanticsAction.tap),
      isFalse,
      reason: 'a double tap would seek to the middle of the bar',
    );

    tester.semantics.increase(find.semantics.byLabel('Playback position'));
    tester.semantics.decrease(find.semantics.byLabel('Playback position'));
    expect(seeks, [
      const Duration(minutes: 5, seconds: 10),
      const Duration(minutes: 4, seconds: 50),
    ]);

    semantics.dispose();
  });

  testWidgets('the slider stops at either end of the video', (tester) async {
    final semantics = tester.ensureSemantics();
    final seeks = <Duration>[];
    await tester.pumpWidget(
      _app(
        _bar(
          position: const Duration(minutes: 19, seconds: 55),
          onSeek: seeks.add,
        ),
      ),
    );
    expect(_sliderData(tester).increasedValue, '20:00');
    tester.semantics.increase(find.semantics.byLabel('Playback position'));
    expect(seeks.last, const Duration(minutes: 20));

    await tester.pumpWidget(
      _app(_bar(position: const Duration(seconds: 4), onSeek: seeks.add)),
    );
    expect(_sliderData(tester).decreasedValue, '0:00');
    tester.semantics.decrease(find.semantics.byLabel('Playback position'));
    expect(seeks.last, Duration.zero);

    semantics.dispose();
  });

  testWidgets('the pointer preview is not announced', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      _app(_bar(position: const Duration(minutes: 5), onSeek: (_) {})),
    );

    final bar = tester.getRect(find.byKey(const Key('player_seek_bar')));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(Offset(bar.center.dx, bar.bottom - 20));
    await tester.pump();

    expect(find.text('10:00'), findsOneWidget, reason: 'the preview shows');
    expect(find.bySemanticsLabel('10:00'), findsNothing);
    expect(_sliderData(tester).value, '5:00');

    semantics.dispose();
  });

  testWidgets('names the part under the pointer and for screen readers', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      _app(
        _bar(
          position: const Duration(minutes: 1),
          onSeek: (_) {},
          parts: _parts,
        ),
      ),
    );
    expect(_sliderData(tester).value, 'Opening, 1:00');

    final bar = tester.getRect(find.byKey(const Key('player_seek_bar')));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(Offset(bar.center.dx, bar.bottom - 20));
    await tester.pump();
    expect(
      find.descendant(
        of: find.byKey(const Key('player_seek_bar_time')),
        matching: find.textContaining(
          RegExp(r'Part A.*10:00'),
          findRichText: true,
        ),
      ),
      findsOneWidget,
      reason: 'a chapter goes by its own name',
    );

    await mouse.moveTo(Offset(bar.left + bar.width * 0.02, bar.bottom - 20));
    await tester.pump();
    expect(
      find.descendant(
        of: find.byKey(const Key('player_seek_bar_time')),
        matching: find.text('0:24', findRichText: true),
      ),
      findsOneWidget,
      reason: 'a stretch without a name shows the time alone',
    );

    semantics.dispose();
  });

  testWidgets('chapter labels fit with inherited style and enlarged text', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: DefaultTextStyle(
            style: const TextStyle(letterSpacing: 1),
            child: _bar(
              position: const Duration(minutes: 1),
              onSeek: (_) {},
              parts: _parts,
            ),
          ),
        ),
      ),
    );
    final bar = tester.getRect(find.byKey(const Key('player_seek_bar')));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(Offset(bar.center.dx, bar.bottom - 20));
    await tester.pump();

    final label = tester.renderObject<RenderParagraph>(
      find.descendant(
        of: find.byKey(const Key('player_seek_bar_time')),
        matching: find.byType(RichText),
      ),
    );
    expect(
      label.getMaxIntrinsicWidth(double.infinity),
      lessThanOrEqualTo(label.size.width),
      reason: 'the whole time fits its box',
    );
    expect(
      tester.getRect(find.byKey(const Key('player_seek_bar_time'))).bottom,
      lessThanOrEqualTo(
        tester.getRect(find.byKey(const Key('player_seek_bar_track'))).top,
      ),
      reason: 'the preview stays above the seek track',
    );
  });

  testWidgets(
    'shows new chapter cuts without animation when motion is reduced',
    (tester) async {
      await tester.pumpWidget(
        _app(_bar(position: Duration.zero, onSeek: (_) {}), noMotion: true),
      );
      await tester.pumpWidget(
        _app(
          _bar(position: Duration.zero, onSeek: (_) {}, parts: _parts),
          noMotion: true,
        ),
      );
      expect(_cutWidths(tester), hasLength(3));
      expect(_cutWidths(tester), everyElement(greaterThan(0)));
      expect(tester.hasRunningAnimations, isFalse);
    },
  );

  testWidgets(
    'touch vertical lift slows scrubbing without jumps, narrows thumb, and shows vernier',
    (tester) async {
      Duration? seeked;
      await tester.pumpWidget(
        _app(
          _bar(position: const Duration(minutes: 5), onSeek: (d) => seeked = d),
        ),
      );

      final bar = tester.getRect(find.byKey(const Key('player_seek_bar')));
      // Track centre is 32 px from the top of the 52 px seek bar.
      final trackY = bar.top + 32;
      final start = Offset(bar.left + 200, trackY); // 50% = 10:00

      final touch = await tester.startGesture(start);
      // Cross touch slop horizontally to start at 1×: +20 px = +1:00 -> 11:00.
      await touch.moveBy(const Offset(20, 0));
      await tester.pumpAndSettle();
      expect(_thumbSize(tester), const Size(18, 18));
      expect(_vernierOpacity(tester), 0);

      // Lift 60 px above track -> 0.5× half speed, thumb narrows, vernier appears.
      await touch.moveBy(const Offset(0, -60));
      await tester.pumpAndSettle();
      expect(_thumbSize(tester), const Size(6, 18));
      expect(_vernierOpacity(tester), 1);

      // Hysteresis: dropping 18 px (still 42 px above track, > 36 exit threshold)
      // stays in 0.5× without flickering back to 1×.
      await touch.moveBy(const Offset(0, 18));
      await tester.pumpAndSettle();
      expect(_thumbSize(tester), const Size(6, 18));

      // Move +40 px at 0.5× -> +20 px of timeline = +1:00 -> 12:00.
      await touch.moveBy(const Offset(40, 0));
      await tester.pump();

      // Lift to 116 px above track -> 0.25× fine needle.
      await touch.moveBy(const Offset(0, -74));
      await tester.pumpAndSettle();
      expect(_thumbSize(tester), const Size(3, 20));
      expect(_vernierOpacity(tester), 1);

      // Move +40 px at 0.25× -> +10 px of timeline = +0:30 -> 12:30.
      await touch.moveBy(const Offset(40, 0));
      await tester.pump();

      // Lower back onto track -> returns to 1× without jumping back to raw dx.
      await touch.moveBy(const Offset(0, 116));
      await tester.pumpAndSettle();
      expect(_thumbSize(tester), const Size(18, 18));
      expect(_vernierOpacity(tester), 0);

      await touch.up();
      await tester.pumpAndSettle();
      expect(seeked, const Duration(minutes: 12, seconds: 30));
    },
  );

  testWidgets(
    'mouse drag ignores vertical drift and uses Shift for fine scrubbing',
    (tester) async {
      Duration? seeked;
      await tester.pumpWidget(
        _app(
          _bar(position: const Duration(minutes: 5), onSeek: (d) => seeked = d),
        ),
      );

      final bar = tester.getRect(find.byKey(const Key('player_seek_bar')));
      final trackY = bar.top + 32;
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset(bar.left + 200, trackY));
      await mouse.down(Offset(bar.left + 200, trackY));

      // Vertical mouse drift upward must not trigger touch precision slowdown.
      await mouse.moveBy(const Offset(40, -120));
      await tester.pumpAndSettle();
      expect(_thumbSize(tester), const Size(18, 18));
      expect(_vernierOpacity(tester), 0);

      // Holding Shift mid-drag engages 0.25× fine mode immediately.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect(_thumbSize(tester), const Size(3, 20));
      expect(_vernierOpacity(tester), 1);

      // Move +40 px at 0.25× -> +10 px of timeline = +0:30 (from 12:00 to 12:30).
      await mouse.moveBy(const Offset(40, 0));
      await tester.pump();

      // Releasing Shift returns to 1× without jumping.
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect(_thumbSize(tester), const Size(18, 18));
      expect(_vernierOpacity(tester), 0);

      await mouse.up();
      await tester.pumpAndSettle();
      expect(seeked, const Duration(minutes: 12, seconds: 30));
    },
  );

  testWidgets(
    'touch drag fires selection haptic on chapter cuts and light haptic on precision gear changes',
    (tester) async {
      final haptics = recordHaptics();
      await tester.pumpWidget(
        _app(
          _bar(
            position: const Duration(minutes: 1),
            onSeek: (_) {},
            parts: _parts,
          ),
        ),
      );

      final bar = tester.getRect(find.byKey(const Key('player_seek_bar')));
      final trackY = bar.top + 32;
      // Start in Opening (1:00 = 5% -> x = 20).
      final touch = await tester.startGesture(Offset(bar.left + 20, trackY));

      // Move inside Opening (still < 10% = x 40): ordinary drag stays silent.
      await touch.moveBy(const Offset(10, 0));
      await tester.pump();
      expect(haptics, isEmpty);

      // Cross cut at 2:00 (10% = x 40) into Part A -> selection haptic.
      await touch.moveBy(const Offset(30, 0));
      await tester.pump();
      expect(haptics, [HapticsType.selection]);

      // Move further inside Part A: stays silent.
      await touch.moveBy(const Offset(40, 0));
      await tester.pump();
      expect(haptics, [HapticsType.selection]);

      // Lift into 0.5× precision -> light haptic.
      await touch.moveBy(const Offset(0, -60));
      await tester.pump();
      expect(haptics, [HapticsType.selection, HapticsType.light]);

      // Lift into 0.25× precision -> another light haptic.
      await touch.moveBy(const Offset(0, -60));
      await tester.pump();
      expect(haptics, [
        HapticsType.selection,
        HapticsType.light,
        HapticsType.light,
      ]);

      await touch.up();
      await tester.pumpAndSettle();
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'raises only the active chapter segment and honours reduced motion',
    (tester) async {
      await tester.pumpWidget(
        _app(
          _bar(
            position: const Duration(minutes: 1),
            onSeek: (_) {},
            parts: _parts,
          ),
          noMotion: true,
        ),
      );

      final bar = tester.getRect(find.byKey(const Key('player_seek_bar')));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);

      // Hover over Part A (segment index 2, 10:00 = middle).
      await mouse.moveTo(Offset(bar.center.dx, bar.top + 32));
      await tester.pump();

      expect(tester.hasRunningAnimations, isFalse);
      final clipper =
          tester
                  .widget<ClipPath>(
                    find.byKey(const Key('player_seek_bar_track')),
                  )
                  .clipper!
              as SeekBarCuts;
      expect(clipper.activeSegment, 2);
      expect(clipper.segmentHeightAt!(2, 7.0), 7.0);
      expect(clipper.segmentHeightAt!(1, 7.0), 4.0);
      expect(clipper.segmentHeightAt!(3, 7.0), 4.0);

      // Leaving the bar restores rest track height immediately.
      await mouse.moveTo(Offset.zero);
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);
      expect(
        tester.getRect(find.byKey(const Key('player_seek_bar_track'))).height,
        4.0,
      );
    },
  );

  testWidgets(
    'vernier zoom transitions smoothly between 0.5× and 0.25× and immediately with reduced motion',
    (tester) async {
      await tester.pumpWidget(
        _app(
          _bar(position: const Duration(minutes: 5), onSeek: (_) {}),
          noMotion: true,
        ),
      );
      final bar = tester.getRect(find.byKey(const Key('player_seek_bar')));
      final trackY = bar.top + 32;
      final touch = await tester.startGesture(Offset(bar.left + 200, trackY));
      await touch.moveBy(const Offset(20, 0));
      await touch.moveBy(const Offset(0, -60)); // 0.5×
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);
      await touch.moveBy(const Offset(0, -60)); // 0.25×
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);
      await touch.up();
      await tester.pump();
    },
  );

  testWidgets(
    'mouse drag across chapters keeps hover preview at release point instead of snapping back',
    (tester) async {
      await tester.pumpWidget(
        _app(
          _bar(
            position: const Duration(minutes: 1),
            onSeek: (_) {},
            parts: _parts,
          ),
          noMotion: true,
        ),
      );

      final bar = tester.getRect(find.byKey(const Key('player_seek_bar')));
      final trackY = bar.top + 32;
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      // Hover inside Opening (5% = x 20 -> 1:00).
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(Offset(bar.left + 20, trackY));
      await tester.pump();
      expect(
        find.descendant(
          of: find.byKey(const Key('player_seek_bar_time')),
          matching: find.textContaining(
            RegExp(r'Opening.*1:00'),
            findRichText: true,
          ),
        ),
        findsOneWidget,
      );

      // Drag with mouse to Part A (50% = x 200 -> 10:00) and release without
      // moving the cursor afterwards.
      await mouse.down(Offset(bar.left + 20, trackY));
      await mouse.moveTo(Offset(bar.left + 200, trackY));
      await tester.pump();
      await mouse.up();
      await tester.pump();

      expect(
        find.descendant(
          of: find.byKey(const Key('player_seek_bar_time')),
          matching: find.textContaining(
            RegExp(r'Part A.*10:00'),
            findRichText: true,
          ),
        ),
        findsOneWidget,
      );
      final clipper =
          tester
                  .widget<ClipPath>(
                    find.byKey(const Key('player_seek_bar_track')),
                  )
                  .clipper!
              as SeekBarCuts;
      expect(clipper.activeSegment, 2);
    },
  );

  testWidgets(
    'unmounting mid-drag releases active hold and detaches Shift keyboard listener',
    (tester) async {
      final activeEvents = <bool>[];
      await tester.pumpWidget(
        _app(
          PlayerSeekBar(
            position: const Duration(minutes: 5),
            duration: const Duration(minutes: 20),
            buffered: const Duration(minutes: 6),
            color: Colors.blue,
            onSeek: (_) {},
            onActiveChanged: activeEvents.add,
          ),
        ),
      );

      final bar = tester.getRect(find.byKey(const Key('player_seek_bar')));
      final trackY = bar.top + 32;
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await mouse.addPointer(location: Offset(bar.left + 200, trackY));
      await mouse.down(Offset(bar.left + 200, trackY));
      await mouse.moveBy(const Offset(40, 0));
      await tester.pumpAndSettle();

      expect(activeEvents, [true]);
      expect(_thumbSize(tester), const Size(3, 20));

      // Unmount while dragging with Shift held.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(activeEvents, [true, false]);

      // Releasing Shift after dispose must not throw.
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      expect(tester.takeException(), isNull);
      await mouse.up();
    },
  );
}

Size _thumbSize(WidgetTester tester) =>
    tester.getSize(find.byKey(const Key('player_seek_bar_thumb')));

double _vernierOpacity(WidgetTester tester) => tester
    .widget<AnimatedOpacity>(find.byKey(const Key('player_seek_bar_vernier')))
    .opacity;

final _parts = [
  const PlayerTimelinePart(start: Duration.zero, end: Duration(seconds: 30)),
  const PlayerTimelinePart(
    start: Duration(seconds: 30),
    end: Duration(minutes: 2),
    kind: PlayerSkipKind.opening,
  ),
  const PlayerTimelinePart(
    start: Duration(minutes: 2),
    end: Duration(minutes: 18),
    title: 'Part A',
  ),
  const PlayerTimelinePart(
    start: Duration(minutes: 18),
    end: Duration(minutes: 20),
    kind: PlayerSkipKind.ending,
  ),
];

List<double> _cutWidths(WidgetTester tester) {
  final clip = tester.widget<ClipPath>(
    find.byKey(const Key('player_seek_bar_track')),
  );
  return [for (final cut in (clip.clipper! as SeekBarCuts).cutsAt()) cut.width];
}

Widget _app(Widget child, {bool noMotion = false}) {
  final bar = Scaffold(
    body: Center(child: SizedBox(width: 400, child: child)),
  );
  return testApp(
    noMotion
        ? Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: bar,
            ),
          )
        : bar,
  );
}

PlayerSeekBar _bar({
  required Duration position,
  required ValueChanged<Duration> onSeek,
  List<PlayerTimelinePart> parts = const [],
}) {
  return PlayerSeekBar(
    position: position,
    duration: const Duration(minutes: 20),
    buffered: const Duration(minutes: 6),
    color: Colors.blue,
    onSeek: onSeek,
    parts: parts,
  );
}

SemanticsData _sliderData(WidgetTester tester) {
  return tester
      .getSemantics(find.byKey(const Key('player_seek_bar')))
      .getSemanticsData();
}
