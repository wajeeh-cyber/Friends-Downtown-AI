import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:freind_resturent/api.dart';
import 'package:freind_resturent/bundled_menu.dart';
import 'package:freind_resturent/downtown_menu.dart';
import 'package:freind_resturent/house_navigation.dart';
import 'package:freind_resturent/main.dart';

void main() {
  testWidgets('render the menu with bundled type and real catalog choices', (
    t,
  ) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    for (final entry in {
      'Allura': 'Allura-Regular.ttf',
      'Manrope': 'Manrope-Variable.ttf',
      'Cormorant Garamond': 'CormorantGaramond-Variable.ttf',
    }.entries) {
      final loader = FontLoader(entry.key)
        ..addFont(rootBundle.load('assets/fonts/${entry.value}'));
      await loader.load();
    }
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
    final menu = (await t.runAsync(BundledMenu.load))!;
    final products = (menu['products'] as List).cast<Json>();
    final boundary = GlobalKey();
    await t.pumpWidget(
      Builder(
        builder: (context) {
          final app = const FreindApp().build(context) as MaterialApp;
          return MaterialApp(
            theme: app.theme,
            home: RepaintBoundary(
              key: boundary,
              child: Scaffold(
                appBar: AppBar(
                  title: const Text(
                    'Friends Downtown',
                    style: TextStyle(fontFamily: 'Allura', fontSize: 32),
                  ),
                  actions: const [
                    Icon(Icons.refresh),
                    SizedBox(width: 18),
                    Icon(Icons.shopping_bag_outlined),
                    SizedBox(width: 18),
                  ],
                ),
                body: DowntownMenu(
                  products: products,
                  paused: false,
                  onRefresh: () async {},
                  onChoose: (_) {},
                ),
                bottomNavigationBar: SafeArea(
                  minimum: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                  child: HouseNavigation(selectedIndex: 1, onSelected: (_) {}),
                ),
              ),
            ),
          );
        },
      ),
    );
    await t.pumpAndSettle();
    await t.runAsync(() async {
      for (final dish in products.where((dish) => dish['group'] == 'Pizza')) {
        final photo = dish['photoPath'];
        if (photo is String) {
          await precacheImage(
            ResizeImage(AssetImage(photo), width: 420),
            boundary.currentContext!,
          );
        }
      }
    });
    await t.pumpAndSettle();
    expect(find.text('Favorite Pizza'), findsWidgets);
    expect(find.text('Illustrative photo'), findsWidgets);
    expect(t.takeException(), isNull);
    final preview = Platform.environment['FRIENDS_MENU_PHOTO_PREVIEW'];
    if (preview != null || Platform.environment['SAVE_MENU_PREVIEW'] == '1') {
      await t.runAsync(() async {
        final node =
            boundary.currentContext!.findRenderObject()
                as RenderRepaintBoundary;
        final image = await node.toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        File(
          preview ?? '../artifacts/downtown-menu-preview.png',
        ).writeAsBytesSync(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }
  });
}
