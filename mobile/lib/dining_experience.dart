part of 'main.dart';

List<Json> _maps(dynamic value) => value is List
    ? value.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
    : [];
Future<Json> _local(RestaurantApi api, String key) async =>
    Map<String, dynamic>.from(
      jsonDecode(await api.storage.read(key: key) ?? '{}'),
    );
String _pkt(dynamic iso) {
  final dt = DateTime.tryParse('$iso');
  return dt == null
      ? ''
      : '${dt.toUtc().add(const Duration(hours: 5)).toString().substring(0, 16)} PKT';
}

Future<Map<String, String>> _private(RestaurantApi api) async {
  var key = await api.storage.read(key: 'diningKey');
  if (key == null) {
    key = api.randomToken();
    await api.storage.write(key: 'diningKey', value: key);
  }
  return {'X-Table-Key': key};
}

Json pricedLine(Json raw, List<Json> menu) {
  final p = menu
      .where(
        (p) =>
            p['id'] == raw['productId'] &&
            p['available'] == true &&
            hasMenuPrice(p),
      )
      .firstOrNull;
  if (p == null) {
    throw FormatException(
      '${raw['name'] ?? 'Dish'} is unavailable. Choose a replacement.',
    );
  }
  final v = pricedChoices(
    p['variants'],
  ).where((o) => o['name'] == raw['variant']).firstOrNull;
  if (v == null) {
    throw FormatException('${p['name']}: that portion is no longer offered.');
  }
  final names = [for (final a in raw['addons'] ?? []) a is Map ? a['name'] : a];
  final opts = pricedChoices(p['addons']);
  if (names.toSet().length != names.length ||
      names.any((n) => !opts.any((a) => a['name'] == n))) {
    throw FormatException('${p['name']}: an extra has changed.');
  }
  final qty = raw['quantity'];
  if (qty is! int || qty < 1 || qty > 20) {
    throw const FormatException('Invalid quantity.');
  }
  final spice = raw['spice'] ?? 'Normal';
  if (!menuSpice(p).contains(spice)) {
    throw const FormatException('Spice option changed.');
  }
  return {
    'productId': p['id'],
    'name': p['name'],
    'quantity': qty,
    'variant': v['name'],
    'addons': names,
    'spice': spice,
    'instructions': raw['instructions'] ?? '',
    if (raw['participant'] != null) 'participant': raw['participant'],
    'displayUnit':
        p['price'] +
        v['price'] +
        opts
            .where((a) => names.contains(a['name']))
            .fold<int>(0, (s, a) => s + (a['price'] as int)),
  };
}

Future<List<Json>?> _review(
  BuildContext context,
  RestaurantApi api,
  List<Json> raw, {
  int? budget,
  String title = 'Review meal',
}) async {
  final menu = _maps((await api.call('/menu'))['products']);
  if (!context.mounted) return null;
  return _quickRoute<List<Json>>(
    context,
    (_) => MealReview(menu: menu, raw: raw, title: title, budget: budget),
  );
}

class MealReview extends StatefulWidget {
  final List<Json> menu, raw;
  final String title;
  final int? budget;
  const MealReview({
    super.key,
    required this.menu,
    required this.raw,
    required this.title,
    this.budget,
  });
  @override
  State<MealReview> createState() => _ReviewMealState();
}

