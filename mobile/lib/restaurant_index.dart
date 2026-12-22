import 'dart:math';
import 'api.dart';

// Fit TF-IDF nearest neighbours from restaurant names. Never learn prices.
class RestaurantIndex {
  final _idf = <String, double>{};
  final _rows = <int, Map<String, double>>{};
  static Set<String> tokens(String text) => text
      .toLowerCase()
      .replaceAll(RegExp(r'\bburgers\b'), 'burger')
      .replaceAll(RegExp(r'\bpizzas\b'), 'pizza')
      .replaceAll(RegExp(r'\bsinger burger\b'), 'zinger burger')
      .replaceAll(RegExp(r'\bchicken tikka pizza\b'), 'chicken tikka')
      .split(RegExp(r'[^a-z0-9.]+'))
      .where((s) => s.isNotEmpty)
      .toSet();

  RestaurantIndex.fit(List<Json> menu) {
    final documents = {
      for (final item in menu) item['id'] as int: tokens(item['name']),
    };
    for (final words in documents.values) {
      for (final word in words) {
        _idf[word] = (_idf[word] ?? 0) + 1;
      }
    }
    _idf.updateAll((_, count) => 1 + log((documents.length + 1) / (count + 1)));
    documents.forEach((id, words) => _rows[id] = _vector(words));
  }
  Map<String, double> _vector(Set<String> words) {
    final v = {
      for (final w in words)
        if (_idf.containsKey(w)) w: _idf[w]!,
    };
    final norm = sqrt(v.values.fold<double>(0, (a, b) => a + b * b));
    return v..updateAll((_, w) => w / norm);
  }

  int? match(String text) {
    final words = tokens(
      text.replaceAll(RegExp(r"\b\d+\s*(?:people|log|guests|persons)\b"), " "),
    );
    if (!words.contains("deal") &&
        !words.contains("combo") &&
        !words.contains("liter")) {
      words.removeWhere((w) => num.tryParse(w) != null);
    }
    final query = _vector(words);
    if (query.isEmpty) return null;
    double best = 0, second = 0;
    int? id;
    for (final entry in _rows.entries) {
      final score = query.entries.fold<double>(
        0,
        (s, e) => s + e.value * (entry.value[e.key] ?? 0),
      );
      if (score > best) {
        second = best;
        best = score;
        id = entry.key;
      } else if (score > second) {
        second = score;
      }
    }
    return best >= 0.82 && best - second >= 0.08 ? id : null;
  }
}
