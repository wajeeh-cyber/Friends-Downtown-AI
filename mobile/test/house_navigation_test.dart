import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:freind_resturent/house_navigation.dart';

void main() {
  for (final reduceMotion in [false, true]) {
    testWidgets(
      'Tab selection and highlight with reduced motion=$reduceMotion',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(320, 700);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        var index = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(
                disableAnimations: reduceMotion,
                textScaler: const TextScaler.linear(2),
              ),
              child: StatefulBuilder(
                builder: (context, setState) => Scaffold(
                  body: Text('Page: $index'),
                  bottomNavigationBar: HouseNavigation(
                    selectedIndex: index,
                    onSelected: (value) => setState(() => index = value),
                  ),
                ),
              ),
            ),
          ),
        );
        final highlight = find.byKey(const ValueKey('tab-highlight'));
        final start = tester.getCenter(highlight).dx;
        await tester.tap(find.text('My Table'));
        await tester.pump();
        expect(find.text('Page: 4'), findsOneWidget);
        expect(find.bySemanticsLabel('My Table'), findsOneWidget);

        await tester.pump(const Duration(milliseconds: 90));
        final midpoint = tester.getCenter(highlight).dx;
        await tester.pumpAndSettle();
        final end = tester.getCenter(highlight).dx;
        expect(end, greaterThan(start));
        expect(midpoint, reduceMotion ? end : inExclusiveRange(start, end));
        expect(tester.takeException(), isNull);
      },
    );
  }
}
