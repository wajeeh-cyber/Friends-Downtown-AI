import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:freind_resturent/api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:freind_resturent/main.dart';

void main() {
  final menu = [
    {'name': 'Zinger Burger', 'group': 'Fast Food'},
    {'name': 'Chicken Tikka', 'group': 'Pizza'},
  ];
  test('speech maps English, Roman Urdu and Urdu to menu quantities', () {
    for (final q in [
      'Mujhe do zinger burger chahiye',
      'two zinger burgers',
      'دو زنگر برگر',
    ]) {
      final r = voiceMatches(q, menu);
      expect(r.count, 2);
      expect(r.dishes.single, menu.first);
    }
    expect(voiceMatches('Chicken tikka pizza', menu).dishes.single, menu.last);
  });
  test('invalid or mixed requests cannot create a partial order', () {
    for (final q in [
      '21 zinger burger',
      '0 zinger burger',
      'burger aur fries',
      'unknown',
      '',
    ]) {
      expect(voiceMatches(q, menu).dishes, isEmpty);
    }
  });
  testWidgets(
    'voice draft requires review and unavailable matches stay disabled',
    (tester) async {
      const channel = MethodChannel('friends/media');
      final calls = <String>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (c) async {
        calls.add(c.method);
        return c.method == 'listen' ? 'two zinger burgers' : true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      var count = 0;
      final api = RestaurantApi();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChatPage(
              api: api,
              choose: (p, n) => count = n,
              menu: [
                for (final available in [true, false])
                  {
                    ...menu.first,
                    'category': 'Burgers',
                    'available': available,
                    'price': 450,
                    'variants': [
                      {'name': 'Standard', 'price': 0},
                    ],
                  },
              ],
            ),
          ),
        ),
      );
      for (final label in ['Voice order', 'Speak', 'Check menu']) {
        await tester.ensureVisible(find.text(label));
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }
      expect(calls, ['listen', 'say']);
      expect(count, 0);
      expect(
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(
                OutlinedButton,
                '2 × Zinger Burger · Burgers\nUnavailable',
              ),
            )
            .onPressed,
        isNull,
      );
      final select = find.textContaining('Review · From');
      await tester.ensureVisible(select);
      await tester.tap(select);
      await tester.pumpAndSettle();
      expect(count, 2);
    },
  );
  testWidgets('photo preview waits for consent before asking for suggestions', (
    tester,
  ) async {
    const channel = MethodChannel('friends/media');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      channel,
      (c) async => base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
      ),
    );
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final api = _PhotoApi();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChatPage(
            api: api,
            choose: (p, n) => fail('no automatic selection'),
          ),
        ),
      ),
    );
    for (final label in ['Identify food', 'Choose photo', 'Share & analyse']) {
      await tester.ensureVisible(find.text(label));
      expect(api.calls, 0);
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    expect(api.calls, 1);
    expect(find.textContaining('Possible dish: Pizza'), findsOneWidget);
  });
}

class _PhotoApi extends RestaurantApi {
  int calls = 0;
  @override
  Future<dynamic> call(
    String path, {
    String method = 'GET',
    Json? data,
    Map<String, String> headers = const {},
  }) async {
    expect(path, '/food-photo');
    expect(data?['consent'], true);
    calls++;
    return {
      'dish': 'Pizza',
      'ingredients': ['cheese'],
      'ids': [],
    };
  }
}
