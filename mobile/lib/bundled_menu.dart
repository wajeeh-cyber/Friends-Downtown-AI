import 'dart:convert';
import 'package:flutter/services.dart';
import 'api.dart';

class BundledMenu {
  static const _illustrations = 'assets/images/menu/illustrative.json';
  static Future<List<Json>>? _catalog;
  static Future<List<Json>> _read() async {
    final rows =
        jsonDecode(await rootBundle.loadString('assets/menu/catalog.json'))
            as List;
    final assets = await AssetManifest.loadFromAssetBundle(rootBundle);
    final names = assets.listAssets().toSet();
    final illustrationIds = names.contains(_illustrations)
        ? (jsonDecode(await rootBundle.loadString(_illustrations)) as List)
              .whereType<int>()
              .toSet()
        : const <int>{};
    return rows.cast<Json>().map((row) {
      final portions = Map<String, int>.from(row['portions'] as Map);
      final base = portions.values.reduce((a, b) => a < b ? a : b);
      final photo = 'assets/images/menu/${row['id']}.jpg';
      return <String, dynamic>{
        ...row,
        'catalog': 'downtown',
        'price': base,
        'variants': [
          for (final portion in portions.entries)
            {'name': portion.key, 'price': portion.value - base},
        ],
        'addons': const [],
        if (names.contains(photo)) 'photoPath': photo,
        if (names.contains(photo) && illustrationIds.contains(row['id']))
          'photoIllustrative': true,
      };
    }).toList();
  }

  static Future<Json> load() async {
    late final List<Json> catalog;
    try {
      catalog = await (_catalog ??= _read());
    } catch (_) {
      _catalog = null;
      rethrow;
    }
    final now = DateTime.now();
    return {
      'products': [for (final product in catalog) atTime(product, now)],
      'settings': {
        'pickupOnly': true,
        'deliveryAreas': <String>[],
        'currency': 'PKR',
      },
    };
  }

  static DateTime _pkt(DateTime now) =>
      now.toUtc().add(const Duration(hours: 5));

  static Duration? nextChange(Iterable<Json> products, DateTime now) {
    final pkt = _pkt(now);
    Duration? next;
    for (final product in products) {
      for (final hour
          in (product['hoursPKT'] as List? ?? const []).cast<int>()) {
        var boundary = DateTime.utc(pkt.year, pkt.month, pkt.day, hour);
        if (!boundary.isAfter(pkt))
          boundary = boundary.add(const Duration(days: 1));
        final delay = boundary.difference(pkt);
        if (next == null || delay < next) next = delay;
      }
    }
    return next;
  }

  static Json atTime(Json product, DateTime now) {
    final hour = _pkt(now).hour;
    final enabled = product['menuEnabled'] ?? product['available'] ?? true;
    final window = product['hoursPKT'] as List?;
    return {
      ...product,
      if (window != null) 'menuEnabled': enabled,
      'available':
          enabled == true &&
          (window == null || (hour >= window[0] && hour < window[1])),
      if (window != null) 'windowLabel': "${window[0]}:00–${window[1]}:00 PKT",
    };
  }
}
