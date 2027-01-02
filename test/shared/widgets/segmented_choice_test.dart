import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haptic_feedback/haptic_feedback.dart';

import 'package:iris/shared/widgets/segmented_choice.dart';

import '../../helpers/record_haptics.dart';

void main() {
  Future<void> pump(
    WidgetTester tester, {
    required int selected,
    bool disableAnimations = false,
    ValueChanged<int>? onSelected,
  }) {
    return tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: disableAnimations),
          child: Scaffold(
            body: Center(
              child: SizedBox(
                width: 300,
                child: SegmentedChoice<int>(
                  selected: selected,
                  onSelected: onSelected ?? (_) {},
                  options: const [
                    SegmentedOption(value: 0, label: 'Lower'),
                    SegmentedOption(value: 1, label: 'Standard'),
                    SegmentedOption(value: 2, label: 'Higher'),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Where the fill of the chosen cell starts, from the control's left.
  double fillLeft(WidgetTester tester) {
    final control = tester.getRect(find.byType(SegmentedChoice<int>));
    final fill = tester.getRect(find.byType(AnimatedPositioned));
    return fill.left - control.left;
  }

  testWidgets('reports the tapped option and vibrates for a changed choice', (
    tester,
  ) async {
    final effects = recordHaptics();
    int? picked;
    await pump(tester, selected: 1, onSelected: (value) => picked = value);

    await tester.tap(find.text('Standard'));
    await tester.pump();
    expect(effects, isEmpty);
    await tester.tap(find.text('Higher'));
    await tester.pump();

    expect(picked, 2);
    expect(effects, [HapticsType.selection]);
    await pump(tester, selected: 0);
    await tester.pumpAndSettle();
    expect(effects, [HapticsType.selection]);
  });

  testWidgets('slides the fill to a new choice', (tester) async {
    const inset = 2.0;
    const thirdLeft = inset + 2 * (300 - inset * 2) / 3;
    await pump(tester, selected: 0);
    expect(fillLeft(tester), closeTo(inset, 0.5));

    await pump(tester, selected: 2);
    await tester.pump(const Duration(milliseconds: 80));
    final midway = fillLeft(tester);
    expect(midway, greaterThan(inset + 1));
    expect(midway, lessThan(thirdLeft - 1));

    await tester.pumpAndSettle();
    expect(fillLeft(tester), closeTo(thirdLeft, 0.5));
  });

  testWidgets('moves at once when motion is reduced', (tester) async {
    const inset = 2.0;
    const thirdLeft = inset + 2 * (300 - inset * 2) / 3;
    await pump(tester, selected: 0, disableAnimations: true);

    await pump(tester, selected: 2, disableAnimations: true);
    await tester.pump();

    expect(fillLeft(tester), closeTo(thirdLeft, 0.5));
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('long labels wrap without shrinking one option', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.4)),
          child: Scaffold(
            body: Center(
              child: SizedBox(
                width: 272,
                child: SegmentedChoice<int>(
                  selected: 0,
                  onSelected: (_) {},
                  options: const [
                    SegmentedOption(value: 0, label: 'Popular'),
                    SegmentedOption(value: 1, label: 'Rating'),
                    SegmentedOption(value: 2, label: 'Newest'),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final control = tester.renderObject(find.byType(SegmentedChoice<int>));
    for (final label in ['Popular', 'Rating', 'Newest']) {
      final text = tester.renderObject(find.text(label));
      expect(
        text.getTransformTo(control).getMaxScaleOnAxis(),
        closeTo(1, 0.001),
      );
    }
    expect(tester.takeException(), isNull);
  });
}
