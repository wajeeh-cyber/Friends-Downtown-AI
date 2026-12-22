import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:freind_resturent/api.dart';
import 'package:freind_resturent/arrival.dart';
import 'package:freind_resturent/bundled_menu.dart';
import 'package:freind_resturent/house_navigation.dart';
import 'package:freind_resturent/main.dart';

class _ReviewApi extends RestaurantApi {
  _ReviewApi(this.menu);
  final Json menu;
  Json? order, reservation;
  bool failReservationRead = false;
  static const product = {
    'productId': 1101,
    'name': 'Chicken Tikka',
    'variant': '7"',
    'quantity': 1,
    'addons': <String>[],
    'spice': 'Normal',
    'instructions': '',
    'displayUnit': 470,
  };

  @override
  Future<dynamic> call(
    String path, {
    String method = 'GET',
    Json? data,
    Map<String, String> headers = const {},
  }) async {
    const total = {
      'subtotal': 470,
      'discount': 0,
      'delivery': 0,
      'tax': 0,
      'total': 470,
    };
    if (path == '/menu') return menu;
    if (path == '/checkout-options') return {'dineIn': true};
    const selectedTable = {'slot': 'review-slot', 'guests': 2};
    if (path == '/quote') {
      expect(data?['table'], selectedTable);
      expect(headers['X-Table-Key'], isNotEmpty);
      return total;
    }
    if (path == '/orders' && method == 'POST') {
      expect(data?['expectedTotal'], 470);
      expect(headers['Idempotency-Key'], isNotEmpty);
      expect(data?['fulfillment'], 'dine_in');
      expect(data?['table'], selectedTable);
      expect(headers['X-Table-Key'], isNotEmpty);
      order = {
        ...total,
        'id': 'UI-REVIEW-01',
        'status': 'preparing',
        'fulfillment': 'dine_in',
        'createdAt': '2027-01-01T12:00:00Z',
        'eta': 20,
        'lines': [product],
        'table': {'label': 'G1', 'start': '2027-01-01T13:00:00Z', 'guests': 2},
      };
      return order;
    }
    if (path == '/orders/UI-REVIEW-01') return order;
    if (path == '/chat') {
      return {
        'answer': 'Do logon ke liye Chicken Tikka try karein.',
        'notice': 'On-device menu guide',
        'sources': <String>[],
        'package': {
          'budget': 1200,
          'total': 470,
          'lines': [product],
        },
      };
    }
    if (path.startsWith('/dining/table-slots')) {
      final date = Uri.parse(path).queryParameters['date'];
      final start = DateTime.parse('${date}T19:00:00+05:00').toUtc();
      return [
        if (reservation == null)
          {
            'id': 'review-slot',
            'label': 'G1',
            'capacity': 4,
            'start': start.toIso8601String(),
            'end': start.add(const Duration(hours: 1)).toIso8601String(),
          },
      ];
    }
    if (path == '/dining/requests' && method == 'POST') {
      reservation = data;
      return {'status': 'confirmed'};
    }
    if (path == '/dining/requests' && failReservationRead) {
      failReservationRead = false;
      throw const SocketException('Test connection timed out');
    }
    return <Json>[];
  }
}

