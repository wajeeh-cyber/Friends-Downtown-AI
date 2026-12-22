part of 'main.dart';

({int count, List<Json> dishes}) voiceMatches(String input, List<Json> menu) {
  const numbers = {
    'one': 1,
    'two': 2,
    'three': 3,
    'four': 4,
    'five': 5,
    'ek': 1,
    'aik': 1,
    'do': 2,
    'teen': 3,
    'char': 4,
    'paanch': 5,
    'ایک': 1,
    'دو': 2,
    'تین': 3,
  };
  const words = {
    'زنگر': 'zinger',
    'برگر': 'burger',
    'چکن': 'chicken',
    'تکہ': 'tikka',
    'پیزا': 'pizza',
    'فرائز': 'fries',
    'فرنچ': 'french',
    'مجھے': 'mujhe',
    'چاہیے': 'chahiye',
    'burgers': 'burger',
    'pizzas': 'pizza',
  };
  final tokens = input
      .toLowerCase()
      .replaceAll(RegExp(r'[.?!،۔]'), ' ')
      .split(RegExp(r'\s+'))
      .map((t) => words[t] ?? t)
      .where(
        (t) =>
            t.isNotEmpty &&
            !{
              'please',
              'mujhe',
              'mujhay',
              'chahie',
              'chahiye',
              'i',
              'want',
              'order',
              'a',
              'give',
              'me',
              'can',
              'have',
            }.contains(t),
      )
      .toList();
  final n =
      numbers[tokens.firstOrNull] ?? int.tryParse(tokens.firstOrNull ?? '');
  if (n != null) tokens.removeAt(0);
  final q = tokens.join(' ');
  final exact = <Json>[], partial = <Json>[];
  if (q.length >= 2 && (n == null || n >= 1 && n <= 20)) {
    for (final p in menu) {
      final name = p['name'].toString().toLowerCase();
      final group = p['group'].toString().toLowerCase();
      if (q == name || q == '$name $group') {
        exact.add(p);
      } else if (name.contains(q) || group == q) {
        partial.add(p);
      }
    }
  }
  return (count: n ?? 1, dishes: exact.isEmpty ? partial : exact);
}

class _MediaDialog extends StatefulWidget {
  final ChatPage chat;
  final bool voice;
  const _MediaDialog({required this.chat, required this.voice});
  @override
  State<_MediaDialog> createState() => _MediaDialogState();
}

class _MediaDialogState extends State<_MediaDialog> {
  static const channel = MethodChannel('friends/media');
  final text = TextEditingController();
  bool busy = false;
  int count = 1;
  String message = '';
  Uint8List? photo;
  List<Json> matches = [];
  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  bool offered(Json p) => p['available'] == true && hasMenuPrice(p);
  Future<void> run(String action) async {
    if (busy) return;
    setState(() {
      busy = true;
      message = '';
      matches = [];
      count = 1;
    });
    try {
      if (action == 'listen') {
        final result = await channel.invokeMethod<String>('listen', 'en-US');
        if (mounted && result != null) {
          text.text = result;
        } else {
          message = 'No speech heard. Try again.';
        }
      } else if (action == 'check') {
        final r = voiceMatches(text.text, widget.chat.menu);
        count = r.count;
        matches = r.dishes;
        message = matches.isEmpty
            ? 'No match. Try one dish name and quantity.'
            : !matches.any(offered)
            ? 'Currently unavailable.'
            : matches.length == 1
            ? '$count × ${matches.first['name']} is on the menu. Review your selection.'
            : 'Several matches. Choose a dish.';
        if (await channel.invokeMethod<bool>('say', message) != true) {
          message += ' Audio unavailable.';
        }
      } else if (action == 'pick') {
        final bytes = await channel.invokeMethod<Uint8List>('pick');
        if (mounted && bytes != null) photo = bytes;
      } else {
        final result = await widget.chat.api.call(
          '/food-photo',
          method: 'POST',
          data: {'jpeg': base64Encode(photo!), 'consent': true},
        );
        if (!mounted) return;
        final ingredients = (result['ingredients'] as List).join(', ');
        matches = widget.chat.menu
            .where((p) => offered(p) && result['ids'].contains(p['id']))
            .toList();
        message = result['dish'] == null
            ? 'No clear food detected. Try a closer photo.'
            : [
                'Possible dish: ${result['dish']}',
                if (ingredients.isNotEmpty)
                  result['estimated'] == true
                      ? 'Common ingredients: $ingredients'
                      : 'Possibly visible: $ingredients',
                if (result['estimated'] == true) 'Please confirm the dish and recipe with staff.',
                matches.isEmpty ? 'No close menu match.' : 'Similar dishes',
              ].join('\n');
      }
    } on ApiException catch (e) {
      message = e.message;
    } catch (_) {
      message += switch (action) {
        'listen' => 'Voice input unavailable. Type below.',
        'check' => ' Audio unavailable.',
        'pick' => 'Choose a smaller, readable photo.',
        _ => 'Cannot reach photo recognition. Retry when connected.',
      };
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(widget.voice ? 'Voice order' : 'Identify food'),
    content: SizedBox(
      width: 360,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.voice) ...[
            const Text(
              'Say one dish in English. Speech stays on your phone. You can also type in Roman Urdu.',
            ),
            OutlinedButton.icon(
              onPressed: busy ? null : () => run('listen'),
              icon: const Icon(Icons.mic),
              label: const Text('Speak'),
            ),
            TextField(
              controller: text,
              enabled: !busy,
              maxLength: 120,
              maxLines: 2,
              onChanged: (_) => setState(() {
                matches = [];
                message = '';
              }),
              decoration: const InputDecoration(
                labelText: 'Check or edit',
                hintText: 'Do zinger burger',
              ),
            ),
            FilledButton(
              onPressed: busy || text.text.trim().isEmpty
                  ? null
                  : () => run('check'),
              child: const Text('Check menu'),
            ),
          ] else ...[
            const Text(
              RestaurantApi.customAI
                  ? 'Share a food-only photo with the restaurant AI. Avoid people and personal details.'
                  : 'Choose a food-only photo without people or personal details. Analysis sends it via the restaurant to Google Gemini. Google may use free-tier uploads for improvement.',
            ),
            if (photo != null) Image.memory(photo!, height: 140),
            OutlinedButton.icon(
              onPressed: busy ? null : () => run('pick'),
              icon: const Icon(Icons.photo_library_outlined),
              label: const Text('Choose photo'),
            ),
            if (photo != null)
              FilledButton(
                onPressed: busy ? null : () => run('send'),
                child: const Text('Share & analyse'),
              ),
            const Text(
              'Estimates only. Hidden ingredients and allergens cannot be verified. Ask staff before ordering.',
            ),
          ],
          if (busy) const LinearProgressIndicator(),
          if (message.isNotEmpty)
            Semantics(liveRegion: true, child: Text(message)),
          for (final p in matches)
            OutlinedButton(
              onPressed: busy || !offered(p)
                  ? null
                  : () {
                      Navigator.pop(context);
                      widget.chat.choose!(p, count);
                    },
              child: Text(
                '$count × ${p['name']} · ${p['category']}\n${offered(p) ? 'Review · From ${money(p['price'])}' : 'Unavailable'}',
              ),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Close'),
      ),
    ],
  );
}
