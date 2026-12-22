import 'api.dart';
import 'restaurant_index.dart';
import 'bundled_menu.dart';

class LocalMenuHost {
  static String spokenNumbers(String input) {
    const small = [
      'zero',
      'one',
      'two',
      'three',
      'four',
      'five',
      'six',
      'seven',
      'eight',
      'nine',
      'ten',
      'eleven',
      'twelve',
      'thirteen',
      'fourteen',
      'fifteen',
      'sixteen',
      'seventeen',
      'eighteen',
      'nineteen',
    ];
    const tens = [
      'twenty',
      'thirty',
      'forty',
      'fifty',
      'sixty',
      'seventy',
      'eighty',
      'ninety',
    ];
    final values = {
      for (final e in small.indexed) e.$2: e.$1,
      for (final e in tens.indexed) e.$2: (2 + e.$1) * 10,
    };
    final words = input.split(RegExp(r'\s+'));
    final output = <String>[];
    int? current;
    int total = 0;
    for (final w in [...words, '']) {
      if (values.containsKey(w)) {
        current = (current ?? 0) + values[w]!;
        continue;
      }
      if (current != null && w == 'hundred') {
        current *= 100;
        continue;
      }
      if (current != null && w == 'thousand') {
        total += current * 1000;
        current = 0;
        continue;
      }
      if (current != null) {
        output.add((total + current).toString());
        current = null;
        total = 0;
      }
      if (w.isNotEmpty) output.add(w);
    }
    return output.join(' ');
  }

  static RestaurantIndex? _index;
  static Future<Json> answer(Json data) async {
    final question = spokenNumbers(
      (data['message'] as String? ?? '').trim().toLowerCase(),
    );
    final previous = data['context'] is Map
        ? Map<String, dynamic>.from(data['context'] as Map)
        : <String, dynamic>{};
    Json reply(String text, {Json? meal, Json? context}) => {
      'mode': meal == null ? 'local' : 'planner',
      'notice': 'On-device menu guide',
      'answer': text,
      'sources': ['Bundled restaurant menu'],
      'package': ?meal,
      'context': ?context,
    };
    if (question == 'new meal') {
      return reply(
        'Tell me what you feel like eating, how many people, and your budget.',
        context: {},
      );
    }
    if (RegExp(r'\b(allerg|celiac|gluten|nuts)').hasMatch(question)) {
      return reply(
        'Please confirm ingredients and allergy information directly with restaurant staff.',
      );
    }
    final menu = ((await BundledMenu.load())['products'] as List).cast<Json>();
    final available = menu.where((item) => item['available'] == true);
    if (RegExp(
      r'\b(ingredient\w*|peanut\w*|dairy|allerg\w*|vegan|halal)\b',
    ).hasMatch(question)) {
      return reply(
        'Please confirm ingredients and dietary requirements with restaurant staff.',
      );
    }
    if (RegExp(
      r'\b(delivery|deliver|pickup|pick up|dine in)\b',
    ).hasMatch(question)) {
      return reply(
        'This app currently accepts pickup orders only. Review your cart before confirming.',
      );
    }
    if (RegExp(r'\b(hours|open|close|closing)\b').hasMatch(question)) {
      return reply(
        'Please check opening hours with restaurant staff. Deal times are listed in PKT.',
      );
    }
    final id = (_index ??= RestaurantIndex.fit(menu)).match(question);
    final exact = menu.where((p) => p['id'] == id).firstOrNull;
    if (exact != null && exact['available'] != true) {
      return reply(
        "${exact['name']} is unavailable now. ${exact['windowLabel'] ?? ''} PKT.",
      );
    }
    if (exact != null &&
        !RegExp(
          r'\b(under|budget|within|pkr|people|guests|log)\b',
        ).hasMatch(question)) {
      final prices = (exact['variants'] as List).cast<Json>().map(
        (v) =>
            "${v['name']} · PKR ${(exact['price'] as int) + (v['price'] as int)}",
      );
      return reply(
        [
          exact['name'],
          if (exact['description'] != null) exact['description'],
          ...prices,
          if (exact['windowLabel'] != null) "${exact['windowLabel']} PKT",
          'Choose your portion in Menu. Confirm your order at checkout.',
        ].join('\n'),
      );
    }
    final cuisines = RegExp(
      r'burger|pizza|biryani|karahi|shawarma|pasta|roll|fries',
    );
    final cuisine =
        cuisines.firstMatch(question)?.group(0) ??
        previous['cuisine'] as String?;
    final budgetText =
        RegExp(
          r'(?:pkr|rs\.?|under|budget|within|mein)\s*(\d{2,6})',
        ).firstMatch(question)?.group(1) ??
        RegExp(
          r'\b(\d{2,6})\s*(?:pkr|rs|mein|rupees)',
        ).firstMatch(question)?.group(1);
    final budget = budgetText == null
        ? previous['budget'] as int?
        : int.tryParse(budgetText);
    final peopleText = RegExp(
      r'(\d{1,2})\s*(?:people|guests|persons|log)\b',
    ).firstMatch(question)?.group(1);
    final people = peopleText == null
        ? previous['people'] as int? ?? 1
        : int.parse(peopleText).clamp(1, 20);
    final context = <String, dynamic>{
      'cuisine': cuisine,
      'budget': budget,
      'people': people,
    };
    final matches = available.where(
      (p) => exact != null
          ? p["id"] == id
          : cuisine == null ||
                "${p['name']} ${p['category']}".toLowerCase().contains(cuisine),
    );
    if (budget == null) {
      if (cuisine == null) {
        return reply(
          'Try “2 people, pizza under PKR 1500” or ask for the sizes and price of a dish.',
          context: context,
        );
      }
      final names = matches
          .take(4)
          .map((item) => "${item['name']} · from PKR ${item['price']}")
          .join('\n');
      return reply(
        names.isEmpty ? 'I could not find that in the available menu.' : names,
        context: context,
      );
    }
    final suggestions =
        matches.where((p) => (p['price'] as int) * people <= budget).toList()
          ..sort((a, b) => (a['price'] as int).compareTo(b['price'] as int));
    if (suggestions.isEmpty) {
      return reply(
        'No matching portions fit this budget. Try another dish or budget.',
        context: context,
      );
    }
    final pick = suggestions.first;
    final variant = (pick['variants'] as List).cast<Json>().firstWhere(
      (v) => v['price'] == 0,
    );
    final subtotal = (pick['price'] as int) * people;
    return reply(
      "${pick['name']} · ${variant['name']} × $people\nMenu subtotal PKR $subtotal.",
      context: context,
      meal: {
        'budget': budget,
        'lines': [
          {
            'productId': pick['id'],
            'name': pick['name'],
            'variant': variant['name'],
            'quantity': people,
            'addons': <String>[],
            'spice': 'Normal',
            'instructions': '',
          },
        ],
      },
    );
  }
}
