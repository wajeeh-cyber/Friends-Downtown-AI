import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:freind_resturent/api.dart';
import 'package:freind_resturent/main.dart';

void main() {
  final p = <String, dynamic>{
    'id': 1,
    'name': 'Test Pizza',
    'category': 'Pizza',
    'catalog': 'downtown',
    'available': true,
    'price': 450,
    'variants': [
      {'name': 'Small', 'price': 0},
      {'name': 'Large', 'price': 150},
    ],
    'addons': [
      {'name': 'Dip', 'price': 50},
    ],
    'spiceOptions': ['Normal', 'Hot'],
  };
  final row = <String, dynamic>{
    'productId': 1,
    'name': 'Test Pizza',
    'quantity': 2,
    'variant': 'Large',
    'addons': [
      {'name': 'Dip', 'price': 1},
    ],
    'spice': 'Hot',
    'unit': 1,
    'displayUnit': 1,
    'participant': 'Guest A',
  };
  test(
    'saved and group lines use current prices and reject missing options',
    () {
      final l = pricedLine(row, [p]);
      expect(l['displayUnit'], 650);
      expect(l['participant'], 'Guest A');
      for (final changes in [
        {'available': false},
        {'addons': []},
        {
          'variants': [
            {'name': 'Another', 'price': 0},
          ],
        },
        {
          'spiceOptions': ['Normal'],
        },
      ]) {
        expect(
          () => pricedLine(row, [
            {...p, ...changes},
          ]),
          throwsFormatException,
        );
      }
    },
  );
  testWidgets(
    'meal review blocks an over-budget package and lets a guest replace it',
    (tester) async {
      List<Json>? added;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) => Scaffold(
              body: FilledButton(
                onPressed: () async {
                  added = await Navigator.push<List<Json>>(
                    c,
                    MaterialPageRoute(
                      builder: (_) => MealReview(
                        menu: [p],
                        raw: [row],
                        title: 'Review',
                        budget: 500,
                      ),
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('Over budget by PKR 800'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Add reviewed meal to cart'),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.text('Replace / customize'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pizza · Test Pizza · from PKR 450'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Use this selection'));
      await tester.tap(find.text('Use this selection'));
      await tester.pumpAndSettle();
      expect(find.text('Remaining budget · PKR 50'), findsOneWidget);
      await tester.tap(find.text('Add reviewed meal to cart'));
      await tester.pumpAndSettle();
      expect(added?.single['displayUnit'], 450);
      expect(added?.single['participant'], 'Guest A');
    },
  );
}
