import 'dart:async';

import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/src/data/home_content.dart';
import 'package:feature_orders/src/data/order_providers.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:feature_orders/src/presentation/order_routes.dart';
import 'package:feature_orders/src/presentation/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

FaIconData _kindIcon(StoreKind kind) => kind == StoreKind.pasalubong
    ? FontAwesomeIcons.gift
    : FontAwesomeIcons.utensils;

/// Live stores of one kind, in the approved teal design: green header with
/// search and cart, category chips, and a 2-column store grid.
/// Used as a tab body or inside [StoreListScreen].
class StoreList extends ConsumerStatefulWidget {
  const StoreList({required this.kind, super.key});

  final StoreKind kind;

  @override
  ConsumerState<StoreList> createState() => _StoreListState();
}

class _StoreListState extends ConsumerState<StoreList> {
  String _query = '';
  int _cat = 0;

  bool get _pasa => widget.kind == StoreKind.pasalubong;

  Future<void> _reload() async {
    ref.invalidate(liveStoresProvider(widget.kind));
    await ref.read(nearbyStoresProvider(widget.kind).future);
  }

  @override
  Widget build(BuildContext context) {
    final stores = ref.watch(nearbyStoresProvider(widget.kind));
    final count = ref.watch(cartProvider.select((c) => c.count));
    return Column(
      children: [
        _Header(
          pasa: _pasa,
          cartCount: count,
          onQuery: (v) => setState(() => _query = v.trim().toLowerCase()),
        ),
        Expanded(
          child: stores.when(
            loading: () => const LoadingView(),
            error: (e, _) => ErrorView(
              message: failureText(e, 'Could not load stores.'),
              onRetry: _reload,
            ),
            data: _body,
          ),
        ),
      ],
    );
  }

  Widget _body(List<Store> all) {
    final dishes = ref.watch(dishSearchProvider(_query));
    final found = dishes.value ?? const <String, List<String>>{};
    final cats = [
      'All',
      ...{for (final s in all) ...s.categories},
    ];
    final cat = _cat < cats.length ? _cat : 0;
    final list = [
      for (final s in all)
        if ((cat == 0 || s.categories.contains(cats[cat])) &&
            (s.matches(_query) || found.containsKey(s.id)))
          s,
    ];
    return RefreshIndicator(
      onRefresh: _reload,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          if (dishes.hasError)
            _LoadProblem(
              key: const Key('dish-search-problem'),
              text: 'We could not search the menus. Store names still work.',
              onRetry: () => ref.invalidate(dishSearchProvider(_query)),
            ),
          if (cats.length > 1)
            ChipRow(
              cats,
              cat,
              (i) => setState(() => _cat = i),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            )
          else
            const SizedBox(height: BSpace.lg),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: BSpace.lg),
            child: list.isEmpty && dishes.isLoading
                ? const _Searching()
                : list.isEmpty
                ? _NoStores(
                    icon: _kindIcon(widget.kind),
                    title: all.isEmpty
                        ? (_pasa ? 'No shops yet' : 'No restaurants yet')
                        : (_pasa ? 'No shops found' : 'No restaurants found'),
                    message: all.isEmpty
                        ? 'Stores in your area will show here soon.'
                        : 'Try a different search or category',
                  )
                : LayoutBuilder(
                    builder: (context, box) {
                      final columns = box.maxWidth >= 720
                          ? 4
                          : box.maxWidth >= 520
                          ? 3
                          : 2;
                      return GridView.count(
                        crossAxisCount: columns,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                        childAspectRatio: 0.86,
                        padding: EdgeInsets.zero,
                        children: [
                          for (final s in list)
                            _StoreCard(
                              s,
                              icon: _kindIcon(widget.kind),
                              dishes: found[s.id],
                            ),
                        ],
                      );
                    },
                  ),
          ),
          const SizedBox(height: 110),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.pasa,
    required this.cartCount,
    required this.onQuery,
  });

  final bool pasa;
  final int cartCount;
  final ValueChanged<String> onQuery;

  @override
  Widget build(BuildContext context) {
    const none = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(12)),
      borderSide: BorderSide.none,
    );
    return Container(
      color: BColors.green,
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      pasa ? 'Pasalubong' : 'Food Delivery',
                      style: bText(
                        20,
                        weight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      pasa
                          ? 'Souvenirs and treats from Mindoro'
                          : 'Order from local restaurants',
                      style: bText(12, color: const Color(0xB3FFFFFF)),
                    ),
                  ],
                ),
              ),
              if (cartCount > 0)
                Semantics(
                  button: true,
                  label: 'Cart, $cartCount items',
                  child: Material(
                    color: BColors.orangeText,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      key: const Key('store-list-cart'),
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => unawaited(context.push(OrderPaths.checkout)),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        child: Row(
                          children: [
                            const FaIcon(
                              FontAwesomeIcons.bagShopping,
                              size: 13,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '$cartCount',
                              style: bText(
                                13,
                                weight: FontWeight.w800,
                                color: Colors.white,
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
          const SizedBox(height: 12),
          TextField(
            key: const Key('store-search'),
            onChanged: onQuery,
            style: bText(14, color: Colors.white),
            cursorColor: Colors.white,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: pasa
                  ? 'Search pasalubong shops...'
                  : 'Search restaurants...',
              hintStyle: bText(
                14,

                color: const Color(0x99FFFFFF),
              ),
              prefixIcon: const Padding(
                padding: EdgeInsets.all(12),
                child: FaIcon(
                  FontAwesomeIcons.magnifyingGlass,
                  size: 14,
                  color: Color(0x99FFFFFF),
                ),
              ),
              prefixIconConstraints: const BoxConstraints(minWidth: 36),
              filled: true,
              fillColor: const Color(0x26FFFFFF),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
              border: none,
              enabledBorder: none,
              focusedBorder: none,
            ),
          ),
        ],
      ),
    );
  }
}

