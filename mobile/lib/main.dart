import 'dart:async';
import 'dart:convert';
import 'dart:io' show HttpException, SocketException;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:flutter/material.dart';
import 'api.dart';
import 'bundled_menu.dart';
import 'package:flutter/services.dart';
import 'friends_host.dart';
import 'downtown_menu.dart';
import 'house_navigation.dart';
import 'house_style.dart';
import 'home_recommendations.dart';
import 'arrival.dart';
import 'menu_options.dart';

part 'dining_experience.dart';
part 'my_table.dart';
part 'assistant_media.dart';
part 'seating_map.dart';
part 'table_schedule.dart';
part 'favourite_dish.dart';
part 'customer_details.dart';

const orange = houseBrick;
const ink = houseInk;
String money(num value) => 'PKR ${value.toStringAsFixed(0)}';
String cleanError(Object e) => switch (e) {
  SocketException() ||
  TimeoutException() ||
  HttpException() => 'Could not connect to the restaurant. Please try again.',
  _ => e.toString().replaceFirst('Exception: ', ''),
};
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const FreindApp());
}

class FreindApp extends StatelessWidget {
  const FreindApp({super.key, this.api});
  final RestaurantApi? api;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Friends Downtown Restaurant',
    debugShowCheckedModeBanner: false,
    theme: houseTheme(),
    builder: (context, child) => HouseBackdrop(child: child!),
    home: RestaurantHome(api: api),
  );
}

class RestaurantHome extends StatefulWidget {
  const RestaurantHome({super.key, this.api});
  final RestaurantApi? api;
  @override
  State<RestaurantHome> createState() => _RestaurantHomeState();
}

class _RestaurantHomeState extends State<RestaurantHome> {
  late final api = widget.api ?? RestaurantApi();
  late final _recommendations = HomeRecommendations(api);
  Set<String> _favouriteSignals = {};
  List<Json> _completedSignals = [];
  bool _personalizeHome = true;
  bool _syncingHomeOrders = false;
  late final AppLifecycleListener _homeLifecycle;
  final cart = <Json>[];
  List<Json> products = [];
  Timer? _dealTimer;
  void _refreshDeals() {
    _dealTimer?.cancel();
    final now = DateTime.now();
    if (products.any((p) => p['hoursPKT'] != null)) {
      setState(
        () => products = [for (final p in products) BundledMenu.atTime(p, now)],
      );
    }
    final delay = BundledMenu.nextChange(products, now);
    if (delay != null) _dealTimer = Timer(delay, _refreshDeals);
  }

  bool _canAdd(Iterable<Json> lines) {
    final now = DateTime.now();
    for (final line in lines) {
      final p = products.where((p) => p['id'] == line['productId']).firstOrNull;
      if (settings['paused'] == true ||
          p == null ||
          BundledMenu.atTime(p, now)['available'] != true) {
        message(
          'This selection is no longer available. Please check the menu.',
        );
        _refreshDeals();
        return false;
      }
    }
    return true;
  }

  Json settings = {};
  String error = '';
  bool loading = true;
  int page = 3;
  static const tabOrder = [3, 0, 1, 2, 4];
  bool readingMenu = false;
  final arrivalRefresh = GlobalKey<RefreshIndicatorState>();
  final menuRefresh = GlobalKey<RefreshIndicatorState>();
  final discoverKey = GlobalKey<_DiningHubState>(),
      tableKey = GlobalKey<_DiningHubState>();
  Future<bool> reviewBatch(
    List<Json> lines, {
    int? budget,
    String title = 'Review meal',
  }) async {
    try {
      final result = await _review(
        context,
        api,
        lines,
        budget: budget,
        title: title,
      );
      if (result == null || !mounted) return false;
      if (cart.length + result.length > 30) {
        message('A bag can hold up to 30 lines.');
        return false;
      }
      if (!_canAdd(result)) return false;
      setState(() => cart.addAll(result));
      message('Reviewed items added to your cart.');
      return true;
    } catch (e) {
      if (mounted) message(cleanError(e));
      return false;
    }
  }

  final assistantKey = GlobalKey<_ChatPageState>();
  @override
  void initState() {
    super.initState();
    _homeLifecycle = AppLifecycleListener(
      onResume: () {
        _refreshDeals();
        if (page == 3) {
          unawaited(_refreshHomeRecommendations(checkOrders: true));
        }
      },
    );
    load();
  }

  @override
  void dispose() {
    _dealTimer?.cancel();
    _homeLifecycle.dispose();
    super.dispose();
  }

