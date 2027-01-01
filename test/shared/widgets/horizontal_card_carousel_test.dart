import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:iris/shared/widgets/horizontal_card_carousel.dart';

import '../../helpers/test_app.dart';
import '../../helpers/test_window.dart';

void main() {
  testWidgets(
    'mirrors edge scroll tooltips and scrolls forward in RTL on desktop',
    (tester) async {
      setTestWindowSize(tester, TestWindowSizes.desktop);
      await tester.pumpWidget(
        testApp(
          Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: HorizontalCardCarousel(
                itemCount: 15,
                cardWidth: 168,
                itemBuilder: (_, index) => SizedBox(
                  height: 240,
                  child: Center(child: Text('Card $index')),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // In RTL, advancing forward goes to the left.
      expect(find.byTooltip('Scroll left'), findsOneWidget);
      expect(find.byTooltip('Scroll right'), findsNothing);

      await tester.tap(find.byTooltip('Scroll left'));
      await tester.pumpAndSettle();

      expect(find.byTooltip('Scroll right'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}
