part of 'main.dart';

Future<T?> _quickRoute<T>(BuildContext context, WidgetBuilder builder) {
  final duration = houseMotion(context, 160);
  return Navigator.of(context).push<T>(
    PageRouteBuilder<T>(
      transitionDuration: duration,
      reverseTransitionDuration: duration,
      pageBuilder: (context, _, _) => builder(context),
      transitionsBuilder: (_, animation, _, child) => FadeTransition(
        opacity: animation.drive(CurveTween(curve: Curves.easeOut)),
        child: child,
      ),
    ),
  );
}

Future<Json?> _chooseTable(
  BuildContext context,
  RestaurantApi api, {
  int guests = 2,
  bool optional = false,
}) => _quickRoute<Json>(
  context,
  (_) => _TableSchedule(api: api, guests: guests, optional: optional),
);

class _TableSchedule extends StatefulWidget {
  const _TableSchedule({
    required this.api,
    required this.guests,
    required this.optional,
  });
  final RestaurantApi api;
  final int guests;
  final bool optional;

  @override
  State<_TableSchedule> createState() => _TableScheduleState();
}

class _TableScheduleState extends State<_TableSchedule> {
  late int guests = widget.guests;
  late DateTime day = _today();
  List<Json> slots = [];
  String? start, table, error;
  bool loading = true;
  int request = 0;

  static DateTime _today() {
    final pkt = DateTime.now().toUtc().add(const Duration(hours: 5));
    return DateTime(pkt.year, pkt.month, pkt.day);
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final revision = ++request;
    setState(() {
      loading = true;
      error = start = table = null;
      slots = [];
    });
    try {
      final date = day.toIso8601String().split('T').first;
      final result = await widget.api
          .call('/dining/table-slots?date=$date&guests=$guests')
          .timeout(const Duration(seconds: 8));
      if (!mounted || revision != request) return;
      setState(() => slots = _maps(result));
    } catch (_) {
      if (!mounted || revision != request) return;
      setState(() => error = 'Could not check tables. Try again.');
    } finally {
      if (mounted && revision == request) setState(() => loading = false);
    }
  }

  Future<void> changeDay() async {
    final today = _today();
    final value = await showDatePicker(
      context: context,
      initialDate: day.isBefore(today) ? today : day,
      firstDate: today,
      lastDate: DateTime(today.year, today.month, today.day + 365),
      helpText: 'Choose a date in Pakistan',
    );
    if (value == null || !mounted || value == day) return;
    day = value;
    await load();
  }

  Future<void> changeGuests() async {
    final value = await _fields(
      context,
      'How many guests?',
      {'Guests': '$guests'},
      numbers: {'Guests': 100},
    );
    if (value == null || !mounted) return;
    final count = int.parse(value['Guests']!);
    if (count == guests) return;
    guests = count;
    await load();
  }

  @override
  Widget build(BuildContext context) {
    final byTime = <String, List<Json>>{};
    for (final slot in slots) {
      byTime.putIfAbsent(slot['start'], () => []).add(slot);
    }
    final choices = byTime[start] ?? const <Json>[];
    final selected = choices.where((slot) => slot['id'] == table).firstOrNull;
    final dayLabel = MaterialLocalizations.of(context).formatFullDate(day);
    return Scaffold(
      appBar: AppBar(title: const Text('Table availability')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          HousePageHeading(
            'Find a table',
            subtitle: widget.optional
                ? 'Optional. Your table is booked when you place your order.'
                : 'Choose a date, time and table. All times are in PKT.',
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: changeGuests,
                icon: const Icon(Icons.people_outline, size: 19),
                label: Text(guests == 1 ? '1 guest' : '$guests guests'),
              ),
              OutlinedButton.icon(
                onPressed: changeDay,
                icon: const Icon(Icons.calendar_today_outlined, size: 18),
                label: Text(dayLabel),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (loading) const LinearProgressIndicator(),
          if (error != null) ...[
            Text(error!, style: const TextStyle(color: houseError)),
            TextButton.icon(
              onPressed: load,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
          if (!loading && error == null && slots.isEmpty)
            const ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.event_busy_outlined),
              title: Text('No tables for this party on this date'),
              subtitle: Text('Try a different date or contact the restaurant.'),
            ),
          if (byTime.isNotEmpty) ...[
            Text('Time', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final entry in byTime.entries)
                  ChoiceChip(
                    label: Text(_pkt(entry.key).split(' ').skip(1).join(' ')),
                    selected: start == entry.key,
                    onSelected: (_) => setState(() {
                      start = entry.key;
                      table = entry.value.first['id'];
                    }),
                  ),
              ],
            ),
          ],
          if (choices.isNotEmpty) ...[
            const SizedBox(height: 18),
            Text('Table', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            for (final slot in choices)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Semantics(
                  selected: table == slot['id'],
                  child: OutlinedButton(
                    onPressed: () => setState(() => table = slot['id']),
                    child: Row(
                      children: [
                        Icon(
                          table == slot['id']
                              ? Icons.check_circle_outline
                              : Icons.table_restaurant_outlined,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '${slot['label']} · ${slot['capacity']} seats',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            if (selected != null)
              Text(
                'Ends ${_pkt(selected['end'])}',
                style: const TextStyle(color: glassMuted),
              ),
          ],
        ],
      ),
      bottomNavigationBar: HouseActionBar(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.optional)
              TextButton(
                onPressed: () => Navigator.pop(context, <String, dynamic>{}),
                child: const Text('Continue without a table'),
              ),
            FilledButton.icon(
              onPressed: selected == null
                  ? null
                  : () =>
                        Navigator.pop(context, {...selected, 'guests': guests}),
              icon: const Icon(Icons.check),
              label: const Text('Use this table'),
            ),
          ],
        ),
      ),
    );
  }
}