  Future<void> load() async {
    unawaited(_refreshHomeRecommendations(checkOrders: true));
    if (readingMenu) return;
    readingMenu = true;
    setState(() {
      loading = true;
      error = '';
    });
    try {
      final data = await api.call('/menu');
      if (!mounted) return;
      setState(() {
        products = (data['products'] as List)
            .map((p) => Map<String, dynamic>.from(p))
            .toList();
        settings = Map<String, dynamic>.from(data['settings']);
        loading = false;
      });
      _refreshDeals();
    } catch (e) {
      if (mounted) {
        setState(
          () => error = 'The bundled menu could not load. ${cleanError(e)}',
        );
      }
    } finally {
      readingMenu = false;
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _refreshHomeRecommendations({bool checkOrders = false}) async {
    try {
      final preferences = await _local(api, 'taste');
      final enabled = preferences['Personalize'] != 'No';
      final favourites = enabled
          ? await _recommendations.favourites()
          : <String>{};
      final cached = enabled ? await _recommendations.cachedOrders() : <Json>[];
      if (!mounted) return;
      setState(() {
        _personalizeHome = enabled;
        _favouriteSignals = favourites;
        _completedSignals = cached;
      });
      if (!enabled || !checkOrders || _syncingHomeOrders) return;
      _syncingHomeOrders = true;
      try {
        final orders = await _recommendations.refreshOrders();
        if (mounted && _personalizeHome) {
          setState(() => _completedSignals = orders);
        }
      } finally {
        _syncingHomeOrders = false;
      }
    } on Exception {
      // The menu and checkout remain usable when personal history is unavailable.
    }
  }

  final visitedTabs = <int>{};

  int get cartCount => cart.fold<int>(0, (n, i) => n + (i['quantity'] as int));
  void message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  Future<void> customize(Json p, {String? origin, int count = 1}) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final item = await _quickRoute<Json>(
      context,
      (_) => Scaffold(
        appBar: AppBar(title: const Text('Dish details')),
        body: SafeArea(
          child: CustomizeSheet(
            product: settings['paused'] != true
                ? p
                : {...p, 'available': false, 'menuEnabled': false},
            origin: origin,
            initialCount: count,
            api: api,
            standalone: true,
          ),
        ),
      ),
    );
    if (!mounted) return;
    unawaited(_refreshHomeRecommendations());
    if (item != null) {
      if (!_canAdd([item])) return;
      setState(() => cart.add(item));
      message('${p['name']} added to your cart.');
    }
  }

  Future<void> openCart() async {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    final placed = await _quickRoute<bool>(
      context,
      (_) => CheckoutPage(
        api: api,
        cart: cart,
        settings: settings,
        menu: products,
      ),
    );
    if (mounted) {
      setState(() {
        if (placed == true) {
          cart.clear();
          page = 1;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    visitedTabs.add(page);
    return Scaffold(
      appBar: AppBar(
        title: Text(switch (page) {
          0 => 'Menu',
          1 => 'Your orders',
          2 => 'Friends AI',
          4 => 'Your restaurant profile',
          _ => 'Kahuta, Pakistan',
        }),
        actions: [
          if (page == 3 || page == 0)
            IconButton.filledTonal(
              onPressed: loading
                  ? null
                  : () {
                      final indicator = switch (page) {
                        3 => arrivalRefresh.currentState,
                        0 => menuRefresh.currentState,
                        _ => null,
                      };
                      if (indicator == null) {
                        load();
                      } else {
                        indicator.show();
                      }
                    },
              tooltip: 'Refresh menu',
              icon: const Icon(Icons.refresh),
            ),
          const SizedBox(width: 6),
          IconButton.filledTonal(
            onPressed: openCart,
            tooltip: 'Open cart',
            icon: Badge(
              backgroundColor: houseBrick,
              textColor: houseIvory,
              label: AnimatedSwitcher(
                duration: houseMotion(context, 150),
                child: Text('$cartCount', key: ValueKey(cartCount)),
              ),
              child: const Icon(Icons.shopping_bag_outlined),
            ),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: IndexedStack(
        index: page,
        children:
            <Widget>[
                  menuBody(),
                  OrdersPage(
                    api: api,
                    review: reviewBatch,
                    visible: page == 1,
                    menu: products,
                  ),
                  ChatPage(
                    key: assistantKey,
                    menu: products,
                    choose: (p, n) => customize(p, count: n),
                    api: api,
                    openMenu: () => setState(() => page = 0),
                    review: reviewBatch,
                  ),
                  Arrival(
                    refreshKey: arrivalRefresh,
                    onRefresh: load,
                    products: products,
                    forYou: _personalizeHome
                        ? HomeRecommendations.rank(
                            products,
                            favourites: _favouriteSignals,
                            completed: _completedSignals,
                            now: DateTime.now(),
                          )
                        : const [],
                    chooseRecommendation: customize,
                    loading: loading,
                    choose: (p) => customize(p, origin: 'home'),
                    notice: error.isNotEmpty
                        ? 'Menu could not load.'
                        : settings['paused'] == true
                        ? 'Ordering is paused.'
                        : null,
                    retry: load,
                  ),
                  DiningHub(
                    key: tableKey,
                    api: api,
                    menu: products,
                    cart: cart,
                    settings: settings,
                    review: reviewBatch,
                    choose: customize,
                    discover: false,
                    openDiscover: () => _quickRoute<void>(
                      context,
                      (_) => Scaffold(
                        appBar: AppBar(title: const Text('Discover')),
                        body: DiningHub(
                          key: discoverKey,
                          api: api,
                          menu: products,
                          cart: cart,
                          settings: settings,
                          review: reviewBatch,
                          choose: customize,
                          discover: true,
                        ),
                      ),
                    ),
                  ),
                ].indexed
                .map(
                  (entry) => visitedTabs.contains(entry.$1)
                      ? TickerMode(enabled: page == entry.$1, child: entry.$2)
                      : const SizedBox.shrink(),
                )
                .toList(),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        child: HouseNavigation(
          selectedIndex: tabOrder.indexOf(page),
          onSelected: (tab) {
            final i = tabOrder[tab];
            if (page == i) return;
            ScaffoldMessenger.of(context).hideCurrentSnackBar();
            setState(() => page = i);
            if (i == 4) _refreshTableTab();
            if (i == 3) {
              unawaited(_refreshHomeRecommendations(checkOrders: true));
            }
          },
        ),
      ),
      floatingActionButton: page == 0 && cart.isNotEmpty
          ? FloatingActionButton.extended(
              onPressed: openCart,
              backgroundColor: houseHighlight,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.shopping_bag_outlined),
              label: const Text('View cart'),
            )
          : null,
    );
  }

  void _refreshTableTab() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && page == 4) tableKey.currentState?.refresh();
    });
  }

  Widget menuBody() {
    if (loading && products.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (error.isNotEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(error),
              const SizedBox(height: 16),
              FilledButton(onPressed: load, child: const Text('Try again')),
            ],
          ),
        ),
      );
    }
    final menu = DowntownMenu(
      refreshKey: menuRefresh,
      products: products,
      paused: settings['paused'] == true,
      onRefresh: load,
      onChoose: (p) => customize(p, origin: 'menu'),
    );
    return menu;
  }
}

class CustomizeSheet extends StatefulWidget {
  final Json product;
  final String actionLabel;
  final String? origin;
  final RestaurantApi? api;
  final bool standalone;
  final int initialCount;
  final DateTime Function()? clock;
  const CustomizeSheet({
    this.initialCount = 1,
    this.clock,
    super.key,
    required this.product,
    this.actionLabel = 'Add to cart',
    this.origin,
    this.api,
    this.standalone = false,
  });
  @override
  State<CustomizeSheet> createState() => _CustomizeSheetState();
}

class _CustomizeSheetState extends State<CustomizeSheet> {
  Timer? _boundary;
  late final AppLifecycleListener _resume;
  DateTime get _now => widget.clock?.call() ?? DateTime.now();
  Json get _product => widget.product['hoursPKT'] == null
      ? widget.product
      : BundledMenu.atTime(widget.product, _now);
  void _schedule() {
    _boundary?.cancel();
    final delay = BundledMenu.nextChange([widget.product], _now);
    if (delay != null) _boundary = Timer(delay, _refresh);
  }

  void _refresh() {
    if (!mounted) return;
    _schedule();
    setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _resume = AppLifecycleListener(onResume: _refresh);
    _schedule();
  }

