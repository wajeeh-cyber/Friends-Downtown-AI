import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:freind_resturent/api.dart';
import 'package:freind_resturent/main.dart';

class TestKitchen extends RestaurantApi {
  final requests = <Json>[];
  @override
  Future<dynamic> call(
    String path, {
    String method = 'GET',
    Json? data,
    Map<String, String> headers = const {},
  }) async {
    requests.add({...?data});
    return {
      'answer': 'Kitchen selection: PKR 740',
      'mode': 'planner',
      'notice': 'Friends menu planner',
      'sources': [],
      'context': {'kind': 'meal', 'people': 2, 'budget': 1200},
      'package': {'total': 740},
    };
  }
}

void main() {
  testWidgets(
    'planner remembers choices and opens the menu without submitting an order',
    (tester) async {
      final api = TestKitchen();
      addTearDown(() => api.client.close(force: true));
      var opened = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChatPage(api: api, openMenu: () => opened = true),
          ),
        ),
      );
      await tester.tap(find.text('2 log, PKR 1200, spicy burger package'));
      await tester.pumpAndSettle();
      expect(find.text('Kitchen selection: PKR 740'), findsOneWidget);
      await tester.ensureVisible(find.text('Choose items in Menu'));
      await tester.tap(find.text('Choose items in Menu'));
      expect(opened, isTrue);
      await tester.enterText(find.byType(TextField), 'fries bhi');
      await tester.tap(find.byTooltip('Send message'));
      await tester.pumpAndSettle();
      expect(api.requests.last['context']['budget'], 1200);
      expect(api.requests.last['message'], 'fries bhi');
      expect(tester.takeException(), isNull);
    },
  );
}
