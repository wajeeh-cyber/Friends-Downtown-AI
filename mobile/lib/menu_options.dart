import 'api.dart';

List<Json> pricedChoices(dynamic raw) => raw is List
    ? raw
          .whereType<Json>()
          .where(
            (option) =>
                option['name'] is String &&
                (option['name'] as String).trim().isNotEmpty &&
                option['price'] is int &&
                (option['price'] as int) >= 0,
          )
          .toList()
    : <Json>[];

List<String> menuSpice(Json p) => p['spiceOptions'] is List
    ? List<String>.from(p['spiceOptions'])
    : p['catalog'] == 'downtown'
    ? ['Normal']
    : ['Normal', 'Mild', 'Hot'];

bool hasMenuPrice(Json p) =>
    p['price'] is int &&
    p['price'] >= 0 &&
    pricedChoices(p['variants']).isNotEmpty;
