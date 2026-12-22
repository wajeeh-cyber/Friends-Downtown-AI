import 'package:flutter/material.dart';
import 'api.dart';
import 'house_style.dart';
import 'menu_options.dart';

class Arrival extends StatelessWidget {
  const Arrival({
    super.key,
    required this.products,
    required this.choose,
    required this.loading,
    this.forYou = const [],
    this.chooseRecommendation,
    this.notice,
    this.retry,
    this.onRefresh,
    this.refreshKey,
  });
  final List<Json> products;
  final List<Json> forYou;
  final ValueChanged<Json> choose;
  final ValueChanged<Json>? chooseRecommendation;
  final bool loading;
  final String? notice;
  final VoidCallback? retry;
  final RefreshCallback? onRefresh;
  final GlobalKey<RefreshIndicatorState>? refreshKey;

  @override
  Widget build(BuildContext context) {
    final available = {
      for (final dish in products)
        if (dish['available'] == true && hasMenuPrice(dish)) dish['id']: dish,
    };
    List<Json> select(List<int> ids) => [for (final id in ids) ?available[id]];
    final featured = select([
      1101,
      2701,
      1301,
      3002,
    ]).where((p) => dishImagePath(p) != null).toList();
    final deals = select([2301, 2201, 2401]);
    final favourites = select([
      1101,
      2701,
      1301,
      3002,
      1503,
      3103,
      1102,
      2706,
      1401,
      2704,
      1601,
      1901,
    ]);
    final list = ListView(
      key: const PageStorageKey('arrival'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
      children: [
        const HouseWordmark(),
        const SizedBox(height: 12),
        if (featured.isNotEmpty)
          _KitchenCarousel(dishes: featured, choose: choose),
        if (loading)
          const LinearProgressIndicator(semanticsLabel: 'Loading menu'),
        if (notice != null)
          ListTile(
            title: Text(notice!),
            trailing: IconButton(
              tooltip: 'Reload local menu',
              onPressed: retry,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ),
        if (deals.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('Special deals', style: houseTitle(29)),
          const SizedBox(height: 7),
          for (final deal in deals)
            Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: MenuShowcaseRow(dish: deal, onTap: () => choose(deal)),
            ),
        ],
        if (forYou.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text('For You', style: houseTitle(29)),
          const SizedBox(height: 7),
          for (final dish in forYou)
            Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: MenuShowcaseRow(
                dish: dish,
                onTap: () => (chooseRecommendation ?? choose)(dish),
              ),
            ),
        ],
        if (favourites.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text('House favourites', style: houseTitle(29)),
          const SizedBox(height: 7),
          _FavouriteGrid(dishes: favourites, choose: choose),
        ],
      ],
    );
    final refresh = onRefresh;
    return SafeArea(
      top: false,
      child: refresh == null
          ? list
          : RefreshIndicator(
              key: refreshKey,
              onRefresh: refresh,
              semanticsLabel: 'Refresh menu',
              child: list,
            ),
    );
  }
}

class _KitchenCarousel extends StatefulWidget {
  const _KitchenCarousel({required this.dishes, required this.choose});
  final List<Json> dishes;
  final ValueChanged<Json> choose;

  @override
  State<_KitchenCarousel> createState() => _KitchenCarouselState();
}

class _KitchenCarouselState extends State<_KitchenCarousel> {
  final _controller = PageController(keepPage: false);
  int _page = 0;

