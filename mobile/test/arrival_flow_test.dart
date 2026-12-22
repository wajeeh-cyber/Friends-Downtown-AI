import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:freind_resturent/api.dart';
import 'package:freind_resturent/arrival.dart';
import 'package:freind_resturent/main.dart';

class _CatalogApi extends RestaurantApi {
  _CatalogApi({required this.pickupOnly});
  final bool pickupOnly;
  @override
  Future<dynamic> call(
    String path, {
    String method = 'GET',
    Json? data,
    Map<String, String> headers = const {},
  }) async {
    if (path != '/menu') return [];
    final catalog =
        jsonDecode(File('../server/menu/catalog.json').readAsStringSync())
            as List;
    return {
      'settings': {'pickupOnly': pickupOnly, 'contact': 'Test pickup counter'},
      'products': [for (final dish in catalog) _product(dish)],
    };
  }

  Json _product(Json dish) {
    final portions = Map<String, int>.from(dish['portions']);
    final base = portions.values.first;
    return {
      ...dish,
      'catalog': 'downtown',
      'available': true,
      'price': base,
      if ([1101, 2701, 1301, 3002].contains(dish['id']))
        'photoPath': "assets/images/menu/${dish['id']}.jpg",
      'variants': [
        for (final v in portions.entries)
          {'name': v.key, 'price': v.value - base},
      ],
      'addons': [],
    };
  }
}

void main() {
  testWidgets(
    'Home slides update their text and stay tappable on narrow screens',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 800);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final api = _CatalogApi(pickupOnly: true);
      addTearDown(() => api.client.close(force: true));
      final snapshot = await api.call('/menu') as Json;
      final products = List<Json>.from(snapshot['products']);
      int? selected;
      Future<void> layout(double scale) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: Scaffold(
                  body: Arrival(
                    products: products,
                    choose: (dish) => selected = dish['id'],
                    loading: false,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await layout(1);
      expect(find.text('Favorite Pizza').hitTestable(), findsOneWidget);
      expect(find.text('Restaurant photo'), findsNothing);
      expect(find.text('Reserve a table'), findsNothing);
      expect(find.text('Discover more dishes'), findsNothing);
      expect(find.text('Special deals'), findsOneWidget);
      expect(find.text('Student Deal 1'), findsOneWidget);
      await tester.fling(find.byType(PageView), const Offset(-250, 0), 500);
      await tester.pumpAndSettle();
      expect(find.text('Chicken Karahi & Handi').hitTestable(), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await layout(2);
      await tester.ensureVisible(find.text('View dish'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('View dish').hitTestable());
      expect(selected, 1101);
      expect(tester.takeException(), isNull);
    },
  );
  for (final reduced in [false, true]) {
    testWidgets('Home to cart with reduced motion set to $reduced', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(392, 836);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(disableAnimations: reduced);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      FlutterSecureStorage.setMockInitialValues({});
      final preview = Platform.environment['FRIENDS_DESIGN_PREVIEW'];
      if (preview != null && !reduced) {
        for (final entry in {
          'Manrope': 'assets/fonts/Manrope-Variable.ttf',
          'Cormorant Garamond': 'assets/fonts/CormorantGaramond-Variable.ttf',
          'Allura': 'assets/fonts/Allura-Regular.ttf',
          'MaterialIcons': 'fonts/MaterialIcons-Regular.otf',
        }.entries) {
          await (FontLoader(
            entry.key,
          )..addFont(rootBundle.load(entry.value))).load();
        }
        final serif = Platform.environment['FRIENDS_PREVIEW_SERIF'];
        if (serif != null) {
          await (FontLoader('serif')..addFont(
                Future.value(
                  ByteData.sublistView(File(serif).readAsBytesSync()),
                ),
              ))
              .load();
        }
      }
      final key = GlobalKey();
      Future<void> capture(String screen) async {
        if (preview == null || reduced) return;
        await tester.runAsync(() async {
          final box =
              key.currentContext!.findRenderObject() as RenderRepaintBoundary;
          final image = await box.toImage(pixelRatio: 1.5);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          Directory(preview).createSync(recursive: true);
          File(
            '$preview/$screen.png',
          ).writeAsBytesSync(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }

      Future<void> settle() async {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump();
      }

      final api = _CatalogApi(pickupOnly: reduced);
      addTearDown(() => api.client.close(force: true));
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: FreindApp(api: api),
        ),
      );
      await settle();
      await capture('home');
      await tester.tap(find.text('Menu').hitTestable());
      await settle();
      await capture('menu');
      await tester.tap(find.text('Chicken Tikka').hitTestable().first);
      await settle();
      final portion = find.text('9" · PKR 650');
      await tester.ensureVisible(portion);
      await tester.tap(portion);
      await settle();
      final plus = find.byTooltip('Increase quantity');
      await tester.ensureVisible(plus);
      await tester.tap(plus);
      await settle();
      expect(find.text('PKR 1300'), findsOneWidget);
      await capture('dish');
      final add = find.text('Add to cart');
      await tester.ensureVisible(add);
      await tester.tap(add);
      await settle();
      await tester.tap(find.byTooltip('Open cart'));
      await settle();
      expect(find.text('Cart & checkout'), findsOneWidget);
      if (reduced) {
        expect(find.text('Restaurant pickup'), findsOneWidget);
        expect(find.text('Test pickup counter'), findsOneWidget);
        expect(find.text('Order type'), findsNothing);
      }
      expect(find.textContaining('PKR 650 each · PKR 1300'), findsOneWidget);
      await capture('cart');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}


