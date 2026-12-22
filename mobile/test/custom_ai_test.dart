import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:freind_resturent/api.dart';

void main() {
  test('Meal planning stays local and restaurant questions go to AI', () {
    expect(RestaurantApi.useRestaurantModel('2 people under PKR 900'), isFalse);
    expect(RestaurantApi.useRestaurantModel('Another option'), isFalse);
    expect(RestaurantApi.useRestaurantModel('biryani kitne ki hai'), isTrue);
  });
  test('Flutter to Node to FastAPI', () async {
    final api = RestaurantApi();
    addTearDown(() => api.client.close(force: true));
    final msg = await api.call('/chat', method: 'POST', data: {
      'restaurantQuestion': true, 'message': 'biryani kitne ki hai',
    });
    expect(msg['mode'], 'custom');
    expect(msg['answer'], contains('PKR'));
    final jpeg = base64Encode(await File('assets/images/menu/3103.jpg').readAsBytes());
    final result = await api.call('/food-photo', method: 'POST', data: {
      'jpeg': jpeg, 'consent': true,
    });
    expect(result['dish'], 'Biryani');
    expect(result['ingredients'], contains('rice'));
    expect(result['ids'], contains(3103));
    print('E2E PASS: ${msg['answer']} / ${result['dish']} / ${result['ingredients']}');
  }, skip: !const bool.fromEnvironment('FRIENDS_E2E'));
}
