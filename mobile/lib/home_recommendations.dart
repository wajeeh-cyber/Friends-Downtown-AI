import 'dart:convert';
import 'dart:math' as math;

import 'api.dart';
import 'menu_options.dart';

class HomeRecommendations {
  const HomeRecommendations(this.api);
  final RestaurantApi api;
  static const _cacheKey = 'homeCompletedOrders';

  Future<Set<String>> favourites() async =>
      _object(await api.storage.read(key: 'favourites')).keys.toSet();

  Future<List<Json>> cachedOrders() async => _object(
    await api.storage.read(key: _cacheKey),
  ).values.whereType<Json>().toList();

  Future<List<Json>> refreshOrders() async {
    final cached = _object(await api.storage.read(key: _cacheKey));
    final receipts = (await api.receipts()).take(12).toList();
    final recent = <String, dynamic>{};
    final pending = <Json>[];
    for (final receipt in receipts) {
      final id = receipt['id'];
      if (id is! String || recent.containsKey(id)) continue;
      final summary = cached[id];
      if (summary is Json) {
        recent[id] = summary;
      } else if (receipt['token'] is String) {
        pending.add(receipt);
      }
    }
    for (var i = 0; i < pending.length; i += 3) {
      final results = await Future.wait(
        pending.skip(i).take(3).map(_completedOrder),
      );
      for (final result in results) {
        if (result != null) recent[result.$1] = result.$2;
      }
    }
    if (jsonEncode(recent) != jsonEncode(cached)) {
      await api.storage.write(key: _cacheKey, value: jsonEncode(recent));
    }
    return recent.values.whereType<Json>().toList();
  }

  Future<(String, Json)?> _completedOrder(Json receipt) async {
    try {
      final id = receipt['id'] as String;
      final order = await api
          .call(
            '/orders/${Uri.encodeComponent(id)}',
            headers: {'X-Order-Token': receipt['token'] as String},
          )
          .timeout(const Duration(seconds: 3));
      if (order is! Json ||
          order['status'] != 'completed' ||
          order['lines'] is! List) {
        return null;
      }
      final ids = (order['lines'] as List)
          .whereType<Json>()
          .map((line) => line['productId'])
          .whereType<int>()
          .toSet();
      if (ids.isEmpty) return null;
      return (id, {'date': order['createdAt'], 'ids': ids.toList()});
    } on Exception {
      return null;
    }
  }

  static Json _object(String? encoded) {
    try {
      final value = jsonDecode(encoded ?? '{}');
      return value is Json ? value : {};
    } on FormatException {
      return {};
    }
  }

  static List<Json> rank(
    List<Json> menu, {
    required Set<String> favourites,
    required List<Json> completed,
    required DateTime now,
  }) {
    final products = {for (final dish in menu) '${dish['id']}': dish};
    final itemScores = <String, double>{};
    final categoryScores = <String, double>{};

    void learn(String id, double weight) {
      final dish = products[id];
      if (dish == null) return;
      itemScores.update(id, (score) => score + weight, ifAbsent: () => weight);
      final category = dish['category'];
      if (category is String && category.isNotEmpty) {
        categoryScores.update(
          category,
          (score) => score + weight,
          ifAbsent: () => weight,
        );
      }
    }

    for (final id in favourites) {
      learn(id, 3);
    }
    for (final order in completed) {
      final date = DateTime.tryParse('${order['date']}');
      if (date == null || order['ids'] is! List) continue;
      final days = math.max(0, now.difference(date).inDays);
      if (days > 180) continue;
      final weight = 4 / (1 + days / 45);
      for (final id in (order['ids'] as List).whereType<int>().toSet()) {
        learn('$id', weight);
      }
    }

    final ranked = <(Json, double)>[];
    for (final entry in products.entries) {
      final dish = entry.value;
      if (dish['available'] != true || !hasMenuPrice(dish)) continue;
      final score =
          (itemScores[entry.key] ?? 0) +
          (categoryScores[dish['category']] ?? 0) * .45;
      if (score > 0) ranked.add((dish, score));
    }
    ranked.sort((a, b) {
      final priority = b.$2.compareTo(a.$2);
      if (priority != 0) return priority;
      return '${a.$1['name']}'.compareTo('${b.$1['name']}');
    });
    return ranked.take(3).map((item) => item.$1).toList();
  }
}