  @override
  void didUpdateWidget(CustomizeSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    _schedule();
  }

  String? selectedPortion;
  String spice = 'Normal';
  late int quantity = widget.initialCount;
  final addons = <String>{};
  final note = TextEditingController();
  @override
  void dispose() {
    _boundary?.cancel();
    _resume.dispose();
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = _product;
    final options = pricedChoices(p['variants']);
    if (!hasMenuPrice(p)) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Portion prices are unavailable. Please refresh the menu.',
              ),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Back to menu'),
              ),
            ],
          ),
        ),
      );
    }
    final v = options.firstWhere(
      (option) => option['name'] == selectedPortion,
      orElse: () => options.first,
    );
    final variant = v['name'] as String;
    final extras = pricedChoices(p['addons']);
    final price =
        (p['price'] as int) +
        (v['price'] as int) +
        extras
            .where((a) => addons.contains(a['name']))
            .fold<int>(0, (n, a) => n + (a['price'] as int));
    final fade = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 160);
    final stepper = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton.filledTonal(
          onPressed: quantity > 1 ? () => setState(() => quantity--) : null,
          tooltip: 'Decrease quantity',
          icon: const Icon(Icons.remove),
        ),
        AnimatedSwitcher(
          duration: fade,
          child: Text('$quantity', key: ValueKey(quantity)),
        ),
        IconButton.filledTonal(
          onPressed: quantity < 20 ? () => setState(() => quantity++) : null,
          tooltip: 'Increase quantity',
          icon: const Icon(Icons.add),
        ),
      ],
    );
    final total = AnimatedSwitcher(
      duration: fade,
      child: Text(
        money(price * quantity),
        key: ValueKey(price * quantity),
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
    );
    final add = FilledButton(
      onPressed: p['available'] == true
          ? () {
              if (_product["available"] != true) {
                _refresh();
                return;
              }
              Navigator.pop(context, <String, dynamic>{
                'productId': p['id'],
                'name': p['name'],
                'quantity': quantity,
                'variant': variant,
                'addons': addons.toList(),
                'spice': spice,
                'instructions': note.text,
                'displayUnit': price,
              });
            }
          : null,
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          if (widget.standalone)
            const Icon(Icons.shopping_bag_outlined, size: 19),
          Text(
            p['available'] == true
                ? widget.actionLabel
                : 'Currently unavailable',
          ),
          total,
        ],
      ),
    );
    final controls = LayoutBuilder(
      builder: (context, bounds) {
        final row =
            widget.standalone &&
            bounds.maxWidth >= 292 &&
            MediaQuery.textScalerOf(context).scale(14) <= 20;
        return row
            ? Row(
                spacing: 10,
                children: [
                  stepper,
                  Expanded(child: add),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 6,
                children: [
                  Align(alignment: Alignment.centerLeft, child: stepper),
                  add,
                ],
              );
      },
    );
    final details = SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          DishHeading(dish: p, origin: widget.origin),
          const SizedBox(height: 12),
          if (widget.api != null) _FavouriteDish(api: widget.api!, product: p),
          if (p['category'] != p['name'])
            Text(
              p['category'],
              style: const TextStyle(
                color: orange,
                fontWeight: FontWeight.bold,
              ),
            ),
          if ((p['description'] ?? '').isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(p['description']),
            ),
          for (final entry in {
            'Chef’s note': 'chefNote',
            'Serving suggestion': 'serving',
            'Sauce pairing': 'pairing',
            'Storage & reheating': 'storageGuide',
          }.entries)
            if ((p[entry.value] ?? '') != '')
              Text('${entry.key}: ${p[entry.value]}'),
          if (p['windowLabel'] != null) Text(p['windowLabel']),
          if ((p['ingredients'] ?? '').isNotEmpty)
            Text('Ingredients: ${p['ingredients']}'),
          const SizedBox(height: 12),
          Text(
            (p['allergens'] ?? '').isEmpty
                ? 'Allergies? Please check with staff before ordering.'
                : 'Allergens: ${p['allergens']}',
          ),
          const SizedBox(height: 16),
          const Text(
            'Your portion',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final v in options)
                ChoiceChip(
                  selected: variant == v['name'],
                  selectedColor: houseSelection,
                  shape: variant == v['name']
                      ? const StadiumBorder()
                      : RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                  label: Text(
                    '${v['name']} · ${money(p['price'] + v['price'])}',
                  ),
                  onSelected: (_) =>
                      setState(() => selectedPortion = v['name']),
                ),
            ],
          ),
          const SizedBox(height: 12),
          ...extras.map(
            (a) => CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(a['name']),
              subtitle: Text('+${money(a['price'])}'),
              value: addons.contains(a['name']),
              onChanged: (v) => setState(() {
                v! ? addons.add(a['name']) : addons.remove(a['name']);
              }),
            ),
          ),
          if (menuSpice(p).length > 1)
            DropdownButtonFormField<String>(
              initialValue: spice,
              decoration: const InputDecoration(labelText: 'Spice preference'),
              items: menuSpice(
                p,
              ).map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
              onChanged: (s) => setState(() => spice = s!),
            ),
          const SizedBox(height: 12),
          TextField(
            controller: note,
            maxLength: 300,
            decoration: const InputDecoration(
              labelText: 'Special instructions (optional)',
            ),
          ),
          if (!widget.standalone) controls,
        ],
      ),
    );
    if (!widget.standalone) {
      return Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: details,
      );
    }
    return Column(
      children: [
        Expanded(child: details),
        if (MediaQuery.viewInsetsOf(context).bottom == 0)
          HouseActionBar(child: controls),
      ],
    );
  }
}

class CheckoutPage extends StatefulWidget {
  final RestaurantApi api;
  final List<Json> cart;
  final Json settings;
  final List<Json> menu;
  const CheckoutPage({
    super.key,
    required this.api,
    required this.cart,
    required this.settings,
    this.menu = const [],
  });
  @override
  State<CheckoutPage> createState() => _CheckoutPageState();
}

class _CheckoutPageState extends State<CheckoutPage> {
  final form = GlobalKey<FormState>();
  final quotePanel = GlobalKey();
  final name = TextEditingController(),
      phone = TextEditingController(),
      address = TextEditingController(),
      coupon = TextEditingController();
  String fulfillment = 'pickup', area = '', error = '';
  Json? quote, pending, table;
  late Json checkoutSettings = {...widget.settings};
  bool checkingOptions = true, optionsFailed = false;
  bool get canDeliver =>
      checkoutSettings['pickupOnly'] != true &&
      (checkoutSettings['deliveryAreas'] as List? ?? []).isNotEmpty;
  bool get canDineIn => checkoutSettings['dineIn'] == true;
  bool get editable => !busy && pending == null;

