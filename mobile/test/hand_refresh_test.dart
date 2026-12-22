import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:freind_resturent/hand_refresh.dart';

Widget screen(
  RefreshCallback refresh, {
  bool reduceMotion = false,
  GlobalKey<RefreshIndicatorState>? indicatorKey,
}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduceMotion),
    child: Scaffold(
      body: HandRefresh(
        indicatorKey: indicatorKey,
        onRefresh: refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: ClampingScrollPhysics(),
          ),
          children: const [Text('Menu contents')],
        ),
      ),
    ),
  ),
);

void main() {
  const hand = Key('refresh-hand');
  testWidgets(
    'A short pull cancels; a full pull lifts the page and refreshes',
    (tester) async {
      final request = Completer<void>();
      var refreshes = 0;
      await tester.pumpWidget(
        screen(() {
          refreshes++;
          return request.future;
        }),
      );
      final contents = find.text('Menu contents');
      final atRest = tester.getTopLeft(contents);
      await tester.drag(find.byType(ListView), const Offset(0, 55));
      await tester.pumpAndSettle();
      expect(refreshes, 0);
      expect(find.byKey(hand), findsNothing);
      expect(tester.getTopLeft(contents), atRest);

      await tester.drag(find.byType(ListView), const Offset(0, 380));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byKey(hand), findsOneWidget);
      expect(tester.getTopLeft(contents).dy, greaterThan(atRest.dy));
      expect(refreshes, 1);
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.getTopLeft(contents), atRest);
      expect(find.byKey(hand), findsNothing);

      await tester.drag(find.byType(ListView), const Offset(0, 380));
      await tester.pump(const Duration(milliseconds: 200));
      expect(refreshes, 1);
      request.complete();
      await tester.pumpAndSettle();
    },
  );

  testWidgets('Reduced motion still refreshes without the hand', (
    tester,
  ) async {
    var refreshes = 0;
    await tester.pumpWidget(
      screen(() async {
        refreshes++;
      }, reduceMotion: true),
    );
    await tester.drag(find.byType(ListView), const Offset(0, 380));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byKey(hand), findsNothing);
    await tester.pumpAndSettle();
    expect(refreshes, 1);
  });

  testWidgets('The toolbar can play the same hand without a drag', (
    tester,
  ) async {
    final indicator = GlobalKey<RefreshIndicatorState>();
    var refreshes = 0;
    await tester.pumpWidget(
      screen(() async {
        refreshes++;
      }, indicatorKey: indicator),
    );
    final contents = find.text('Menu contents');
    final atRest = tester.getTopLeft(contents);
    indicator.currentState!.show();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byKey(hand), findsOneWidget);
    expect(tester.getTopLeft(contents).dy, greaterThan(atRest.dy));
    expect(refreshes, 1);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(contents), atRest);
  });
}
