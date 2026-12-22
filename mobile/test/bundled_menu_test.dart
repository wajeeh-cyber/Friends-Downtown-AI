import 'package:flutter_test/flutter_test.dart';
import 'package:freind_resturent/api.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'the device menu and meal guide work without an HTTP build flag',
    () async {
      final api = RestaurantApi();
      addTearDown(() => api.client.close(force: true));
      final menu = await api.call('/menu');
      final products = (menu['products'] as List).cast<Json>();
      expect(products.length, greaterThanOrEqualTo(90));
      final pizza = products.singleWhere((item) => item['id'] == 1101);
      expect(pizza['photoPath'], 'assets/images/menu/1101.jpg');
      expect(pizza['photoIllustrative'], isTrue);
      final missing = products.singleWhere((item) => item['id'] == 1105);
      expect(missing['photoPath'], isNull);
      expect(missing['photoIllustrative'], isNull);
      final nineInch = (pizza['variants'] as List).cast<Json>().singleWhere(
        (variant) => variant['name'] == '9"',
      );
      expect(pizza['price'] + nineInch['price'], 650);
      final guide = await api.call(
        '/chat',
        method: 'POST',
        data: {'message': '2 people, pizza under PKR 1500'},
      );
      expect(guide['mode'], 'planner');
      expect(guide['notice'], 'On-device menu guide');
      expect(guide['package']['budget'], 1500);
      expect(guide['package']['lines'].single['quantity'], 2);
    },
  );
}
