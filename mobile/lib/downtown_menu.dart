import 'package:flutter/material.dart';
import 'api.dart';
import 'hand_refresh.dart';
import 'house_style.dart';
import 'menu_options.dart';

const _groups = ['Pizza', 'Desi & BBQ', 'Fast Food', 'Deals', 'Sides & Drinks'];
const _marks = {
  'Pizza': Icons.local_pizza_outlined,
  'Desi & BBQ': Icons.outdoor_grill_outlined,
  'Fast Food': Icons.lunch_dining_outlined,
  'Deals': Icons.restaurant_menu_rounded,
  'Sides & Drinks': Icons.local_drink_outlined,
};
String _group(Json p) => p['group'] ?? 'More';
String _search(String s) => s
    .toLowerCase()
    .replaceAll('kebab', 'kabab')
    .replaceAll('qeema', 'keema')
    .replaceAll('karhai', 'karahi')
    .replaceAll('b.b.q', 'bbq');

class DowntownMenu extends StatefulWidget {
  final List<Json> products;
  final bool paused;
  final Future<void> Function() onRefresh;
  final GlobalKey<RefreshIndicatorState>? refreshKey;
  final ValueChanged<Json> onChoose;
  const DowntownMenu({
    super.key,
    required this.products,
    required this.paused,
    required this.onRefresh,
    this.refreshKey,
    required this.onChoose,
  });
  @override
  State<DowntownMenu> createState() => _DowntownMenuState();
}

class _DowntownMenuState extends State<DowntownMenu> {
  String group = 'Pizza', category = 'All';
  final search = TextEditingController();
  bool filtersOpen = false;
  bool availableOnly = false, vegetarianOnly = false;
  String heat = 'Any spice';
  int budget = 0;
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final all = widget.products, query = _search(search.text.trim());
    final groups = <String>{
      ..._groups.where((g) => all.any((p) => _group(p) == g)),
      ...all.map(_group),
    };
    final active = groups.contains(group) ? group : groups.firstOrNull;
    final section = all.where((p) => _group(p) == active);
    final categories = section.map((p) => p['category'] as String).toSet();
    final entries = (query.isEmpty ? section : all).where((p) {
      final text = _search(
        "${p['name']} ${p['category']} ${_group(p)} ${p['description'] ?? ''} ${p['ingredients'] ?? ''} ${[for (final v in pricedChoices(p['variants'])) v['name']].join(' ')}",
      );
      return (query.isNotEmpty ||
              !categories.contains(category) ||
              p['category'] == category) &&
          query.split(RegExp(r'\s+')).every(text.contains) &&
          (!vegetarianOnly || p['vegetarian'] == true) &&
          (heat == 'Any spice' || p['heat'] == heat) &&
          (budget == 0 || (hasMenuPrice(p) && p['price'] <= budget)) &&
          (!availableOnly || (hasMenuPrice(p) && p['available'] == true));
    }).toList();
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const HousePageHeading('Explore menu'),
        const SizedBox(height: 10),
        if (widget.paused)
          const Text('Ordering is paused. You can still browse the menu.'),
        TextField(
          controller: search,
          onChanged: (_) => setState(() {}),
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            labelText: 'Search the whole menu',
            hintText: 'Try biryani, karahi or pizza',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: search.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear search',
                    onPressed: () {
                      search.clear();
                      setState(() {});
                    },
                    icon: const Icon(Icons.close),
                  ),
          ),
        ),
        if (query.isEmpty) ...[
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              spacing: 8,
              children: [
                for (final g in groups)
                  ChoiceChip(
                    avatar: Icon(
                      _marks[g] ?? Icons.restaurant_outlined,
                      size: 17,
                      color: g == active ? houseGold : glassMuted,
                    ),
                    showCheckmark: false,
                    side: BorderSide(
                      color: g == active ? houseBrick : houseRule,
                    ),
                    selectedColor: houseSelection,
                    label: Text(g),
                    selected: g == active,
                    onSelected: (_) => setState(() {
                      group = g;
                      category = 'All';
                    }),
                  ),
              ],
            ),
          ),
          if (categories.length > 1)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: DropdownButtonFormField<String>(
                isExpanded: true,
                key: ValueKey('$active/$category'),
                initialValue: categories.contains(category) ? category : 'All',
                decoration: const InputDecoration(labelText: 'Menu section'),
                items: [
                  for (final c in ['All', ...categories])
                    DropdownMenuItem(
                      value: c,
                      child: Text(c == 'All' ? 'All in $active' : c),
                    ),
                ],
                onChanged: (c) => setState(() => category = c ?? 'All'),
              ),
            ),
        ],
        const SizedBox(height: 16),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          children: [
            Text(
              query.isEmpty
                  ? '${active ?? 'Menu'} · ${entries.length}'
                  : entries.length == 1
                  ? '1 match'
                  : '${entries.length} matches',
              style: houseTitle(23),
            ),
            TextButton.icon(
              onPressed: () => setState(() => filtersOpen = !filtersOpen),
              icon: const Icon(Icons.tune_rounded),
              label: Text(
                budget != 0 ||
                        availableOnly ||
                        vegetarianOnly ||
                        heat != 'Any spice'
                    ? 'Filters · active'
                    : 'Filters',
              ),
            ),
          ],
        ),
        if (filtersOpen) ...[
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              PopupMenuButton<int>(
                tooltip: 'Filter by starting price',
                initialValue: budget,
                onSelected: (value) => setState(() => budget = value),
                itemBuilder: (_) => [
                  for (final value in [0, 300, 500, 1000, 2000])
                    PopupMenuItem(
                      value: value,
                      child: Text(
                        value == 0 ? 'Any price' : 'Up to PKR $value',
                      ),
                    ),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 14,
                    horizontal: 6,
                  ),
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(budget == 0 ? 'Any price' : 'Up to PKR $budget'),
                      const Icon(Icons.arrow_drop_down, size: 18),
                    ],
                  ),
                ),
              ),
              FilterChip(
                label: const Text('Available only'),
                selected: availableOnly,
                onSelected: (v) => setState(() => availableOnly = v),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            children: [
              FilterChip(
                label: const Text('Verified vegetarian'),
                selected: vegetarianOnly,
                onSelected: (b) => setState(() => vegetarianOnly = b),
              ),
              PopupMenuButton<String>(
                tooltip: 'Verified spice level',
                onSelected: (v) => setState(() => heat = v),
                itemBuilder: (_) => [
                  for (final v in ['Any spice', 'Mild', 'Medium', 'Hot'])
                    PopupMenuItem(value: v, child: Text(v)),
                ],
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text('$heat ▾'),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 8),
      ],
    );
    return SafeArea(
      top: false,
      child: HandRefresh(
        indicatorKey: widget.refreshKey,
        onRefresh: widget.onRefresh,
        child: ListView.builder(
          key: const PageStorageKey('downtown-menu'),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          physics: const AlwaysScrollableScrollPhysics(
            parent: ClampingScrollPhysics(),
          ),
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
          itemCount: entries.length + 1 + (entries.isEmpty ? 1 : 0),
          itemBuilder: (context, i) {
            if (i == 0) return header;
            if (entries.isEmpty) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Text(
                  query.isEmpty
                      ? 'No dishes available in this section. Try another section or turn off the filter.'
                      : 'No matching dishes. Try another name or clear the search.',
                ),
              );
            }
            final p = entries[i - 1];
            return _DishRow(product: p, choose: widget.onChoose);
          },
        ),
      ),
    );
  }
}

