import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:freind_resturent/api.dart';
import 'package:freind_resturent/main.dart';
import 'package:freind_resturent/local_menu_host.dart';
import 'package:freind_resturent/restaurant_index.dart';
import 'package:freind_resturent/bundled_menu.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('restaurant index retrieves the correct catalogue entries', () async {
    final menu = ((await BundledMenu.load())['products'] as List).cast<Json>();
    final index = RestaurantIndex.fit(menu);
    final missed = menu
        .where((p) => index.match("how much is ${p['name']}") != p['id'])
        .map((p) => p['name']);
    expect(missed, isEmpty);
    expect(index.match('Where is the airport'), isNull);
  });
  test('safety and prices come from the local guide', () async {
    Future<String> ask(String q) async =>
        (await LocalMenuHost.answer({'message': q}))['answer'];
    expect(await ask('how much is a singer burger'), contains('PKR 450'));
    expect(await ask('nuts in a burger'), contains('staff'));
    expect(await ask('do you deliver'), contains('pickup'));
    expect(
      await ask('two people pizza under fifteen hundred'),
      contains('subtotal'),
    );
  });
  testWidgets(
    'inline mic sends recognized words and speaks only the menu answer',
    (t) async {
      const channel = MethodChannel('friends/media');
      final messenger = t.binding.defaultBinaryMessenger;
      final replies = <String>[];
      messenger.setMockMethodCallHandler(channel, (c) async {
        if (c.method == 'listen') return 'how much is a zinger burger';
        if (c.method == 'say') replies.add(c.arguments as String);
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(body: ChatPage(api: _VoiceFixture())),
        ),
      );
      await t.tap(find.byTooltip('Ask by voice'));
      await t.pumpAndSettle();
      expect(replies.single, contains('rupees 450'));
      await t.enterText(find.byType(TextField), 'draft');
      await t.tap(find.byTooltip('Ask by voice'));
      await t.pumpAndSettle();
      expect(replies.length, 1);
      expect(find.text('draft how much is a zinger burger'), findsOneWidget);
    },
  );
}

class _VoiceFixture extends RestaurantApi {
  @override
  Future<dynamic> call(
    String path, {
    String method = 'GET',
    Json? data,
    Map<String, String> headers = const {},
  }) async {
    expect(path, '/chat');
    expect(data?['message'], 'how much is a zinger burger');
    return {'answer': 'Zinger Burger PKR 450', 'sources': []};
  }
}