  Future<void> loadOptions() async {
    setState(() {
      checkingOptions = true;
      optionsFailed = false;
    });
    try {
      final result = await widget.api
          .call('/checkout-options')
          .timeout(const Duration(seconds: 8));
      if (!mounted || result is! Map) return;
      setState(() {
        checkoutSettings = {
          ...checkoutSettings,
          ...Map<String, dynamic>.from(result),
        };
        final areas = checkoutSettings['deliveryAreas'] as List? ?? [];
        if (!areas.contains(area)) {
          area = areas.isEmpty ? '' : areas.first as String;
        }
      });
    } catch (_) {
      if (mounted) setState(() => optionsFailed = true);
    } finally {
      if (mounted) setState(() => checkingOptions = false);
    }
  }

  Future<void> pickTable() async {
    final result = await _chooseTable(
      context,
      widget.api,
      optional: true,
      guests: table?['guests'] as int? ?? 2,
    );
    if (!mounted || result == null) return;
    setState(() {
      table = result.isEmpty ? null : result;
      quote = null;
      error = '';
    });
  }

  String giftNote = '';
  bool packaging = false;
  String? slotId;
  List<Json> slots = [];
  Future<void> loadSlots() async {
    try {
      final a = _maps(await widget.api.call('/dining/slots'));
      if (mounted) setState(() => slots = a);
    } catch (e) {
      if (mounted) {
        setState(
          () => error = 'Could not load scheduled times. ${cleanError(e)}',
        );
      }
    }
  }

  bool busy = false;
  String? idem, guest;
  @override
  void initState() {
    super.initState();
    final areas = widget.settings['deliveryAreas'] as List? ?? [];
    area = areas.isNotEmpty ? areas.first : '';
    recover();
    loadOptions();
    loadSlots();
  }

  Future<void> recover() async {
    try {
      final profile = await _local(widget.api, 'taste');
      if (!mounted) return;
      if (name.text.isEmpty) name.text = profile['Name'] ?? '';
      if (phone.text.isEmpty) phone.text = profile['Phone'] ?? '';
      if (address.text.isEmpty) address.text = profile['Address'] ?? '';
      final saved = await widget.api.storage.read(key: 'pendingCheckout');
      if (saved != null && mounted) {
        pending = Map<String, dynamic>.from(jsonDecode(saved));
        idem = pending!['idem'];
        guest = pending!['guest'];
        setState(
          () => error =
              'An earlier checkout needs confirmation. Retry it below; do not place a second order.',
        );
      }
    } catch (e) {
      if (mounted) setState(() => error = cleanError(e));
    }
  }

  @override
  void dispose() {
    for (final c in [name, phone, address, coupon]) {
      c.dispose();
    }
    super.dispose();
  }

  Json payload() => {
    'name': name.text.trim(),
    'phone': phone.text.trim(),
    'address': address.text.trim(),
    'coupon': coupon.text.trim(),
    if (slotId != null) 'slotId': slotId,
    if (giftNote.isNotEmpty) 'giftNote': giftNote,
    if (packaging) 'packaging': true,
    'fulfillment': fulfillment,
    'area': area,
    if (fulfillment == 'dine_in' && table != null)
      'table': {'slot': table!['id'], 'guests': table!['guests']},
    'items': widget.cart
        .map(
          (i) => Map<String, dynamic>.from(i)
            ..remove('name')
            ..remove('displayUnit'),
        )
        .toList(),
  };
  void invalidate() {
    setState(() => quote = null);
  }

