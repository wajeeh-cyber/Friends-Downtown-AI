import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:freind_resturent/main.dart';
import 'package:freind_resturent/bundled_menu.dart';

void main() {
  final deal = <String, dynamic>{
    'id': 2602,
    'name': 'Evening Deal',
    'catalog': 'downtown',
    'category': 'Timed Deals',
    'hoursPKT': [16, 19],
    'price': 1500,
    'variants': [
      {'name': 'Deal', 'price': 0},
    ],
    'addons': [],
  };
  final end = DateTime.utc(2026, 12, 21, 14);
  test('PKT opening, closing, midnight and staff pause', () {
    final closed = BundledMenu.atTime(deal, end);
    expect(closed['available'], false);
    expect(BundledMenu.nextChange([closed], end), const Duration(hours: 21));
    final start = end.subtract(const Duration(hours: 3));
    expect(BundledMenu.atTime(closed, start)['available'], true);
    expect(
      BundledMenu.atTime({...deal, 'available': false}, start)['available'],
      false,
    );
    final night = {
      ...deal,
      'hoursPKT': [21, 24],
    };
    final midnight = end.add(const Duration(hours: 5));
    expect(
      BundledMenu.nextChange([
        night,
      ], midnight.subtract(const Duration(seconds: 1))),
      const Duration(seconds: 1),
    );
    expect(BundledMenu.atTime(night, midnight)['available'], false);
  });
  for (final stale in [false, true]) {
    testWidgets(
      stale
          ? 'late tap cannot add expired deal'
          : 'open details update automatically',
      (t) async {
        var now = end.subtract(const Duration(seconds: 1));
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: CustomizeSheet(
                product: BundledMenu.atTime(deal, now),
                clock: () => now,
              ),
            ),
          ),
        );
        final add = find.text('Add to cart');
        expect(add, findsOneWidget);
        await t.ensureVisible(add);
        now = end;
        if (stale) {
          await t.tap(add);
        }
        await t.pump(stale ? Duration.zero : const Duration(seconds: 1));
        expect(find.text('Currently unavailable'), findsOneWidget);
        await t.pumpWidget(const SizedBox());
      },
    );
  }
}