class _Searching extends StatelessWidget {
  const _Searching();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: 60),
    child: Center(child: CircularProgressIndicator()),
  );
}

/// A part of the results did not load: say so, never hide it.
class _LoadProblem extends StatelessWidget {
  const _LoadProblem({required this.text, required this.onRetry, super.key});

  final String text;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
    child: Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: bText(
              12,
              weight: FontWeight.w700,
              color: BColors.orangeText,
              height: 1.4,
            ),
          ),
        ),
        TextButton(onPressed: onRetry, child: const Text('Try again')),
      ],
    ),
  );
}

class _NoStores extends StatelessWidget {
  const _NoStores({
    required this.icon,
    required this.title,
    required this.message,
  });

  final FaIconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 60),
    child: Column(
      children: [
        IconTile(
          icon,
          size: 72,
          iconSize: 28,
          radius: 20,
          color: BColors.green.withValues(alpha: 0.5),
        ),
        const SizedBox(height: 16),
        Text(title, style: bText(16, weight: FontWeight.w800)),
        const SizedBox(height: 2),
        Text(
          message,
          textAlign: TextAlign.center,
          style: bText(13, color: BColors.s500),
        ),
      ],
    ),
  );
}

class _StoreCard extends StatelessWidget {
  const _StoreCard(this.store, {required this.icon, this.dishes});

  final Store store;

  /// Menu items found by the search. Shown in place of the street.
  final List<String>? dishes;
  final FaIconData icon;

