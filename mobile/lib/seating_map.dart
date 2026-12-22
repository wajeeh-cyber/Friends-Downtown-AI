part of 'main.dart';

String _floorName(int n) => switch (n) {
  0 => 'Ground floor',
  1 => 'First floor',
  2 => 'Second floor',
  _ => 'Floor $n',
};
String _statusName(Json t) => switch (t['status']) {
  'open' => 'Open',
  'reserved' => 'Reserved',
  _ => 'No slot',
};
const _line = houseBrick;

class SeatingExplorer extends StatefulWidget {
  final Future<Json> Function(DateTime?) loadPlan;
  final Future<void> Function(String, int) book;
  final bool previewOnly;
  const SeatingExplorer({
    super.key,
    required this.loadPlan,
    required this.book,
    this.previewOnly = false,
  });
  @override
  State<SeatingExplorer> createState() => _SeatingExplorerState();
}

class _SeatingExplorerState extends State<SeatingExplorer>
    with WidgetsBindingObserver {
  Json? data, sample;
  DateTime? at;
  int? floor;
  String? picked, error;
  bool demo = false, busy = false, booking = false, active = true;
  int epoch = 0;
  Timer? ticker;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refresh();
    if (widget.previewOnly) return;
    ticker = Timer.periodic(const Duration(seconds: 8), (_) {
      if (active &&
          !busy &&
          !booking &&
          !demo &&
          ModalRoute.of(context)?.isCurrent == true) {
        refresh();
      }
    });
  }

  @override
  void dispose() {
    ticker?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    active = state == AppLifecycleState.resumed;
    if (active && !demo && !widget.previewOnly) {
      refresh();
    }
  }

  Future<void> refresh({bool newTime = false}) async {
    final id = ++epoch;
    setState(() {
      busy = true;
      if (newTime) {
        data = null;
        picked = null;
      }
    });
    try {
      final result = await widget.loadPlan(at);
      final needsPreview = _maps(result['floors']).isEmpty;
      var fallback = sample;
      if (needsPreview && fallback == null) {
        fallback = Map<String, dynamic>.from(
          jsonDecode(await rootBundle.loadString('assets/seating-demo.json')),
        );
      }
      if (!mounted || id != epoch) return;
      setState(() {
        data = result;
        sample = fallback;
        error = null;
        demo = needsPreview;
        if (!floors.any((f) => f['level'] == floor)) {
          floor = null;
          picked = null;
        }
      });
    } catch (e) {
      if (mounted && id == epoch) {
        setState(() {
          error = 'Connection unavailable. Live table status is unknown.';
          data = null;
          picked = null;
          floor = null;
          demo = false;
        });
      }
    } finally {
      if (mounted && id == epoch) {
        setState(() => busy = false);
      }
    }
  }

  Future<void> preview() async {
    final s = Map<String, dynamic>.from(
      jsonDecode(await rootBundle.loadString('assets/seating-demo.json')),
    );
    if (mounted) {
      setState(() {
        sample = s;
        demo = true;
        floor = null;
        picked = null;
      });
    }
  }

  List<Json> get floors => _maps((demo ? sample : data)?['floors']);
  Future<void> time() async {
    final local = DateTime.now().toUtc().add(const Duration(hours: 5));
    final today = DateTime(local.year, local.month, local.day);
    final day = await showDatePicker(
      context: context,
      initialDate: today,
      firstDate: today,
      lastDate: today.add(const Duration(days: 364)),
    );
    if (day == null || !mounted) return;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: local.hour, minute: local.minute),
      helpText: 'Choose Pakistan time',
    );
    if (t != null && mounted) {
      at = DateTime.utc(
        day.year,
        day.month,
        day.day,
        t.hour,
        t.minute,
      ).subtract(const Duration(hours: 5));
      await refresh(newTime: true);
    }
  }

  Future<void> reserve(Json t) async {
    if (demo || booking || t['canBook'] != true) return;
    final size = await _fields(
      context,
      'Party size · ${t['label']}',
      {'Guests': '1'},
      numbers: {'Guests': t['capacity']},
    );
    if (size == null || !mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Confirm table reservation?'),
        content: Text(
          "${_floorName(floor!)} · ${t['label']}\n${_pkt(t['start'])} – ${_pkt(t['end'])}\n${size['Guests']} guests",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Back'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Confirm reservation'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => booking = true);
    try {
      await widget.book(t['slotId'], int.parse(size['Guests']));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Reservation confirmed. See My Table for details.'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(cleanError(e))));
      }
    } finally {
      if (mounted) {
        setState(() => booking = false);
        await refresh();
      }
    }
  }

  @override
  Widget build(BuildContext c) {
    final ff = floors.where((f) => f['level'] == floor).firstOrNull,
        ts = _maps(ff?['tables']),
        sel = ts.where((t) => t['label'] == picked).firstOrNull;
    final next = (data?['upcoming'] as List? ?? []).cast<String>();
    final large = MediaQuery.textScalerOf(c).scale(16) > 21;
    return PopScope(
      canPop: floor == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && floor != null) {
          setState(() {
            floor = null;
            picked = null;
          });
        }
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: Text(
            floor == null ? 'Explore the building' : _floorName(floor!),
          ),
          leading: BackButton(
            onPressed: () {
              if (floor != null) {
                setState(() {
                  floor = null;
                  picked = null;
                });
              } else {
                Navigator.pop(c);
              }
            },
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 40),
          children: [
            HousePageHeading(
              ff == null ? 'Find your table' : 'Choose a table',
              subtitle: ff == null
                  ? 'View floors and published table sessions.'
                  : 'Tap a table for seats and reservation details.',
            ),
            const SizedBox(height: 8),
            if (demo)
              Card(
                color: houseTint,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    error != null
                        ? 'Offline sketch preview · Example tables only. No live bookings.'
                        : 'Sketch preview · Example floors and tables. This is not live restaurant availability.',
                  ),
                ),
              ),
            if (error != null && !demo) ...[
              Text(error!),
              OutlinedButton(
                onPressed: busy ? null : refresh,
                child: const Text('Retry live map'),
              ),
              TextButton(
                onPressed: busy ? null : preview,
                child: const Text('Explore sample sketch'),
              ),
            ],
            if (demo)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: busy
                      ? null
                      : () async {
                          await refresh(newTime: true);
                        },
                  icon: const Icon(Icons.refresh),
                  label: const Text('Check for published map'),
                ),
              ),
            if (busy) const LinearProgressIndicator(),
            if (!demo && data != null) ...[
              Text(
                at == null
                    ? 'Right now · Pakistan time'
                    : 'Selected time · ${_pkt(at!.toIso8601String())}',
                style: Theme.of(c).textTheme.titleMedium,
              ),
              Text(
                'Reservation status · refreshed every 8 seconds while viewing. Last check: ${_pkt(data!['updated'])}.',
              ),
              Wrap(
                spacing: 8,
                children: [
                  ActionChip(
                    label: const Text('Choose date & time'),
                    onPressed: time,
                  ),
                  if (at != null)
                    ActionChip(
                      label: const Text('Show now'),
                      onPressed: () {
                        at = null;
                        refresh(newTime: true);
                      },
                    ),
                  if (next.isNotEmpty)
                    ActionChip(
                      label: const Text('Published sessions'),
                      onPressed: () async {
                        final s = await showDialog<String>(
                          context: c,
                          builder: (d) => SimpleDialog(
                            title: const Text('Published sessions · PKT'),
                            children: [
                              for (final v in next)
                                SimpleDialogOption(
                                  onPressed: () => Navigator.pop(d, v),
                                  child: Text(_pkt(v)),
                                ),
                            ],
                          ),
                        );
                        if (s != null && mounted) {
                          at = DateTime.parse(s);
                          await refresh(newTime: true);
                        }
                      },
                    ),
                ],
              ),
            ],
            if (floors.isNotEmpty && ff == null) ...[
              const SizedBox(height: 12),
              Text(
                'Choose a floor',
                style: Theme.of(c).textTheme.headlineMedium,
              ),
              const Text('Tap a floor to see the table layout.'),
              const SizedBox(height: 18),
              for (final f in floors.reversed)
                OutlinedButton.icon(
                  icon: const Icon(Icons.layers_outlined),
                  onPressed: () => setState(() {
                    floor = f['level'];
                    picked = null;
                  }),
                  label: Text(_floorName(f['level'])),
                ),
            ],
            if (ff != null) ...[
              const Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  HouseStatus('Available slots'),
                  HouseStatus('Reserved tables'),
                  HouseStatus('Unpublished slots'),
                ],
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (c, box) {
                  final width = (large ? 540.0 : 336.0).clamp(
                    box.maxWidth,
                    double.infinity,
                  );
                  return SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Container(
                      width: width,
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: houseTint,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: houseRule),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'PLAN VIEW  ↑',
                            style: TextStyle(color: _line, letterSpacing: 2),
                          ),
                          for (
                            var r = 1;
                            r <=
                                (ts.isEmpty
                                    ? 0
                                    : ts
                                          .map((t) => t['row'] as int)
                                          .reduce((a, b) => a > b ? a : b));
                            r++
                          )
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                for (var col = 1; col <= 3; col++)
                                  Expanded(
                                    child: Builder(
                                      builder: (_) {
                                        final t = ts
                                            .where(
                                              (v) =>
                                                  v['row'] == r &&
                                                  v['col'] == col,
                                            )
                                            .firstOrNull;
                                        if (t == null) {
                                          return const SizedBox(height: 72);
                                        }
                                        return _TableMarker(
                                          t: t,
                                          selected: picked == t['label'],
                                          onTap: () => setState(
                                            () => picked = t['label'],
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              if (large) const Text('Swipe across the plan to see all tables.'),
              if (sel != null)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "${sel['label']} · ${sel['room']}",
                          style: Theme.of(c).textTheme.titleLarge,
                        ),
                        Text(
                          [
                            _statusName(sel),
                            if (sel['capacity'] != null)
                              "${sel['capacity']} seats",
                          ].join(' · '),
                        ),
                        if (sel['start'] != null)
                          Text("${_pkt(sel['start'])} – ${_pkt(sel['end'])}"),
                        if (demo)
                          const Text('Illustration only · cannot be reserved.')
                        else if (sel['canBook'] == true)
                          FilledButton(
                            onPressed: busy || booking
                                ? null
                                : () => reserve(sel),
                            child: const Text('Reserve this table'),
                          )
                        else if (sel['status'] == 'open')
                          const Text(
                            'This session has started. Ask staff about walk-in seating.',
                          )
                        else if (sel['status'] == 'unpublished')
                          const Text(
                            'Staff have not published a slot for this time.',
                          ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              TextButton.icon(
                onPressed: () => setState(() {
                  floor = null;
                  picked = null;
                }),
                icon: const Icon(Icons.layers_outlined),
                label: const Text('Back to building'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TableMarker extends StatelessWidget {
  final Json t;
  final bool selected;
  final VoidCallback onTap;
  const _TableMarker({
    required this.t,
    required this.selected,
    required this.onTap,
  });
  @override
  Widget build(BuildContext c) {
    final state = t['status'];
    final clr = state == 'open'
        ? houseBrick
        : state == 'reserved'
        ? houseInk
        : glassMuted;
    return Semantics(
      button: true,
      selected: selected,
      label: "${t['label']}, ${_statusName(t)}",
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 8),
          child: Column(
            children: [
              Container(width: 34, height: 4, color: _line),
              const SizedBox(height: 3),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 2),
                decoration: BoxDecoration(
                  color: selected ? houseSelection : houseField,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: selected ? _line : clr,
                    width: selected ? 2.5 : 1.5,
                  ),
                ),
                child: Column(
                  children: [
                    Text(
                      t['label'],
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Text(
                      _statusName(t),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: clr, fontSize: 14),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 3),
              Container(width: 34, height: 4, color: _line),
            ],
          ),
        ),
      ),
    );
  }
}
