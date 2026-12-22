import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:freind_resturent/main.dart';
import 'package:freind_resturent/downtown_menu.dart';
import 'package:freind_resturent/house_style.dart';

void main() {
  final pizza = <String, dynamic>{
    'id': 1101,
    'name': 'Chicken Tikka',
    'group': 'Pizza',
    'category': 'Favorite Pizza',
    'catalog': 'downtown',
    'price': 470,
    'variants': [
      {'name': '7"', 'price': 0},
      {'name': '9"', 'price': 180},
    ],
    'addons': [],
    'available': true,
  };
  final mutton = {
    ...pizza,
    'id': 3009,
    'name': 'Mutton Namkeen Tikka',
    'group': 'Desi & BBQ',
    'category': 'BBQ & Grill',
    'price': 2000,
    'variants': [
      {'name': 'Half KG', 'price': 0},
      {'name': 'Full KG', 'price': 2000},
    ],
  };
  testWidgets('menu photos are compact and stack at enlarged text', (t) async {
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    int? chosen;
    for (final scale in [1.0, 2.0]) {
      await t.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData.fromView(
              t.view,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: Scaffold(
              body: DowntownMenu(
                products: [
                  {...pizza, 'photoPath': 'assets/images/sample-pizza.jpg'},
                ],
                paused: false,
                onRefresh: () async {},
                onChoose: (dish) => chosen = dish['id'],
              ),
            ),
          ),
        ),
      );
      final photo = find.byType(MenuPhoto);
      await t.ensureVisible(photo);
      await t.pumpAndSettle();
      expect(t.getSize(photo).width, scale == 1 ? 88 : greaterThan(88));
      final name = find.text('Chicken Tikka');
      await t.ensureVisible(name);
      await t.pumpAndSettle();
      await t.tap(name);
      expect(chosen, 1101);
      expect(t.takeException(), isNull);
    }
  });

  testWidgets(
    'global search, different kitchen and disabled dishes at enlarged text',
    (t) async {
      t.view.physicalSize = const Size(360, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      var chosen = false;
      await t.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData.fromView(
              t.view,
            ).copyWith(textScaler: TextScaler.linear(1.6)),
            child: Scaffold(
              body: DowntownMenu(
                products: [
                  pizza,
                  {...mutton, 'available': false},
                ],
                paused: false,
                onRefresh: () async {},
                onChoose: (_) => chosen = true,
              ),
            ),
          ),
        ),
      );
      await t.enterText(find.byType(TextField), 'mutton');
      await t.pumpAndSettle();
      expect(find.text('1 match', skipOffstage: false), findsOneWidget);
      await t.scrollUntilVisible(
        find.text('Mutton Namkeen Tikka'),
        140,
        scrollable: find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('Unavailable'), findsOneWidget);
      await Scrollable.ensureVisible(
        t.element(find.text('Mutton Namkeen Tikka')),
        alignment: 0.5,
      );
      await t.pumpAndSettle();
      expect(find.text('Mutton Namkeen Tikka').hitTestable(), findsOneWidget);
      await t.tap(find.text('Mutton Namkeen Tikka'));
      expect(chosen, false);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('actual portion and quantity reach cart', (t) async {
    Map? result;
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) => Scaffold(
            body: TextButton(
              onPressed: () async => result = await showModalBottomSheet<Map>(
                context: c,
                isScrollControlled: true,
                builder: (_) => CustomizeSheet(product: pizza),
              ),
              child: const Text('Choose'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Choose'));
    await t.pumpAndSettle();
    await t.tap(find.text('9" · PKR 650'));
    await t.pump();
    await t.tap(find.byTooltip('Increase quantity'));
    await t.pump();
    expect(find.text('PKR 1300'), findsOneWidget);
    await t.ensureVisible(find.text('Add to cart'));
    await t.tap(find.text('Add to cart'));
    await t.pumpAndSettle();
    expect(result?['variant'], '9"');
    expect(result?['displayUnit'], 650);
    expect(result?['quantity'], 2);
  });
}
