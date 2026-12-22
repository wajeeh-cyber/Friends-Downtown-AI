part of 'main.dart';

typedef ReviewBatch =
    Future<bool> Function(List<Json>, {int? budget, String title});

class DiningHub extends StatefulWidget {
  final RestaurantApi api;
  final List<Json> menu, cart;
  final Json settings;
  final ReviewBatch review;
  final ValueChanged<Json> choose;
  final bool discover;
  final VoidCallback? openDiscover;
  const DiningHub({
    super.key,
    required this.api,
    required this.menu,
    required this.cart,
    required this.settings,
    required this.review,
    required this.choose,
    required this.discover,
    this.openDiscover,
  });
  @override
  State<DiningHub> createState() => _DiningHubState();
}

class _DiningHubState extends State<DiningHub> {
  Json profile = {}, meals = {}, group = {}, favourites = {};
  List<Json> requests = [];
  Set<int> previous = {};
  bool busy = false;
  bool submittingBooking = false;
  int plannedGuests = 2;
  static const occasions = [
    ('Solo treat', 1, 'A meal for one'),
    ('Dinner for two', 2, 'A shared meal'),
    ('Family table', 4, 'For the whole table'),
    ('Celebration', 6, 'Plan a group meal'),
  ];
  String error = '';
  bool bookingRefreshFailed = false;
  Future<dynamic> remote(String endpoint, [Json? body, String? method]) async =>
      widget.api.call(
        '/dining/$endpoint',
        method: method ?? (body == null ? 'GET' : 'POST'),
        headers: await _private(widget.api),
        data: body,
      );
  Future<void> action(Future<void> Function() f) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await f();
    } catch (e) {
      if (mounted) setState(() => error = cleanError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void initState() {
    super.initState();
    refresh(includeBookings: false);
  }

  Future<void> refresh({bool includeBookings = true}) async {
    try {
      final a = await _local(widget.api, 'taste'),
          b = await _local(widget.api, 'signatureMeals'),
          g = await _local(widget.api, 'groupBag'),
          fav = await _local(widget.api, 'favourites');
      if (!mounted) return;
      setState(() {
        profile = a;
        meals = b;
        group = g;
        favourites = fav;
      });
      if (widget.discover && a['Personalize'] == 'Yes') {
        final refs = await widget.api.receipts();
        final ids = <int>{};
        for (final ref in refs.take(4)) {
          try {
            final o = await widget.api.call(
              '/orders/${ref['id']}',
              headers: {'X-Order-Token': ref['token']},
            );
            if (o['status'] != 'cancelled') {
              ids.addAll(_maps(o['lines']).map((l) => l['productId'] as int));
            }
          } on Exception {
            continue;
          }
        }
        if (mounted) setState(() => previous = ids);
      }
      if (!widget.discover && includeBookings) {
        try {
          final bookings = _maps(await remote('requests'));
          if (mounted) {
            setState(() {
              requests = bookings;
              bookingRefreshFailed = false;
            });
          }
        } on Exception {
          if (mounted) setState(() => bookingRefreshFailed = true);
        }
      }
    } catch (e) {
      if (mounted) setState(() => error = cleanError(e));
    }
  }

  Future<void> persist(String k, Json v) async =>
      widget.api.storage.write(key: k, value: jsonEncode(v));
  Future<void> prefs() async {
    const keys = [
      'Favourite flavours / ingredients',
      'Disliked ingredients',
      'Allergies to discuss with staff',
    ];
    final res = await _fields(
      context,
      'Taste preferences · saved only on this phone',
      {for (final k in keys) k: profile[k] ?? ''},
      optional: keys.toSet(),
    );
    if (res == null || !mounted) return;
    final personalize = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Personalize your suggestions?'),
        content: const Text(
          'Use your favourites and order history for suggestions on this phone. Allergy notes stay private; always speak to staff.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('No'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Yes'),
          ),
        ],
      ),
    );
    if (personalize == null || !mounted) return;
    final taste = await showDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(
        title: const Text('Preferred spice level'),
        children: [
          for (final v in ['Any', 'Mild', 'Medium', 'Hot'])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(c, v),
              child: Text(v),
            ),
        ],
      ),
    );
    if (taste == null || !mounted) return;
    final diet = await showDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(
        title: const Text('Dietary preference'),
        children: [
          for (final v in ['Any', 'Verified vegetarian'])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(c, v),
              child: Text(v),
            ),
        ],
      ),
    );
    if (diet == null) return;
    final v = {
      ...profile,
      ...res,
      'Personalize': personalize ? 'Yes' : 'No',
      'Spice': taste,
      'Diet': diet,
    };
    await persist('taste', v);
    if (mounted) setState(() => profile = v);
  }

  Future<void> saveMeal() async {
    final r = await _fields(context, 'Save current bag', {'Meal name': ''});
    if (r == null) return;
    final name = r['Meal name'];
    if (meals.containsKey(name)) {
      throw const FormatException(
        'That name already exists. Choose a different name.',
      );
    }
    if (meals.length >= 30) {
      throw const FormatException('Remove a saved meal first.');
    }
    await persist('signatureMeals', {
      ...meals,
      name: widget.cart
          .map((l) => Map<String, dynamic>.from(l)..remove('participant'))
          .toList(),
    });
    await refresh();
  }

  Future<void> plan(String title, int guests) async {
    final a = await _fields(
      context,
      title,
      {
        'Guests': '$guests',
        'Total food budget (PKR)': '',
        'Taste or mood': '',
        'Side preference': '',
      },
      optional: {'Taste or mood', 'Side preference'},
      numbers: {'Guests': 20, 'Total food budget (PKR)': 100000},
    );
    if (a == null) return;
    final msg =
        "${a['Guests']} people, PKR ${a['Total food budget (PKR)']} package ${a['Taste or mood']} ${a['Side preference']}";
    final one = await widget.api.call(
      '/chat',
      method: 'POST',
      data: {'message': msg},
    );
    if (one['package'] == null) throw FormatException(one['answer']);
    final two = await widget.api.call(
      '/chat',
      method: 'POST',
      data: {'message': 'Another option', 'context': one['context']},
    );
    if (!mounted) return;
    final list = [
      one,
      if (two['package'] != null &&
          jsonEncode(two['package']['lines']) !=
              jsonEncode(one['package']['lines']))
        two,
    ];
    final picked = await showDialog<Json>(
      context: context,
      builder: (c) => SimpleDialog(
        title: Text(title),
        children: [
          for (final r in list)
            SimpleDialogOption(
              onPressed: () =>
                  Navigator.pop(c, Map<String, dynamic>.from(r['package'])),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Option ${list.indexOf(r) + 1} · ${money(r['package']['total'])}',
                    style: Theme.of(c).textTheme.titleMedium,
                  ),
                  Text(r['answer']),
                  const Text('Review or replace dishes →'),
                ],
              ),
            ),
        ],
      ),
    );
    if (picked != null) {
      await widget.review(
        _maps(picked['lines']),
        budget: picked['budget'],
        title: title,
      );
    }
  }

  Future<void> reserve([Json? old]) async {
    final pick = await _chooseTable(
      context,
      widget.api,
      guests: old?['guests'] as int? ?? 2,
    );
    if (pick == null || !mounted) return;
    final n = pick['guests'];
    if (!await confirm(
      old == null ? 'Confirm this table booking?' : 'Move this booking?',
      '${pick['label']} · ${_pkt(pick['start'])} · $n guests. You can change or cancel before the slot begins.',
    )) {
      return;
    }
    if (!mounted) return;
    setState(() => submittingBooking = true);
    try {
      await remote('requests', {
        'kind': 'table',
        'slot': pick['id'],
        'guests': n,
        if (old != null) ...{'id': old['id'], 'status': 'reschedule'},
      }, old == null ? 'POST' : 'PATCH');
      await refresh();
    } finally {
      if (mounted) setState(() => submittingBooking = false);
    }
  }

  Future<bool> confirm(String title, String msg) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(msg),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Back'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Confirm'),
            ),
          ],
        ),
      ) ??
      false;
  Future<void> occasion() async {
    final a = await _fields(
      context,
      'Private dining enquiry',
      {
        'Occasion': '',
        'Guests': '',
        'Budget (PKR)': '',
        'Special requests': '',
      },
      optional: {'Special requests'},
      numbers: {'Guests': 100, 'Budget (PKR)': 1000000},
    );
    if (a == null || !mounted) return;
    final day = await showDatePicker(
      context: context,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 364)),
    );
    if (day == null || !mounted) return;
    final t = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 19, minute: 0),
      helpText: 'Dining time (Pakistan)',
    );
    if (t == null) return;
    await remote('requests', {
      'kind': 'occasion',
      'label': a['Occasion'],
      'start': DateTime.utc(
        day.year,
        day.month,
        day.day,
        t.hour,
        t.minute,
      ).subtract(const Duration(hours: 5)).toIso8601String(),
      'guests': int.parse(a['Guests']),
      'budget': int.parse(a['Budget (PKR)']),
      'note': a['Special requests'],
    });
    await refresh();
  }

  Future<void> groupAction() async {
    if (group.isEmpty) {
      group = Map<String, dynamic>.from(await remote('group', {}));
      await persist('groupBag', group);
    }
    if (!mounted) return;
    final url = '${RestaurantApi.base}/group.html#${group['invite']}';
    await Clipboard.setData(ClipboardData(text: url));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Invite copied. Share it with guests on this Wi-Fi.'),
        ),
      );
    }
  }

  Future<void> collect() async {
    var r = await remote('group-review', {'id': group['id']});
    if ((r['lines'] as List).isEmpty) {
      throw const FormatException('No guest dishes yet.');
    }
    if (!mounted) return;
    if (r['closed'] != true) {
      if (!await confirm(
        'Close the group bag?',
        'No more dishes can be submitted. You can still review everything before adding to your cart.',
      )) {
        return;
      }
      r = await remote('group-review', {'id': group['id'], 'close': true});
    }
    if (await widget.review(_maps(r['lines']), title: 'Review group bag')) {
      await persist('groupBag', {});
      if (mounted) setState(() => group = {});
    }
  }

  Widget tile(
    String label,
    String note,
    IconData icon,
    Future<void> Function() f,
  ) => CinemaGlass(
    onTap: busy ? null : () => action(f),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 5,
        children: [
          Icon(icon, color: houseGold, size: 21),
          Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
          Text(note, style: const TextStyle(color: glassMuted, fontSize: 12)),
        ],
      ),
    ),
  );

  Widget tileGrid(List<Widget> tiles) => LayoutBuilder(
    builder: (context, bounds) {
      final two =
          bounds.maxWidth >= 310 &&
          MediaQuery.textScalerOf(context).scale(14) <= 22;
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final child in tiles)
            SizedBox(
              width: two ? (bounds.maxWidth - 8) / 2 : bounds.maxWidth,
              child: child,
            ),
        ],
      );
    },
  );
  List<Json> forYou() {
    final fav = (profile['Favourite flavours / ingredients'] ?? '')
        .toString()
        .toLowerCase()
        .split(RegExp('[,;]'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty);
    final avoid = (profile['Disliked ingredients'] ?? '')
        .toString()
        .toLowerCase()
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty);
    return widget.menu
        .where((p) {
          final text = '${p['name']} ${p['ingredients']}'.toLowerCase();
          return p['available'] == true &&
              !avoid.any(text.contains) &&
              (profile['Diet'] != 'Verified vegetarian' ||
                  p['vegetarian'] == true) &&
              ([null, 'Any'].contains(profile['Spice']) ||
                  p['heat'] == profile['Spice']) &&
              (previous.contains(p['id']) ||
                  favourites.containsKey(p['id'].toString()) ||
                  fav.any(text.contains) ||
                  profile['Diet'] == 'Verified vegetarian' ||
                  ['Hot', 'Mild', 'Medium'].contains(profile['Spice']));
        })
        .take(6)
        .toList();
  }

  Widget dish(Json p) => ListTile(
    title: Text(p['name']),
    subtitle: Text(
      [
        if (p['collection'] != null) p['collection'],
        if ((p['chefNote'] ?? '') != '') p['chefNote'],
        'From ${money(p['price'])}',
      ].join(' · '),
    ),
    onTap: () => widget.choose(p),
  );
  @override
  Widget build(BuildContext c) => RefreshIndicator(
    onRefresh: refresh,
    semanticsLabel: 'Refresh reservations',
    child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 70),
      children: [
        HousePageHeading(
          widget.discover ? 'Build my evening' : 'My Table',
          subtitle: widget.discover
              ? 'Plan a meal around your occasion.'
              : 'Your favourites, meals and reservations.',
        ),
        const SizedBox(height: 12),
        if (submittingBooking)
          const LinearProgressIndicator(semanticsLabel: 'Saving table booking'),
        if (error.isNotEmpty)
          Text(error, style: const TextStyle(color: houseError)),
        if (widget.discover) ...[
          tileGrid([
            for (final occasion in occasions)
              ChoiceChip(
                label: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      Icon(
                        switch (occasion.$2) {
                          1 => Icons.person_outline,
                          2 => Icons.favorite_border,
                          4 => Icons.table_restaurant_outlined,
                          _ => Icons.groups_outlined,
                        },
                        color: houseGold,
                        size: 19,
                      ),
                      Text(
                        occasion.$1,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        occasion.$3,
                        style: const TextStyle(color: glassMuted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                showCheckmark: false,
                selected: plannedGuests == occasion.$2,
                side: BorderSide(
                  color: plannedGuests == occasion.$2 ? houseBrick : houseRule,
                ),
                onSelected: busy
                    ? null
                    : (_) => setState(() => plannedGuests = occasion.$2),
              ),
          ]),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: busy
                ? null
                : () => action(
                    () => plan(
                      occasions
                          .firstWhere((choice) => choice.$2 == plannedGuests)
                          .$1,
                      plannedGuests,
                    ),
                  ),
            icon: const Icon(Icons.arrow_forward_rounded),
            label: const Text('Set guests and budget'),
          ),
          if (profile['Personalize'] == 'Yes') ...[
            const Divider(),
            Text('For your table', style: houseTitle(26)),
            if (forYou().isEmpty) const Text('No verified matches yet.'),
            ...forYou().map(dish),
          ],
          if (profile['Personalize'] != 'Yes') ...[
            const Divider(),
            Text('For your table', style: houseTitle(26)),
            const Text('Use your taste preferences to see suggestions here.'),
            OutlinedButton(
              onPressed: busy ? null : () => action(prefs),
              child: const Text('Manage personalization'),
            ),
          ],
          const Divider(),
          Text('The Chef’s Edit', style: houseTitle(26)),
          if (!widget.menu.any(
            (p) => p['available'] == true && (p['collection'] ?? '') != '',
          ))
            const Text('The kitchen has not published a collection yet.'),
          ...widget.menu
              .where(
                (p) => p['available'] == true && (p['collection'] ?? '') != '',
              )
              .map(dish),
        ] else ...[
          tile(
            'Sign in & contact details',
            'Continue with Google or add your details manually.',
            Icons.person_outline_rounded,
            () async {
              await _quickRoute<void>(
                context,
                (_) => _CustomerDetailsPage(api: widget.api),
              );
              if (mounted) await refresh(includeBookings: false);
            },
          ),
          const SizedBox(height: 14),
          if (widget.menu.any(
            (p) => favourites.containsKey(p['id'].toString()),
          )) ...[
            Text('Favourite dishes', style: houseTitle(29)),
            const SizedBox(height: 8),
            for (final p in widget.menu.where(
              (p) => favourites.containsKey(p['id'].toString()),
            ))
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: MenuShowcaseRow(dish: p, onTap: () => widget.choose(p)),
              ),
            const SizedBox(height: 10),
          ],
          tileGrid([
            tile(
              'Taste preferences',
              'Edit on this device. Your allergy notes are not shared with AI.',
              Icons.tune,
              prefs,
            ),
            tile(
              'Save a signature meal',
              widget.cart.isEmpty
                  ? 'Add dishes to your bag first.'
                  : 'Save your current bag under a name.',
              Icons.bookmark_outline,
              () async {
                if (widget.cart.isEmpty) {
                  throw const FormatException('Add dishes to your bag first.');
                }
                await saveMeal();
              },
            ),
          ]),
          if (profile.isNotEmpty)
            TextButton(
              onPressed: () => action(() async {
                if (await confirm(
                  'Delete saved preferences?',
                  'This removes your details and taste settings from this phone.',
                )) {
                  await persist('taste', {});
                  if (mounted) setState(() => profile = {});
                }
              }),
              child: const Text('Delete profile'),
            ),
          for (final name in meals.keys)
            ListTile(
              title: Text(name),
              subtitle: const Text('Review at today’s prices'),
              onTap: () => action(() async {
                await widget.review(_maps(meals[name]), title: name);
              }),
              trailing: IconButton(
                tooltip: 'Delete saved meal',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => action(() async {
                  final v = {...meals}..remove(name);
                  await persist('signatureMeals', v);
                  await refresh();
                }),
              ),
            ),
          tile(
            group.isEmpty ? 'Start a group bag' : 'Copy group invite',
            'Guests choose in their browser; only you check out.',
            Icons.group_add_outlined,
            groupAction,
          ),
          if (widget.openDiscover != null) ...[
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: widget.openDiscover,
              icon: const Icon(Icons.explore_outlined),
              label: const Text('Plan a meal with Discover'),
            ),
          ],
          if (group.isNotEmpty) ...[
            tile(
              'Review group dishes',
              'Close submissions, then review prices.',
              Icons.groups,
              collect,
            ),
            TextButton(
              onPressed: () => action(() async {
                try {
                  await remote('group-review', {
                    'id': group['id'],
                    'close': true,
                  });
                } on ApiException catch (e) {
                  if (e.status != 404) rethrow;
                }
                await persist('groupBag', {});
                if (mounted) setState(() => group = {});
              }),
              child: const Text('End group invite'),
            ),
          ],
          const SizedBox(height: 12),
          Text('At the restaurant', style: houseTitle(29)),
          const SizedBox(height: 8),
          if (bookingRefreshFailed)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Could not refresh reservations.'),
              trailing: TextButton.icon(
                onPressed: refresh,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Retry'),
              ),
            ),
          tile(
            'Reserve a table',
            'Check dates and tables for your party.',
            Icons.event_seat_outlined,
            reserve,
          ),
          const SizedBox(height: 8),
          tile(
            'Plan a special occasion',
            'Send a request for staff approval.',
            Icons.celebration_outlined,
            occasion,
          ),
          for (final r in requests)
            Card(
              child: Column(
                children: [
                  ListTile(
                    title: Text('${r['label']} · ${r['status']}'),
                    subtitle: Text(
                      '${_pkt(r['start'])} · ${r['guests']} guests',
                    ),
                  ),
                  if (r['orderId'] != null)
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        'Linked to order ${r['orderId']}. Contact staff for changes.',
                      ),
                    )
                  else if (!['cancelled', 'declined'].contains(r['status']) &&
                      DateTime.parse(r['start']).isAfter(DateTime.now()))
                    Wrap(
                      children: [
                        if (r['kind'] == 'table')
                          TextButton(
                            onPressed: () => action(() => reserve(r)),
                            child: const Text('Change table / time'),
                          ),
                        TextButton(
                          onPressed: () => action(() async {
                            if (await confirm(
                              'Cancel this request?',
                              r['label'],
                            )) {
                              await remote('requests', {
                                'id': r['id'],
                                'status': 'cancelled',
                              }, 'PATCH');
                              await refresh();
                            }
                          }),
                          child: const Text('Cancel'),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          if (widget.settings['contact'] != null)
            ListTile(
              title: const Text('Restaurant support'),
              subtitle: SelectableText(widget.settings['contact']),
            ),
        ],
      ],
    ),
  );
}