class _DishRow extends StatelessWidget {
  final Json product;
  final ValueChanged<Json> choose;
  const _DishRow({required this.product, required this.choose});
  @override
  Widget build(BuildContext context) {
    final p = product,
        variants = pricedChoices(p['variants']),
        ok = p['available'] == true && hasMenuPrice(p);
    final portion = variants.length > 1
        ? '${variants.first['name']} to ${variants.last['name']}'
        : variants.firstOrNull?['name'] ?? '';
    final detail = [
      if (portion != 'Standard' && portion != 'Deal') portion,
      if ((p['description'] ?? '').isNotEmpty) p['description'],
      if (p['windowLabel'] != null) p['windowLabel'],
    ].join(' · ');
    final photoPath = dishImagePath(p);
    final title = Text(
      p['name'],
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
    );
    final summary = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          p['category'],
          style: const TextStyle(
            color: glassMuted,
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
        const SizedBox(height: 4),
        if (photoPath == null)
          DishHero(dish: p, origin: 'menu', child: title)
        else
          title,
        if (photoPath != null && p['photoIllustrative'] == true)
          const IllustrativePhotoNote(),
        if (detail.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(detail, style: const TextStyle(color: glassMuted)),
          ),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: houseTint,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                child: Text(
                  hasMenuPrice(p)
                      ? '${variants.length > 1 ? 'From ' : ''}PKR ${p['price']}'
                      : 'Price unavailable',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    letterSpacing: .35,
                    color: houseGold,
                  ),
                ),
              ),
            ),
            Text(
              ok ? 'Choose  ›' : 'Unavailable',
              style: TextStyle(
                color: ok ? houseBrick : glassMuted,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: CinemaGlass(
        onTap: ok ? () => choose(p) : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: photoPath == null
              ? summary
              : LayoutBuilder(
                  builder: (context, bounds) {
                    final stacked =
                        bounds.maxWidth < 250 ||
                        MediaQuery.textScalerOf(context).scale(16) > 26;
                    final photo = DishHero(
                      dish: p,
                      origin: 'menu',
                      child: MenuPhoto(
                        path: photoPath,
                        height: stacked ? 124 : 70,
                        thumbnail: true,
                      ),
                    );
                    return stacked
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: 10,
                            children: [photo, summary],
                          )
                        : Row(
                            spacing: 12,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(width: 88, child: photo),
                              Expanded(child: summary),
                            ],
                          );
                  },
                ),
        ),
      ),
    );
  }
}