class _ReviewMealState extends State<MealReview> {
  late final lines = [...widget.raw];
  Future<void> choose(int index) async {
    final p = await showDialog<Json>(
      context: context,
      builder: (c) => SimpleDialog(
        title: const Text('Choose a dish'),
        children: [
          for (final p in widget.menu.where(
            (p) => p['available'] == true && hasMenuPrice(p),
          ))
            SimpleDialogOption(
              onPressed: () => Navigator.pop(c, p),
              child: Text(
                '${p['category']} · ${p['name']} · from ${money(p['price'])}',
              ),
            ),
        ],
      ),
    );
    if (!mounted || p == null) return;
    final row = await showModalBottomSheet<Json>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) =>
          CustomizeSheet(product: p, actionLabel: 'Use this selection'),
    );
    if (mounted && row != null) {
      setState(() {
        if (index < 0) {
          lines.add(row);
        } else {
          if (lines[index]['participant'] != null) {
            row['participant'] = lines[index]['participant'];
          }
          lines[index] = row;
        }
      });
    }
  }

  @override
  Widget build(BuildContext c) {
    final ready = <Json>[], cards = <Widget>[];
    for (final entry in lines.asMap().entries) {
      Json? l;
      String? issue;
      try {
        l = pricedLine(entry.value, widget.menu);
        ready.add(l);
      } on FormatException catch (e) {
        issue = e.message;
      }
      cards.add(
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${entry.value['participant'] == null ? '' : entry.value['participant'] + ' · '}${entry.value['name']}',
                  style: Theme.of(c).textTheme.titleMedium,
                ),
                Text(
                  issue ??
                      '${l?['quantity']} × ${l?['variant']} · ${money((l?['displayUnit'] ?? 0) * (l?['quantity'] ?? 0))}',
                ),
                if (l != null)
                  Text(
                    [
                      ...(l['addons'] as List),
                      l['spice'],
                      l['instructions'],
                    ].where((s) => s != '' && s != 'Normal').join(' · '),
                  ),
                Wrap(
                  children: [
                    TextButton(
                      onPressed: () => choose(entry.key),
                      child: const Text('Replace / customize'),
                    ),
                    IconButton(
                      tooltip: 'Remove dish',
                      onPressed: () =>
                          setState(() => lines.removeAt(entry.key)),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }
    final total = ready.fold<int>(
      0,
      (n, l) => n + (l['displayUnit'] as int) * (l['quantity'] as int),
    );
    final cap = widget.budget;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const HousePageHeading(
            'Review your meal',
            subtitle: 'Review portions and extras at today’s menu prices.',
          ),
          const SizedBox(height: 12),
          ...cards,
          if (lines.length < 30)
            OutlinedButton(
              onPressed: () => choose(-1),
              child: const Text('Add another dish'),
            ),
          PricePanel(
            children: [
              if (cap != null) Text('Optional budget · ${money(cap)}'),
              Text(
                'Food subtotal · ${money(total)}',
                style: const TextStyle(
                  color: houseGold,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (cap != null)
                Text(
                  total > cap
                      ? 'Over budget by ${money(total - cap)}'
                      : 'Remaining budget · ${money(cap - total)}',
                  style: TextStyle(
                    color: total > cap ? houseError : glassMuted,
                  ),
                ),
            ],
          ),
        ],
      ),
      bottomNavigationBar: HouseActionBar(
        child: SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed:
                ready.isEmpty ||
                    ready.length != lines.length ||
                    (cap != null && total > cap)
                ? null
                : () => Navigator.pop(c, ready),
            child: const Text('Add reviewed meal to cart'),
          ),
        ),
      ),
    );
  }
}

Future<Json?> _fields(
  BuildContext context,
  String title,
  Map<String, String> initial, {
  Set<String> optional = const {},
  Map<String, int> numbers = const {},
}) async {
  final form = GlobalKey<FormState>();
  final values = {...initial};
  return showDialog<Json>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Form(
        key: form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final k in initial.keys)
                TextFormField(
                  initialValue: initial[k],
                  maxLength: numbers.containsKey(k) ? 7 : 240,
                  keyboardType: numbers.containsKey(k)
                      ? TextInputType.number
                      : TextInputType.text,
                  decoration: InputDecoration(labelText: k),
                  onChanged: (v) => values[k] = v.trim(),
                  validator: (v) {
                    if (!optional.contains(k) && (v ?? '').trim().isEmpty) {
                      return 'Required';
                    }
                    if (numbers.containsKey(k)) {
                      final n = int.tryParse(v ?? '');
                      if (n == null || n < 1 || n > numbers[k]!) {
                        return 'Enter 1–${numbers[k]}';
                      }
                    }
                    return null;
                  },
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (form.currentState!.validate()) {
              Navigator.pop(c, Map<String, dynamic>.from(values));
            }
          },
          child: const Text('Continue'),
        ),
      ],
    ),
  );
}