  Future<void> review() async {
    if (!form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = '';
      quote = null;
    });
    try {
      final q = await widget.api.call(
        '/quote',
        method: 'POST',
        data: payload(),
        headers: table == null ? const {} : await _private(widget.api),
      );
      if (mounted) {
        setState(() => quote = Map<String, dynamic>.from(q));
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final target = quotePanel.currentContext;
          if (mounted && target != null) {
            Scrollable.ensureVisible(target, duration: houseMotion(context));
          }
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = cleanError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> place() async {
    if (pending == null && (!form.currentState!.validate() || quote == null)) {
      return;
    }
    setState(() {
      busy = true;
      error = '';
    });
    try {
      pending ??= {
        'idem': widget.api.randomToken(),
        'guest': widget.api.randomToken(),
        'payload': {...payload(), 'expectedTotal': quote!['total']},
      };
      idem = pending!['idem'];
      guest = pending!['guest'];
      await widget.api.storage.write(
        key: 'pendingCheckout',
        value: jsonEncode(pending),
      );
      final o = await widget.api.call(
        '/orders',
        method: 'POST',
        data: Map<String, dynamic>.from(pending!['payload']),
        headers: {
          'Idempotency-Key': idem!,
          'X-Order-Token': guest!,
          if (pending!['payload']['table'] != null)
            ...await _private(widget.api),
        },
      );
      await widget.api.saveReceipt(o['id'], guest!);
      await widget.api.storage.delete(key: 'pendingCheckout');
      if (!mounted) return;
      setState(() => busy = false);
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Your order is in!'),
          content: Text(
            '${o['id']}\n${money(o['total'])}'
            '${o['table'] == null ? '' : "\nTable: ${o['table']['label']} · ${_pkt(o['table']['start'])}"}'
            '\nFollow progress in My orders. No online payment was taken.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Got it'),
            ),
          ],
        ),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (e is ApiException && [400, 409].contains(e.status)) {
        await widget.api.storage.delete(key: 'pendingCheckout');
        if (mounted) {
          setState(() {
            pending = null;
            quote = null;
            error =
                '${cleanError(e)} Please review your cart and verify the total again.';
          });
        }
      } else if (mounted) {
        setState(
          () => error =
              '${cleanError(e)}\nRetry uses the same checkout key to prevent duplicate orders.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Guest checkout')),
    body: Form(
      key: form,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const HousePageHeading('Cart & checkout', subtitle: 'Prices in PKR'),
          const SizedBox(height: 15),
          if (pending != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  children: [
                    const Text(
                      'A checkout is awaiting confirmation. Retry the saved request to check its result.',
                    ),
                    const SizedBox(height: 10),
                    FilledButton(
                      onPressed: busy ? null : place,
                      child: const Text('Retry saved checkout'),
                    ),
                  ],
                ),
              ),
            ),
          ...widget.cart.asMap().entries.map(
            (e) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: CinemaGlass(
                child: IconButtonTheme(
                  data: IconButtonThemeData(
                    style: IconButton.styleFrom(
                      foregroundColor: houseBrick,
                      disabledForegroundColor: glassMuted.withValues(
                        alpha: .45,
                      ),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _lineSummary(
                          widget.menu,
                          e.value,
                          '${e.value['variant']} · ${money(e.value['displayUnit'])} each · ${money(e.value['quantity'] * e.value['displayUnit'])}\n${[...e.value['addons'] ?? [], e.value['spice'], e.value['instructions']].where((v) => v != null && v != '' && v != 'Normal').join(' · ')}'
                              .trim(),
                        ),
                        Row(
                          children: [
                            IconButton(
                              tooltip: 'Decrease quantity',
                              onPressed:
                                  busy ||
                                      pending != null ||
                                      e.value['quantity'] <= 1
                                  ? null
                                  : () => setState(() {
                                      e.value['quantity']--;
                                      quote = null;
                                    }),
                              icon: const Icon(Icons.remove),
                            ),
                            AnimatedSwitcher(
                              duration: houseMotion(context, 150),
                              child: Text(
                                '${e.value['quantity']}',
                                key: ValueKey(e.value['quantity']),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Increase quantity',
                              onPressed:
                                  busy ||
                                      pending != null ||
                                      e.value['quantity'] >= 20
                                  ? null
                                  : () => setState(() {
                                      e.value['quantity']++;
                                      quote = null;
                                    }),
                              icon: const Icon(Icons.add),
                            ),
                            const Spacer(),
                            IconButton(
                              tooltip: 'Remove item',
                              onPressed: busy || pending != null
                                  ? null
                                  : () => setState(() {
                                      widget.cart.removeAt(e.key);
                                      quote = null;
                                    }),
                              icon: const Icon(Icons.delete_outline),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (widget.cart.isEmpty)
            const Text('Your cart is empty. Go back to add a dish.')
          else
            PricePanel(
              children: [
                const Text(
                  'Items subtotal',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  money(
                    widget.cart.fold<num>(
                      0,
                      (total, item) =>
                          total + item['quantity'] * item['displayUnit'],
                    ),
                  ),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ],
            ),
          const SizedBox(height: 16),
          const SizedBox(height: 18),
          Text('How would you like your order?', style: houseTitle(28)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _fulfillmentChoice(
                'pickup',
                'Pickup',
                Icons.shopping_bag_outlined,
                true,
              ),
              _fulfillmentChoice(
                'delivery',
                'Delivery',
                Icons.delivery_dining_outlined,
                canDeliver,
              ),
              _fulfillmentChoice(
                'dine_in',
                'Dine-in',
                Icons.table_restaurant_outlined,
                canDineIn,
              ),
            ],
          ),
          if (checkingOptions) const LinearProgressIndicator(),
          if (checkoutSettings['orderingOpen'] == false)
            const Text(
              'The kitchen is closed for food orders. Table-only booking is in My Table.',
              style: TextStyle(color: houseGold),
            ),
          if (optionsFailed)
            TextButton.icon(
              onPressed: loadOptions,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry loading order options'),
            ),
          if (!checkingOptions && !optionsFailed && !canDeliver)
            const Text(
              'Delivery is currently unavailable.',
              style: TextStyle(color: glassMuted),
            ),
          if (!checkingOptions && !optionsFailed && !canDineIn)
            const Text(
              'Dine-in food orders are currently unavailable.',
              style: TextStyle(color: glassMuted),
            ),
          if (fulfillment == 'pickup')
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.storefront_outlined),
              title: const Text('Restaurant pickup'),
              subtitle: Text(checkoutSettings['contact'] as String? ?? ''),
            ),
          if (fulfillment == 'dine_in') ...[
            const SizedBox(height: 12),
            Text('Table reservation (optional)', style: houseTitle(24)),
            Text(
              table == null
                  ? 'You can place a dine-in order without reserving a table.'
                  : '${table!['label']} · ${_pkt(table!['start'])} · ${table!['guests']} guests',
              style: const TextStyle(color: glassMuted),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                OutlinedButton.icon(
                  onPressed: editable ? pickTable : null,
                  icon: const Icon(Icons.event_available_outlined, size: 20),
                  label: Text(table == null ? 'Find a table' : 'Change table'),
                ),
                if (table != null)
                  TextButton(
                    onPressed: editable
                        ? () => setState(() {
                            table = quote = null;
                            error = '';
                          })
                        : null,
                    child: const Text('Continue without a table'),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          if (slots.any((s) => s['kind'] == fulfillment))
            DropdownButtonFormField<String>(
              key: ValueKey(fulfillment),
              isExpanded: true,
              initialValue: slotId ?? '',
              decoration: const InputDecoration(labelText: 'Preferred time'),
              items: [
                const DropdownMenuItem(
                  value: '',
                  child: Text('Next available'),
                ),
                for (final s in slots.where((s) => s['kind'] == fulfillment))
                  DropdownMenuItem(
                    value: s['id'] as String,
                    child: Text('${s['label']} · ${_pkt(s['start'])}'),
                  ),
              ],
              onChanged: busy || pending != null
                  ? null
                  : (v) => setState(() {
                      slotId = v == '' ? null : v;
                      quote = null;
                    }),
            ),
          if (checkoutSettings['giftMessages'] == true)
            TextFormField(
              maxLength: 180,
              enabled: pending == null && !busy,
              decoration: const InputDecoration(
                labelText: 'Gift message (optional)',
              ),
              onChanged: (v) => setState(() {
                giftNote = v.trim();
                quote = null;
              }),
            ),
          if ((checkoutSettings['packagingLabel'] ?? '') != '')
            CheckboxListTile(
              title: Text(
                '${checkoutSettings['packagingLabel']} · ${money(checkoutSettings['packagingFee'] ?? 0)}',
              ),
              value: packaging,
              onChanged: pending != null || busy
                  ? null
                  : (v) => setState(() {
                      packaging = v ?? false;
                      quote = null;
                    }),
            ),
          field(name, 'Your name', 80),
          field(phone, 'Phone number', 25, keyboard: TextInputType.phone),
          if (fulfillment == 'delivery') ...[
            DropdownButtonFormField<String>(
              initialValue: area.isEmpty ? null : area,
              decoration: const InputDecoration(labelText: 'Delivery area'),
              items: (checkoutSettings['deliveryAreas'] as List? ?? [])
                  .map(
                    (s) => DropdownMenuItem<String>(value: s, child: Text(s)),
                  )
                  .toList(),
              onChanged: busy || pending != null
                  ? null
                  : (v) => setState(() {
                      area = v!;
                      quote = null;
                    }),
              validator: (v) => v == null ? 'Select delivery area' : null,
            ),
            const SizedBox(height: 14),
            field(address, 'Delivery address', 300),
          ],
          TextField(
            controller: coupon,
            enabled: !busy && pending == null,
            maxLength: 30,
            onChanged: (_) => invalidate(),
            decoration: const InputDecoration(
              labelText: 'Promo code (optional)',
            ),
          ),
          const SizedBox(height: 8),
          Text(switch (fulfillment) {
            'delivery' => 'Cash on delivery',
            'dine_in' => 'Pay at the restaurant',
            _ => 'Payment at pickup',
          }, style: const TextStyle(fontWeight: FontWeight.w700)),
          const Text(
            'Pay in cash when you receive your order.',
            style: TextStyle(fontSize: 12),
          ),
          const SizedBox(height: 16),
          if (error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(error, style: const TextStyle(color: houseError)),
            ),
          if (quote != null)
            Card(
              key: quotePanel,
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  children: [
                    Text('Verified total', style: houseTitle(27)),
                    for (final pair in [
                      ['Subtotal', 'subtotal'],
                      ['Discount', 'discount'],
                      ['Delivery', 'delivery'],
                      ['Tax', 'tax'],
                      if (quote!.containsKey('service'))
                        ['Service charge', 'service'],
                      if ((quote!['packagingFee'] ?? 0) > 0)
                        ['Packaging', 'packagingFee'],
                      ['Total', 'total'],
                    ])
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(pair[0]),
                            Text(
                              '${pair[1] == 'discount' ? '-' : ''}${money(quote![pair[1]])}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          if (busy)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: CircularProgressIndicator(),
              ),
            ),
          if (MediaQuery.viewInsetsOf(context).bottom > 0)
            SizedBox(width: double.infinity, child: checkoutAction()),
          const SizedBox(height: 16),
        ],
      ),
    ),
    bottomNavigationBar: MediaQuery.viewInsetsOf(context).bottom > 0
        ? null
        : HouseActionBar(
            child: SizedBox(width: double.infinity, child: checkoutAction()),
          ),
  );

  Widget checkoutAction() => quote != null && pending == null
      ? FilledButton(
          onPressed: busy ? null : place,
          child: const Text('Confirm and place order'),
        )
      : FilledButton.icon(
          onPressed: !editable || widget.cart.isEmpty ? null : review,
          icon: const Icon(Icons.arrow_forward_rounded, size: 20),
          label: const Text('Review verified total'),
        );

  Widget _fulfillmentChoice(
    String mode,
    String label,
    IconData icon,
    bool available,
  ) => ChoiceChip(
    avatar: Icon(icon, size: 19),
    label: Text(label),
    selected: fulfillment == mode,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    onSelected: !editable || !available
        ? null
        : (_) {
            if (fulfillment == mode) return;
            setState(() {
              fulfillment = mode;
              slotId = null;
              table = quote = null;
              error = '';
            });
          },
  );

  Widget field(
    TextEditingController controller,
    String label,
    int max, {
    TextInputType? keyboard,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: TextFormField(
      controller: controller,
      enabled: !busy && pending == null,
      maxLength: max,
      keyboardType: keyboard,
      onChanged: (_) => invalidate(),
      decoration: InputDecoration(labelText: label),
      validator: (v) =>
          v == null || v.trim().isEmpty ? 'Please enter $label' : null,
    ),
  );
}

class OrdersPage extends StatefulWidget {
  final RestaurantApi api;
  final ReviewBatch? review;
  final bool visible;
  final List<Json> menu;
  const OrdersPage({
    super.key,
    required this.api,
    this.review,
    this.visible = true,
    this.menu = const [],
  });
  @override
  State<OrdersPage> createState() => _OrdersPageState();
}

class _OrdersPageState extends State<OrdersPage> with WidgetsBindingObserver {
  bool foreground = true;
  @override
  void didUpdateWidget(OrdersPage old) {
    super.didUpdateWidget(old);
    if (widget.visible && !old.visible && foreground) {
      load();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    if (foreground && widget.visible) {
      load();
    }
  }

  List<Json> orders = [];
  String error = '';
  bool loading = true, fetching = false, retrying = false;
  Json? pending;
  Timer? timer;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.visible) {
      load();
    }
    timer = Timer.periodic(const Duration(seconds: 12), (_) {
      if (foreground && widget.visible) {
        load(silent: true);
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    super.dispose();
  }

  Future<void> load({bool silent = false}) async {
    if (fetching) return;
    fetching = true;
    try {
      final saved = await widget.api.storage.read(key: 'pendingCheckout');
      final pendingValue = saved == null
          ? null
          : Map<String, dynamic>.from(jsonDecode(saved));
      final receipts = await widget.api.receipts(), results = <Json>[];
      for (final receipt in receipts.take(50)) {
        final o = await widget.api.call(
          '/orders/${receipt['id']}',
          headers: {'X-Order-Token': receipt['token']},
        );
        results.add(Map<String, dynamic>.from(o));
      }
      if (mounted) {
        setState(() {
          orders = results;
          pending = pendingValue;
          error = '';
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = cleanError(e));
    } finally {
      fetching = false;
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> retryPending() async {
    if (pending == null || retrying) return;
    setState(() => retrying = true);
    try {
      final p = pending!;
      final o = await widget.api.call(
        '/orders',
        method: 'POST',
        data: Map<String, dynamic>.from(p['payload']),
        headers: {
          'Idempotency-Key': p['idem'],
          'X-Order-Token': p['guest'],
          if (p['payload']['table'] != null) ...await _private(widget.api),
        },
      );
      await widget.api.saveReceipt(o['id'], p['guest']);
      await widget.api.storage.delete(key: 'pendingCheckout');
      await load();
    } catch (e) {
      if (e is ApiException && [400, 409].contains(e.status)) {
        await widget.api.storage.delete(key: 'pendingCheckout');
        if (mounted) setState(() => pending = null);
      }
      if (mounted) setState(() => error = cleanError(e));
    } finally {
      if (mounted) setState(() => retrying = false);
    }
  }

  @override
  Widget build(BuildContext context) => loading
      ? const Center(child: CircularProgressIndicator())
      : RefreshIndicator(
          onRefresh: load,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const HousePageHeading(
                'My orders',
                subtitle: 'Status updates from restaurant staff.',
              ),
              const SizedBox(height: 12),
              if (pending != null)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        const Text(
                          'A checkout needs confirmation. Retry the saved request without creating a duplicate order.',
                        ),
                        FilledButton(
                          onPressed: retrying ? null : retryPending,
                          child: Text(
                            retrying ? 'Checking…' : 'Recover saved checkout',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (error.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(error, style: const TextStyle(color: houseError)),
                ),
              if (orders.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 50),
                  child: Text(
                    'No saved orders yet. Orders placed on this device will appear here.',
                  ),
                ),
              ...orders.map(
                (o) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: CinemaGlass(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 12,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                'Order #${o['id']}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16,
                                ),
                              ),
                              HouseStatus(_orderStatus(o['status'] as String)),
                            ],
                          ),
                          const SizedBox(height: 8),
                          _OrderProgress(
                            status: o['status'] as String,
                            delivery: o['fulfillment'] == 'delivery',
                          ),
                          const SizedBox(height: 8),
                          Text(switch (o['fulfillment']) {
                            'delivery' => 'Delivery',
                            'dine_in' => 'Dine-in',
                            _ => 'Restaurant pickup',
                          }),
                          Text(
                            money(o['total']),
                            style: const TextStyle(
                              color: houseGold,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            o['eta'] == null
                                ? 'Staff has not provided an estimate yet.'
                                : 'Preparation estimate: ${o['eta']} minutes (not a delivery guarantee)',
                          ),
                          if (o['slot'] != null)
                            Text('Scheduled: ${_pkt(o['slot']['start'])}'),
                          if (o['table'] != null)
                            Text(
                              '${o['table']['label']} · ${_pkt(o['table']['start'])} · ${o['table']['guests']} guests',
                            ),
                          if (widget.review != null)
                            TextButton(
                              onPressed: () => widget.review!(
                                _maps(o['lines']),
                                title: 'Review previous order',
                              ),
                              style: TextButton.styleFrom(
                                foregroundColor: houseBrick,
                              ),
                              child: const Text('Reorder at today’s prices'),
                            ),
                          const Divider(),
                          ..._maps(o['lines']).map(
                            (l) => Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: _lineSummary(
                                widget.menu,
                                l,
                                '${l['quantity']} × ${l['variant']}',
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            _pkt(o['createdAt']),
                            style: const TextStyle(
                              fontSize: 11,
                              color: glassMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
}

Widget _lineSummary(List<Json> menu, Json line, String detail) {
  final product = menu
      .where((dish) => dish['id'] == line['productId'])
      .firstOrNull;
  return HouseLineSummary(
    title:
        '${line['participant'] == null ? '' : "${line['participant']} · "}${line['name']}',
    detail: detail,
    photo: product == null ? null : dishImagePath(product),
    illustrative: product?['photoIllustrative'] == true,
  );
}

String _orderStatus(String status) {
  final words = status.replaceAll('_', ' ');
  return words.isEmpty
      ? 'Status unavailable'
      : words[0].toUpperCase() + words.substring(1);
}

class _OrderProgress extends StatelessWidget {
  const _OrderProgress({required this.status, required this.delivery});
  final String status;
  final bool delivery;

  @override
  Widget build(BuildContext context) {
    final stages = [
      'placed',
      'accepted',
      'preparing',
      'ready',
      if (delivery) 'out_for_delivery',
      'completed',
    ];
    final current = stages.indexOf(status);
    if (current < 0) return const SizedBox.shrink();
    return Wrap(
      spacing: 12,
      runSpacing: 7,
      children: [
        for (final (index, step) in stages.indexed)
          Semantics(
            selected: index == current,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 4,
              children: [
                Icon(
                  index < current
                      ? Icons.check_circle_outline
                      : index == current
                      ? Icons.circle
                      : Icons.circle_outlined,
                  size: 10,
                  color: index <= current ? houseBrick : glassMuted,
                ),
                Text(
                  _orderStatus(step),
                  style: TextStyle(
                    fontSize: 11,
                    color: index == current ? houseInk : glassMuted,
                    fontWeight: index == current
                        ? FontWeight.w800
                        : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class ChatPage extends StatefulWidget {
  final RestaurantApi api;
  final VoidCallback? openMenu;
  final ReviewBatch? review;
  final List<Json> menu;
  final void Function(Json, int)? choose;
  const ChatPage({
    super.key,
    this.menu = const [],
    this.choose,
    required this.api,
    this.openMenu,
    this.review,
  });
  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  static const _speech = MethodChannel('friends/media');
  bool listening = false;
  String? voiceNote;
  Future<void> dictate() async {
    if (listening) {
      setState(() => listening = false);
      await _speech.invokeMethod('cancel');
      return;
    }
    if (busy) return;
    final draft = input.text;
    FocusScope.of(context).unfocus();
    setState(() {
      listening = true;
      voiceNote = 'Listening in English…';
    });
    _speech.setMethodCallHandler((call) async {
      if (mounted && listening && call.method == 'partial') {
        input.text = call.arguments as String;
      }
    });
    try {
      final words = await _speech.invokeMethod<String>('listen', 'en-US');
      if (!mounted) return;
      if (!listening ||
          words == null ||
          words.isEmpty ||
          !TickerMode.valuesOf(context).enabled) {
        input.text = draft;
        voiceNote = 'Try the mic again or type your question.';
        return;
      }
      listening = false;
      if (draft.isNotEmpty) {
        input.text = '$draft $words';
        voiceNote = 'Review and send your question.';
        return;
      }
      voiceNote = null;
      await send(words, true);
    } catch (_) {
      if (mounted) {
        input.text = draft;
        voiceNote = 'Check microphone permission or type instead.';
      }
    } finally {
      _speech.setMethodCallHandler(null);
      if (mounted) setState(() => listening = false);
    }
  }

  final input = TextEditingController();
  final messages = <Json>[
    {
      'text': RestaurantApi.customAI
          ? 'Salaam! Ask about opening hours, prices or ingredients. Biryani kitne ki hai?'
          : 'Salaam! What sounds good today? Tell me how many people, your taste and your food budget. Main menu se aap ke liye meal bana sakta hoon.',
      'user': false,
    },
  ];
  bool busy = false;
  Json? mealContext;
  final scroll = ScrollController();
  String? failedQuestion;
  @override
  void dispose() {
    scroll.dispose();
    input.dispose();
    super.dispose();
  }

  Future<void> send([String? question, bool spoken = false]) async {
    if (listening) return;
    final text = (question ?? input.text).trim();
    if (text.isEmpty || busy) return;
    input.clear();
    setState(() {
      messages.add({'text': text, 'user': true});
      failedQuestion = null;
      busy = true;
    });
    try {
      final r = await widget.api.call(
        '/chat',
        method: 'POST',
        data: {'message': text, 'context': ?mealContext, if (RestaurantApi.customAI) 'restaurantQuestion': true},
      );
      if (r['mode'] == 'faq' &&
          [
            'provider_timeout',
            'provider_connection',
            'provider_http_429',
            'provider_http_503',
          ].contains(r['reason'])) {
        failedQuestion = text;
      }
      if (mounted) {
        if (r['context'] is Map) {
          mealContext = Map<String, dynamic>.from(r['context'] as Map);
        }
        setState(
          () => messages.add({
            'text': r['answer'],
            'user': false,
            'notice': r['notice'] ?? 'Basic FAQ fallback',
            'sources': (r['sources'] as List).join(', '),
            'package': r['package'],
          }),
        );
        if (spoken && TickerMode.valuesOf(context).enabled) {
          try {
            final ok = await _speech.invokeMethod<bool>(
              'say',
              (r['answer'] as String)
                  .replaceAll('PKR', 'rupees')
                  .replaceAll('·', ', '),
            );
            if (ok != true) {
              voiceNote = 'Install an offline English voice to hear answers.';
            }
          } catch (_) {
            voiceNote = 'Audio unavailable. See the text reply.';
          }
        }
      }
    } catch (e) {
      failedQuestion = text;
      if (mounted) {
        setState(
          () => messages.add({
            'text':
                'Could not connect. Check that the laptop backend is running, then retry. ${cleanError(e)} You can still use the normal ordering flow when the backend is available.',
            'user': false,
          }),
        );
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && scroll.hasClients) {
            scroll.jumpTo(scroll.position.maxScrollExtent);
          }
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
        child: ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const FriendsHostAvatar(),
          title: Text('Ask Friends AI', style: houseTitle(34)),
          subtitle: const Text(
            RestaurantApi.customAI
                ? 'Restaurant AI - English / Roman Urdu'
                : 'On-device menu guide · English / Roman Urdu',
            style: TextStyle(color: houseOnRedMuted),
          ),
          trailing: IconButton(
            tooltip: 'Start a new meal',
            onPressed: busy ? null : () => send('New meal'),
            style: IconButton.styleFrom(
              foregroundColor: houseWhite,
              disabledForegroundColor: houseRule,
            ),
            icon: const Icon(Icons.restaurant_menu_rounded),
          ),
        ),
      ),
      Expanded(
        child: ListView(
          controller: scroll,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (widget.choose != null)
                  for (final voice in [true, false])
                    ActionChip(
                      avatar: Icon(
                        voice ? Icons.mic_rounded : Icons.image_search_rounded,
                      ),
                      label: Text(voice ? "Voice order" : "Identify food"),
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (_) =>
                            _MediaDialog(chat: widget, voice: voice),
                      ),
                    ),
                for (final question in [
                  '2 log, PKR 1200, spicy burger package',
                  'Aaj mosam ke hisaab se kya khaun?',
                  'Burger prices and sizes?',
                  'Delivery fee and opening hours?',
                ])
                  ActionChip(
                    label: Text(question),
                    onPressed: busy ? null : () => send(question),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            ...messages.map(
              (m) => Align(
                alignment: m['user']
                    ? Alignment.centerRight
                    : Alignment.centerLeft,
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 540),
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: m['user'] ? houseSelection : houseTint,
                    border: Border.all(
                      color: m['user'] ? houseEdge : houseRule,
                    ),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (m['package'] != null)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 8),
                          child: Text(
                            'Your menu pick',
                            style: TextStyle(
                              color: houseBrick,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      Text(
                        m['text'],
                        style: TextStyle(color: m['user'] ? Colors.white : ink),
                      ),
                      if (m['notice'] != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          m['notice'],
                          style: const TextStyle(
                            fontSize: 12,
                            color: glassMuted,
                          ),
                        ),
                      ],
                      if (m['package'] != null && widget.review != null)
                        FilledButton.tonal(
                          onPressed: () => widget.review!(
                            _maps(m['package']['lines']),
                            budget: m['package']['budget'],
                            title: 'Review recommended meal',
                          ),
                          child: const Text('Review & add meal to cart'),
                        ),
                      if (m['package'] != null && widget.openMenu != null)
                        TextButton.icon(
                          onPressed: widget.openMenu,
                          icon: const Icon(Icons.restaurant_menu_rounded),
                          label: const Text('Choose items in Menu'),
                        ),
                      if (m['sources'] != null && m['sources'] != '')
                        Text(
                          'Reference context: ${m['sources']}',
                          style: const TextStyle(
                            fontSize: 10,
                            color: glassMuted,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            if (failedQuestion != null && !busy)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => send(failedQuestion),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Retry question'),
                ),
              ),
            if (!busy && messages.last['package'] != null)
              Wrap(
                spacing: 8,
                children: [
                  for (final suggestion in [
                    'Another option',
                    'No side',
                    'New meal',
                  ])
                    ActionChip(
                      label: Text(suggestion),
                      onPressed: () => send(suggestion),
                    ),
                ],
              ),
            if (busy) const Text('Checking current restaurant information…'),
            if (busy)
              const Padding(
                padding: EdgeInsets.all(12),
                child: LinearProgressIndicator(),
              ),
          ],
        ),
      ),
      SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  controller: input,
                  maxLength: 600,
                  maxLines: 3,
                  minLines: 1,
                  enabled: !busy,
                  readOnly: listening,
                  decoration: InputDecoration(
                    suffixIcon: IconButton(
                      tooltip: listening ? 'Stop listening' : 'Ask by voice',
                      onPressed: busy ? null : dictate,
                      icon: Icon(
                        listening
                            ? Icons.stop_circle_rounded
                            : Icons.mic_rounded,
                      ),
                    ),
                    labelText: RestaurantApi.customAI ? 'Ask the restaurant' : 'Ask your menu host',
                    helperMaxLines: 2,
                    helperText:
                        voiceNote ?? 'English mic · No personal details',
                  ),
                  onSubmitted: (_) => send(),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: busy || listening ? null : () => send(),
                tooltip: 'Send message',
                icon: const Icon(Icons.send),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}
