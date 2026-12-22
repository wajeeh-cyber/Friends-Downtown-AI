import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:freind_resturent/api.dart';
import 'package:freind_resturent/main.dart';

final start = DateTime.now().toUtc().add(const Duration(hours: 3));
Json plan(String status) => {
  'updated': DateTime.now().toUtc().toIso8601String(),
  'upcoming': [start.toIso8601String()],
  'floors': [
    {
      'level': 2,
      'tables': [
        {
          'label': 'T2',
          'row': 1,
          'col': 2,
          'room': 'Window',
          'status': status,
          'capacity': 4,
          'canBook': status == 'open',
          'slotId': 'slot-T2',
          'start': start.toIso8601String(),
          'end': start.add(const Duration(hours: 1)).toIso8601String(),
        },
      ],
    },
  ],
};
void main() {
  testWidgets(
    'illustrated building opens the second floor and never offers a demo booking',
    (tester) async {
      final boundary = GlobalKey();
      tester.view.physicalSize = const Size(420, 840);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const capture = bool.fromEnvironment('EXPORT_SKETCH');
      if (capture) {
        final font = FontLoader('Manrope')
          ..addFont(rootBundle.load('assets/fonts/Manrope-Variable.ttf'));
        await font.load();
        final icons = FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
        await icons.load();
      }
      Future<void> shot(String name) async {
        if (!capture) return;
        await tester.runAsync(() async {
          final box =
              boundary.currentContext!.findRenderObject()
                  as RenderRepaintBoundary;
          final im = await box.toImage(pixelRatio: 1.5);
          final bytes = await im.toByteData(format: ui.ImageByteFormat.png);
          im.dispose();
          final f = File('../docs/models/$name.png');
          await f.parent.create(recursive: true);
          await f.writeAsBytes(bytes!.buffer.asUint8List());
        });
      }

      await tester.pumpWidget(
        RepaintBoundary(
          key: boundary,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(
              useMaterial3: true,
              fontFamily: capture ? 'Manrope' : null,
              colorSchemeSeed: const Color(0xff9e351b),
            ),
            home: SeatingExplorer(
              loadPlan: (_) async => {'floors': []},
              book: (_, _) async => fail('demo cannot book'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Sketch preview'), findsOneWidget);
      await shot('building-preview');
      await tester.tap(find.text('Second floor'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('S2'));
      await tester.pumpAndSettle();
      expect(find.textContaining('S2 · Family area'), findsOneWidget);
      expect(find.text('Reserve this table'), findsNothing);
      await shot('second-floor-preview');
      if (find.text('Back to building').hitTestable().evaluate().isEmpty) {
        await tester.drag(find.byType(ListView), const Offset(0, -300));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Back to building'));
      await tester.pumpAndSettle();
      expect(find.text('Choose a floor'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'live refresh updates a selected table and loss of connection removes bookable state',
    (tester) async {
      String status = 'open';
      bool offline = false;
      await tester.pumpWidget(
        MaterialApp(
          home: SeatingExplorer(
            loadPlan: (_) async {
              if (offline) throw Exception('offline');
              return plan(status);
            },
            book: (_, _) async => fail('no automatic bookings'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Second floor'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('T2'));
      await tester.pumpAndSettle();
      expect(find.text('Reserve this table'), findsOneWidget);
      status = 'reserved';
      await tester.pump(const Duration(seconds: 8));
      await tester.pumpAndSettle();
      expect(find.text('Reserve this table'), findsNothing);
      expect(find.text('Reserved'), findsOneWidget);
      offline = true;
      await tester.pump(const Duration(seconds: 8));
      await tester.pumpAndSettle();
      expect(find.textContaining('status is unknown'), findsOneWidget);
      expect(find.text('Reserved'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
