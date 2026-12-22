import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:freind_resturent/public_cache.dart';

void main() {
  test(
    'JPEGs survive cache recreation, coalesce requests, invalidate on revision and stay bounded',
    () async {
      final dir = await Directory.systemTemp.createTemp(
        'restaurant-photo-test',
      );
      addTearDown(() => dir.delete(recursive: true));
      var calls = 0;
      FoodPhotoCache cache() => FoodPhotoCache(
        root: () async => dir,
        maxBytes: 14,
        maxPhoto: 10,
        download: (uri, limit) async {
          calls++;
          return Uint8List.fromList([255, 216, 255, 0, 0, 0, calls]);
        },
      );
      final first = cache();
      const base = 'https://demo.example', path = '/food/1.jpg?v=abc-7';
      final both = await Future.wait([
        first.get(base, path),
        first.get(base, path),
      ]);
      expect(calls, 1);
      expect(both.first, both.last);
      final second = cache();
      expect(await second.get(base, path), both.first);
      expect(calls, 1);
      await second.get(base, '/food/1.jpg?v=abd-7');
      await second.get(base, '/food/2.jpg?v=cde-7');
      expect(calls, 3);
      final files = await dir
          .list()
          .where((f) => f.path.endsWith('.jpg'))
          .toList();
      expect(files.length, 2);
      await expectLater(second.get(base, '/api/orders'), throwsFormatException);
      expect(calls, 3);
    },
  );
  test(
    'damaged disk entries are fetched again and unversioned documents are never saved',
    () async {
      final dir = await Directory.systemTemp.createTemp(
        'restaurant-photo-test',
      );
      addTearDown(() => dir.delete(recursive: true));
      var requests = 0;
      final cache = FoodPhotoCache(
        root: () async => dir,
        download: (_, _) async {
          requests++;
          return Uint8List.fromList([255, 216, 255, 1, 2]);
        },
      );
      const base = 'https://demo.example', path = '/food/1.jpg?v=a-5';
      await cache.get(base, path);
      await File((await dir.list().first).path).writeAsBytes([1, 2]);
      await cache.get(base, path);
      expect(requests, 2);
      await cache.get(base, '/food/2.jpg');
      await cache.get(base, '/food/2.jpg');
      expect(requests, 4);
    },
  );
}
