part of 'main.dart';

class _FavouriteDish extends StatefulWidget {
  final RestaurantApi api;
  final Json product;
  const _FavouriteDish({required this.api, required this.product});
  @override
  State<_FavouriteDish> createState() => _FavouriteDishState();
}

class _FavouriteDishState extends State<_FavouriteDish> {
  bool? saved;
  String get id => widget.product['id'].toString();
  @override
  void initState() {
    super.initState();
    _local(widget.api, 'favourites')
        .then((m) {
          if (mounted) setState(() => saved = m.containsKey(id));
        })
        .catchError((Object _) {});
  }

  @override
  Widget build(BuildContext c) => TextButton.icon(
    icon: Icon(saved == true ? Icons.favorite : Icons.favorite_border),
    label: Text(
      saved == true ? 'Remove from favourites' : 'Save favourite dish',
    ),
    onPressed: saved == null
        ? null
        : () async {
            final before = saved!;
            setState(() => saved = null);
            try {
              final map = await _local(widget.api, 'favourites');
              if (before) {
                map.remove(id);
              } else {
                map[id] = true;
              }
              await widget.api.storage.write(
                key: 'favourites',
                value: jsonEncode(map),
              );
              if (mounted) setState(() => saved = !before);
            } catch (e) {
              if (mounted) {
                setState(() => saved = before);
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(SnackBar(content: Text(cleanError(e))));
              }
            }
          },
  );
}