void main() {
  testWidgets(
    'Burgundy screens preserve ordering, AI review and table booking',
    (t) async {
      const prefix = 'FRIENDS_BURGUNDY_PREVIEW';
      final output = Platform.environment[prefix];
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      FlutterSecureStorage.setMockInitialValues({
        'favourites': '{"2301":true}',
      });
      if (output != null) {
        for (final entry in {
          'Manrope': 'assets/fonts/Manrope-Variable.ttf',
          'Cormorant Garamond': 'assets/fonts/CormorantGaramond-Variable.ttf',
          'MaterialIcons': 'fonts/MaterialIcons-Regular.otf',
        }.entries) {
          await (FontLoader(
            entry.key,
          )..addFont(rootBundle.load(entry.value))).load();
        }
      }
      final api = _ReviewApi((await t.runAsync(BundledMenu.load))!);
      addTearDown(() => api.client.close(force: true));
      final boundary = GlobalKey();
      await t.pumpWidget(
        RepaintBoundary(
          key: boundary,
          child: FreindApp(api: api),
        ),
      );
      await t.pumpAndSettle();

      Future<void> shot(String name) async {
        expect(t.takeException(), isNull, reason: name);
        if (output == null) return;
        await t.runAsync(() async {
          await precacheImage(
            const AssetImage('assets/images/menu/1101.jpg'),
            boundary.currentContext!,
          );
        });
        await t.pumpAndSettle();
        await t.runAsync(() async {
          final box =
              boundary.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final picture = await box.toImage(pixelRatio: 1.5);
          try {
            final png = await picture.toByteData(
              format: ui.ImageByteFormat.png,
            );
            Directory(output).createSync(recursive: true);
            File(
              '$output/$name.png',
            ).writeAsBytesSync(png!.buffer.asUint8List());
          } finally {
            picture.dispose();
          }
        });
      }

      Future<void> tap(Finder target) async {
        await t.ensureVisible(target);
        await t.pump();
        await t.tap(target);
        await t.pumpAndSettle();
      }

      Future<void> tab(String title) => tap(
        find.descendant(
          of: find.byType(HouseNavigation),
          matching: find.text(title),
        ),
      );

      await shot('01-home');
      await tap(find.byTooltip('Next featured dish'));
      await shot('01b-home-carousel');
      await t.drag(
        find.byKey(const PageStorageKey('arrival')),
        const Offset(0, -510),
      );
      await t.pumpAndSettle();
      await shot('01c-home-grid');
      await tab('Menu');
      await shot('02-menu');
      await t.enterText(
        find.byType(TextField).hitTestable().first,
        'Chicken Tikka',
      );
      await t.pumpAndSettle();
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pumpAndSettle();
      await tap(find.text('Choose  ›').hitTestable().first);
      expect(find.text('Dish details'), findsOneWidget);
      await shot('03-dish');
      await tap(find.text('Add to cart'));
      await tap(find.byTooltip('Open cart'));
      await tap(find.text('Dine-in'));
      await tap(find.text('Find a table'));
      await tap(find.text('Continue without a table'));
      expect(find.text('Pay at the restaurant'), findsOneWidget);
      await shot('04-checkout');
      await tap(find.text('Find a table'));
      await tap(find.byType(ChoiceChip).hitTestable().first);
      await tap(find.text('Use this table'));
      expect(find.textContaining('G1'), findsOneWidget);
      await shot('04d-dine-in-table');
      await t.enterText(
        find.widgetWithText(TextFormField, 'Your name'),
        'Preview Guest',
      );
      await t.enterText(
        find.widgetWithText(TextFormField, 'Phone number'),
        '03001234567',
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pumpAndSettle();
      await tap(find.text('Review verified total'));
      expect(find.text('Verified total'), findsOneWidget);
      await shot('04b-verified-quote');
      await tap(find.text('Confirm and place order'));
      await shot('04c-confirmed-order');
      await tap(find.text('Got it'));
      expect(find.text('Order #UI-REVIEW-01'), findsOneWidget);
      await shot('05-my-orders');

      await tab('Ask AI');
      await tap(find.text('2 log, PKR 1200, spicy burger package'));
      expect(
        find.text('Do logon ke liye Chicken Tikka try karein.'),
        findsOneWidget,
      );
      await shot('06-ask-ai');
      await tap(find.text('Review & add meal to cart'));
      await shot('09-meal-review');
      await tap(find.text('Add reviewed meal to cart'));

      await tab('My Table');
      expect(find.text('Student Deal 1'), findsOneWidget);

      expect(find.text('Could not refresh reservations.'), findsNothing);
      await shot('07-my-table');
      final discover = find.text('Plan a meal with Discover');
      await t.scrollUntilVisible(
        discover,
        200,
        scrollable: find.byType(Scrollable).hitTestable().first,
      );
      await tap(discover);
      expect(find.text('Build my evening'), findsOneWidget);
      await shot('08-discover');
      await t.pageBack();
      await t.pumpAndSettle();

      await tab('My Table');
      await tap(find.text('Reserve a table'));
      await shot('10-table-schedule');
      await tap(find.byType(ChoiceChip).hitTestable().first);
      expect(find.text('G1 · 4 seats'), findsOneWidget);
      await shot('11-table-selection');
      await tap(find.text('Use this table'));
      await tap(find.text('Confirm'));
      expect(api.reservation?['slot'], 'review-slot');
      expect(api.reservation?['guests'], 2);
      final contact = find.text('Sign in & contact details');
      await t.scrollUntilVisible(
        contact,
        -250,
        scrollable: find.byType(Scrollable).hitTestable().first,
      );
      await tap(contact);
      expect(find.text('This only takes a minute.'), findsOneWidget);
      expect(find.text('Continue with Google'), findsOneWidget);
      final email = find.widgetWithText(TextFormField, 'Email');
      await t.enterText(email, 'invalid');
      await tap(find.text('Save details'));
      expect(find.text('Enter a valid email address.'), findsOneWidget);
      await t.enterText(email, 'guest@example.com');
      await t.enterText(
        find.widgetWithText(TextFormField, 'Phone number'),
        '03001234567',
      );
      await t.enterText(
        find.widgetWithText(TextFormField, 'Address'),
        '123 Test Street',
      );
      await tap(find.text('Save details'));
      expect(find.text('Details saved on this phone.'), findsOneWidget);
      expect(
        await api.storage.read(key: 'taste'),
        contains('guest@example.com'),
      );
      await t.pageBack();
      await t.pumpAndSettle();
      await tab('Home');
      expect(
        t.widget<Arrival>(find.byType(Arrival)).forYou.map((dish) => dish['id']),
        contains(2301),
      );
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
}