  @override
  Widget build(BuildContext context) {
    final open = store.acceptingOrders;
    final photo = store.coverUrl ?? store.logoUrl;
    final placeholder = Center(
      child: FaIcon(
        icon,
        size: 32,
        color: BColors.green.withValues(alpha: 0.38),
      ),
    );
    final rating = store.ratingAvg;
    final found = dishes;
    return Material(
      type: MaterialType.transparency,
      child: Ink(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0F000000),
              blurRadius: 8,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => unawaited(context.push(OrderPaths.store(store.id))),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(16),
                ),
                child: Container(
                  height: 110,
                  color: BColors.green.withValues(alpha: 0.13),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: photo == null
                            ? placeholder
                            : Image.network(
                                photo,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => placeholder,
                              ),
                      ),
                      Positioned(
                        top: 8,
                        right: 8,
                        child: Tag(
                          open ? 'OPEN' : 'CLOSED',
                          background: open ? BColors.okBg : BColors.s100,
                          foreground: open ? BColors.okText : BColors.s500,
                          size: 10,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      store.name,
                      style: bText(13, weight: FontWeight.w800),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      store.categories.isEmpty
                          ? (rating == null
                                ? '${store.prepMinutes} min'
                                : '★ ${rating.toStringAsFixed(1)} · '
                                      '${store.prepMinutes} min')
                          : store.categories.join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: bText(11, color: BColors.s500),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        FaIcon(
                          found == null
                              ? FontAwesomeIcons.locationDot
                              : FontAwesomeIcons.magnifyingGlass,
                          size: 10,
                          color: found == null ? BColors.s400 : BColors.green,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            found == null
                                ? store.street
                                : 'Has ${found.join(', ')}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: found == null
                                ? bText(11, color: BColors.s400)
                                : bText(
                                    11,
                                    weight: FontWeight.w700,
                                    color: BColors.greenDark,
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class StoreListScreen extends StatelessWidget {
  const StoreListScreen({required this.kind, super.key});

  final StoreKind kind;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      backgroundColor: BColors.green,
      foregroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    body: StoreList(kind: kind),
  );
}

/// One search for food and pasalubong (BUG-004). Results stay grouped by
/// service, so a pasalubong shop never opens as Food Delivery.
class StoreSearchScreen extends ConsumerStatefulWidget {
  const StoreSearchScreen({this.initial = '', super.key});

  final String initial;

  @override
  ConsumerState<StoreSearchScreen> createState() => _StoreSearchScreenState();
}

class _StoreSearchScreenState extends ConsumerState<StoreSearchScreen> {
  late final _text = TextEditingController(text: widget.initial);
  int _filter = 0; // 0 all, 1 food, 2 pasalubong

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    ref
      ..invalidate(liveStoresProvider(StoreKind.restaurant))
      ..invalidate(liveStoresProvider(StoreKind.pasalubong));
    await Future.wait([
      ref.read(liveStoresProvider(StoreKind.restaurant).future),
      ref.read(liveStoresProvider(StoreKind.pasalubong).future),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final food = ref.watch(liveStoresProvider(StoreKind.restaurant));
    final pasa = ref.watch(liveStoresProvider(StoreKind.pasalubong));
    final q = _text.text;
    final dishes = ref.watch(dishSearchProvider(q.trim().toLowerCase()));
    final found = dishes.value ?? const <String, List<String>>{};
    bool hit(Store s) => s.matches(q) || found.containsKey(s.id);
    Widget body;
    if (food.hasError && pasa.hasError) {
      body = ErrorView(
        message: failureText(food.error!, 'Could not load stores.'),
        onRetry: _reload,
      );
    } else if (!food.hasValue && !pasa.hasValue) {
      body = const LoadingView();
    } else {
      final sections = <(String, FaIconData, StoreKind, List<Store>)>[
        if (_filter != 2)
          (
            'Food Delivery',
            FontAwesomeIcons.utensils,
            StoreKind.restaurant,
            [...?food.value?.where(hit)],
          ),
        if (_filter != 1)
          (
            'Pasalubong',
            FontAwesomeIcons.gift,
            StoreKind.pasalubong,
            [...?pasa.value?.where(hit)],
          ),
      ];
      final total = sections.fold<int>(0, (n, s) => n + s.$4.length);
      // One service can fail or be slow while the other one shows.
      final failed = [
        if (_filter != 2 && food.hasError) 'Food',
        if (_filter != 1 && pasa.hasError) 'Pasalubong',
      ];
      final waiting =
          dishes.isLoading ||
          (_filter != 2 && food.isLoading) ||
          (_filter != 1 && pasa.isLoading);
      body = RefreshIndicator(
        onRefresh: _reload,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
          children: [
            for (final name in failed)
              _LoadProblem(
                key: Key('search-problem-$name'),
                text: '$name stores did not load.',
                onRetry: () => unawaited(_reload().catchError((Object _) {})),
              ),
            if (dishes.hasError)
              _LoadProblem(
                key: const Key('dish-search-problem'),
                text: 'We could not search the menus. Store names still work.',
                onRetry: () => ref.invalidate(
                  dishSearchProvider(q.trim().toLowerCase()),
                ),
              ),
            if (total == 0 && waiting)
              const _Searching()
            else if (total == 0 && failed.isEmpty)
              _NoStores(
                icon: FontAwesomeIcons.magnifyingGlass,
                title: q.trim().isEmpty ? 'No stores yet' : 'Nothing found',
                message: q.trim().isEmpty
                    ? 'Stores in your area will show here soon.'
                    : 'Try another name, food or category.',
              ),
            for (final (title, icon, kind, list) in sections)
              if (list.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 12, bottom: 8),
                  child: Row(
                    children: [
                      FaIcon(icon, size: 13, color: BColors.green),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '$title (${list.length})',
                          style: bText(14, weight: FontWeight.w800),
                        ),
                      ),
                      TextButton(
                        key: Key('search-see-all-${kind.name}'),
                        onPressed: () => unawaited(
                          context.push(
                            kind == StoreKind.pasalubong
                                ? OrderPaths.pasalubong
                                : OrderPaths.food,
                          ),
                        ),
                        child: const Text('See all'),
                      ),
                    ],
                  ),
                ),
                LayoutBuilder(
                  builder: (context, box) => GridView.count(
                    crossAxisCount: box.maxWidth >= 720
                        ? 4
                        : box.maxWidth >= 520
                        ? 3
                        : 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    childAspectRatio: 0.86,
                    padding: EdgeInsets.zero,
                    children: [
                      for (final s in list)
                        _StoreCard(s, icon: icon, dishes: found[s.id]),
                    ],
                  ),
                ),
              ],
          ],
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          key: const Key('store-search-field'),
          controller: _text,
          autofocus: true,
          textInputAction: TextInputAction.search,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: 'Search food and pasalubong…',
            isDense: true,
            prefixIcon: const Padding(
              padding: EdgeInsets.only(left: 12, right: 8),
              child: FaIcon(
                FontAwesomeIcons.magnifyingGlass,
                size: 14,
                color: BColors.s400,
              ),
            ),
            prefixIconConstraints: const BoxConstraints(minWidth: 34),
            suffixIcon: q.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear',
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () => setState(_text.clear),
                  ),
          ),
        ),
        actions: const [SizedBox(width: 12)],
      ),
      body: Column(
        children: [
          ChipRow(
            const ['All', 'Food', 'Pasalubong'],
            _filter,
            (i) => setState(() => _filter = i),
          ),
          Expanded(child: body),
        ],
      ),
    );
  }
}