  @override
  void didUpdateWidget(covariant _KitchenCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_page < widget.dishes.length) return;
    _page = widget.dishes.length - 1;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _controller.hasClients) _controller.jumpToPage(_page);
    });
  }

  void _move(int index) {
    final duration = houseMotion(context, 220);
    if (duration == Duration.zero) {
      _controller.jumpToPage(index);
    } else {
      _controller.animateToPage(
        index,
        duration: duration,
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final contentWidth = MediaQuery.sizeOf(context).width - 64;
    double measure(String value, TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(text: value, style: style),
        textScaler: scaler,
        textDirection: Directionality.of(context),
      )..layout(maxWidth: contentWidth);
      final height = painter.height;
      painter.dispose();
      return height;
    }

    final bodyStyle = DefaultTextStyle.of(context).style;
    final height = widget.dishes
        .map((dish) {
          final title = measure(dish['name'], houseTitle(30));
          final category = measure(
            dish['category'],
            bodyStyle.copyWith(fontWeight: FontWeight.w800),
          );
          final button =
              measure('View dish', Theme.of(context).textTheme.labelLarge!) +
              32;
          final note = dish['photoIllustrative'] == true
              ? measure(
                      'Illustrative photo',
                      bodyStyle.copyWith(fontSize: 11),
                    ) +
                    4
              : 0;
          return title + category + button + note + 55;
        })
        .fold<double>(184, (height, next) => next > height ? next : height);
    final total = widget.dishes.length;
    return Column(
      children: [
        SizedBox(
          height: height,
          child: PageView.builder(
            controller: _controller,
            itemCount: total,
            onPageChanged: (i) => setState(() => _page = i),
            itemBuilder: (context, index) {
              final dish = widget.dishes[index];
              return _KitchenSlide(
                dish: dish,
                onTap: () => widget.choose(dish),
              );
            },
          ),
        ),
        if (total > 1)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: 'Previous featured dish',
                onPressed: _page == 0 ? null : () => _move(_page - 1),
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Semantics(
                label: 'Featured dish ${_page + 1} of $total',
                liveRegion: true,
                child: Row(
                  spacing: 6,
                  children: [
                    for (var i = 0; i < total; i++)
                      AnimatedContainer(
                        duration: houseMotion(context, 160),
                        width: i == _page ? 17 : 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: i == _page ? houseGold : glassMuted,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Next featured dish',
                onPressed: _page == total - 1 ? null : () => _move(_page + 1),
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
      ],
    );
  }
}

class _KitchenSlide extends StatelessWidget {
  const _KitchenSlide({required this.dish, required this.onTap});
  final Json dish;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => HouseFeature(
    radius: 18,
    child: Stack(
      fit: StackFit.expand,
      children: [
        MenuPhoto(path: dishImagePath(dish), height: 180),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xff211417), Color(0xe6211417), Color(0x3d211417)],
              stops: [0, .47, 1],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 7,
            children: [
              Text(
                dish['category'],
                style: const TextStyle(
                  color: houseGold,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(dish['name'], style: houseTitle(30)),
              FilledButton.icon(
                onPressed: onTap,
                icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                label: const Text('View dish'),
              ),
              if (dish['photoIllustrative'] == true)
                const Align(
                  alignment: Alignment.centerRight,
                  child: _IllustrationLabel(),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _FavouriteGrid extends StatelessWidget {
  const _FavouriteGrid({required this.dishes, required this.choose});
  final List<Json> dishes;
  final ValueChanged<Json> choose;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final text = MediaQuery.textScalerOf(context).scale(14);
      final columns = switch ((bounds.maxWidth, text)) {
        (>= 280, <= 17) => 3,
        (>= 275, <= 24) => 2,
        _ => 1,
      };
      return Column(
        spacing: 8,
        children: [
          for (var start = 0; start < dishes.length; start += columns)
            IntrinsicHeight(
              child: Row(
                spacing: 8,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var offset = 0; offset < columns; offset++)
                    Expanded(
                      child: start + offset < dishes.length
                          ? _FavouriteCard(
                              dish: dishes[start + offset],
                              onTap: () => choose(dishes[start + offset]),
                            )
                          : const SizedBox.shrink(),
                    ),
                ],
              ),
            ),
        ],
      );
    },
  );
}

class _FavouriteCard extends StatelessWidget {
  const _FavouriteCard({required this.dish, required this.onTap});
  final Json dish;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final photo = dishImagePath(dish);
    return CinemaGlass(
      radius: 12,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(7),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DishHero(
              dish: dish,
              origin: photo == null ? null : 'home',
              child: Stack(
                alignment: Alignment.bottomRight,
                children: [
                  MenuPhoto(path: photo, height: 66, thumbnail: true),
                  if (photo != null && dish['photoIllustrative'] == true)
                    const _IllustrationLabel(compact: true),
                ],
              ),
            ),
            const SizedBox(height: 5),
            Text(
              dish['name'],
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const Spacer(),
            const SizedBox(height: 3),
            MenuShowcasePrice(dish: dish),
          ],
        ),
      ),
    );
  }
}

class _IllustrationLabel extends StatelessWidget {
  const _IllustrationLabel({this.compact = false});
  final bool compact;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: houseIvory,
      borderRadius: BorderRadius.circular(5),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Text(
        compact ? 'Illustrative' : 'Illustrative photo',
        semanticsLabel: 'Illustrative photo',
        style: TextStyle(color: houseInk, fontSize: compact ? 9 : 11),
      ),
    ),
  );
}
