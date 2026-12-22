import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:freind_resturent/main.dart';

void main() {
  testWidgets('menu portions open with decoded API types', (tester) async {
    final fixture = Platform.environment['FRIENDS_MENU_FIXTURE'];
    final data = fixture == null
        ? jsonDecode(
            '{"products":[{"id":1,"name":"Chicken Tikka","category":"Favorite Pizza","catalog":"downtown","price":470,"variants":[{"name":"7-inch","price":0}],"available":true,"addons":[]}]}',
          )
        : jsonDecode(File(fixture).readAsStringSync());
    var count = 0;
    for (final p in data['products']) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CustomizeSheet(key: ValueKey(p['id']), product: p),
          ),
        ),
      );
      expect(tester.takeException(), isNull, reason: p['name']);
      expect(find.text(p['name']), findsOneWidget);
      expect(
        find.text(p['available'] ? 'Add to cart' : 'Currently unavailable'),
        findsOneWidget,
      );
      count++;
    }
    expect(count, greaterThan(0));
  });
  testWidgets('missing portions show recovery rather than a guessed price', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CustomizeSheet(
            product: {
              'name': 'Example',
              'price': 470,
              'variants': [],
              'available': true,
            },
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Back to menu'), findsOneWidget);
    expect(find.text('Add to cart'), findsNothing);
  });
}
