import 'dart:async';

import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/src/data/order_providers.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:feature_orders/src/presentation/order_routes.dart';
import 'package:feature_orders/src/presentation/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class StoreScreen extends ConsumerWidget {
  const StoreScreen({required this.storeId, super.key});

  final String storeId;

  Future<void> _add(
    BuildContext context,
    WidgetRef ref,
    Store store,
    MenuItem item,
  ) async {
    final cart = ref.read(cartProvider.notifier);
    if (cart.add(store, item)) return;
    final other = ref.read(cartProvider).store?.name ?? 'another store';
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Start a new cart?'),
        content: Text(
          'Your cart has items from $other. One order can have items '
          'from one store only.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep my cart'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('New cart'),
          ),
        ],
      ),
    );
    if (ok ?? false) cart.startWith(store, item);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(storeProvider(storeId));
    final menu = ref.watch(menuProvider(storeId));
    final cart = ref.watch(cartProvider);
    final cartHere = cart.store?.id == storeId && !cart.isEmpty;

    return Scaffold(
      backgroundColor: BColors.s50,
      bottomNavigationBar: cartHere
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: _ViewCartBar(cart: cart),
              ),
            )
          : null,
      body: switch ((store, menu)) {
        (AsyncError(:final error), _) ||
        (_, AsyncError(:final error)) => SafeArea(
          child: Column(
            children: [
              const Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: EdgeInsets.all(BSpace.lg),
                  child: _Back(),
                ),
              ),
              Expanded(
                child: ErrorView(
                  message: failureText(error, 'Could not load the store.'),
                  onRetry: () async {
                    ref
                      ..invalidate(storeProvider(storeId))
                      ..invalidate(menuProvider(storeId));
                  },
                ),
              ),
            ],
          ),
        ),
        (AsyncData(value: final s), AsyncData(value: final m)) => _Menu(
          store: s,
          menu: m,
          cartCount: cart.count,
          onAdd: (i) => _add(context, ref, s, i),
        ),
        _ => const LoadingView(),
      },
    );
  }
}

class _Back extends StatelessWidget {
  const _Back({this.dark = false});

  final bool dark;

  @override
  Widget build(BuildContext context) => BackSquare(
    dark: dark,
    onTap: () => context.canPop() ? context.pop() : context.go('/'),
  );
}

class _ViewCartBar extends StatelessWidget {
  const _ViewCartBar({required this.cart});

  final Cart cart;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'View cart, ${cart.count} items, ${cart.itemsTotal.format()}',
    child: Material(
      color: BColors.green,
      borderRadius: BorderRadius.circular(14),
      elevation: 6,
      shadowColor: BColors.green.withValues(alpha: 0.35),
      child: InkWell(
        key: const Key('view-cart'),
        borderRadius: BorderRadius.circular(14),
        onTap: () => unawaited(context.push(OrderPaths.checkout)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0x33FFFFFF),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${cart.count}',
                  style: bText(
                    13,
                    weight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  'View Cart',
                  textAlign: TextAlign.center,
                  style: bText(
                    15,
                    weight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              Text(
                cart.itemsTotal.format(),
                style: bText(15, weight: FontWeight.w800, color: Colors.white),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Menu extends ConsumerStatefulWidget {
  const _Menu({
    required this.store,
    required this.menu,
    required this.cartCount,
    required this.onAdd,
  });

  final Store store;
  final Menu menu;
  final int cartCount;
  final Future<void> Function(MenuItem) onAdd;

  @override
  ConsumerState<_Menu> createState() => _MenuState();
}

class _MenuState extends ConsumerState<_Menu> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final cart = ref.watch(cartProvider);
    final sections = widget.menu.sections;
    final tab = _tab < sections.length ? _tab : 0;
    final deposit = store.depositThreshold;
    final open = store.acceptingOrders;
    final rating = store.ratingAvg;
    final pasa = store.kind == StoreKind.pasalubong;
    final icon = pasa ? FontAwesomeIcons.gift : FontAwesomeIcons.utensils;
    final placeholder = Center(
      child: FaIcon(
        icon,
        size: 48,
        color: BColors.green.withValues(alpha: 0.38),
      ),
    );
    final subtitle = [
      ...store.categories,
      store.street,
    ].join('  •  ');

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        SizedBox(
          height: 200,
          child: ColoredBox(
            color: BColors.green.withValues(alpha: 0.13),
            child: Stack(
              children: [
                Positioned.fill(
                  child: store.coverUrl == null
                      ? placeholder
                      : Image.network(
                          store.coverUrl!,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => placeholder,
                        ),
                ),
                const Positioned(
                  top: 16,
                  left: 16,
                  child: SafeArea(child: _Back(dark: true)),
                ),
              ],
            ),
          ),
        ),
        ColoredBox(
          color: Colors.white,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  store.name,
                  style: bText(18, weight: FontWeight.w900),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: bText(12, color: BColors.s500),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Tag(
                      open ? 'OPEN' : 'CLOSED',
                      background: open ? BColors.okBg : BColors.s100,
                      foreground: open ? BColors.okText : BColors.s500,
                      size: 10,
                    ),
                  ],
                ),
                if (store.description != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    store.description!,
                    style: bText(13, color: BColors.s600, height: 1.4),
                  ),
                ],
                const SizedBox(height: 10),
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (rating != null)
                      _Fact(
                        FontAwesomeIcons.solidStar,
                        '${rating.toStringAsFixed(1)} '
                        '(${store.ratingCount} reviews)',
                        color: BColors.orange,
                      ),
                    _Fact(
                      FontAwesomeIcons.clock,
                      'About ${store.prepMinutes} min to prepare',
                    ),
                    const _Fact(
                      FontAwesomeIcons.motorcycle,
                      'Fee from the cheapest road route',
                    ),
                  ],
                ),
                if (!open) ...[
                  const SizedBox(height: 10),
                  Text(
                    'This store is not taking orders right now.',
                    style: bText(
                      12,
                      weight: FontWeight.w700,
                      color: BColors.danger,
                    ),
                  ),
                ],
                if (deposit != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Orders of ${deposit.format()} or more need a deposit '
                    'paid to the store first.',
                    style: bText(12, color: BColors.orangeText),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (sections.isEmpty)
          Padding(
            padding: const EdgeInsets.all(BSpace.xl),
            child: Text(
              'No menu items yet.',
              textAlign: TextAlign.center,
              style: bText(13, color: BColors.s500),
            ),
          )
        else ...[
          if (sections.length > 1)
            ColoredBox(
              color: Colors.white,
              child: UnderTabs(
                [for (final (title, _) in sections) title],
                tab,
                (i) => setState(() => _tab = i),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
            child: Eyebrow(sections[tab].$1),
          ),
          for (final item in sections[tab].$2)
            _ItemRow(
              item: item,
              qty: cart.store?.id == store.id ? cart.qtyOf(item.id) : 0,
              canOrder: open,
              onAdd: () => widget.onAdd(item),
              onRemove: () => ref.read(cartProvider.notifier).remove(item.id),
            ),
        ],
        const SizedBox(height: 30),
      ],
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.icon, this.text, {this.color = BColors.green});

  final FaIconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      FaIcon(icon, size: 11, color: color),
      const SizedBox(width: 5),
      Text(text, style: bText(12, color: BColors.s600)),
    ],
  );
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({
    required this.item,
    required this.qty,
    required this.canOrder,
    required this.onAdd,
    required this.onRemove,
  });

  final MenuItem item;
  final int qty;
  final bool canOrder;
  final Future<void> Function() onAdd;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final available = item.isAvailable;
    return Opacity(
      opacity: available ? 1 : 0.5,
      child: Container(
        margin: const EdgeInsets.only(bottom: 1),
        color: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            if (item.photoUrl != null) ...[
              Photo(item.photoUrl, size: 72),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.name, style: bText(14, weight: FontWeight.w800)),
                  if (item.description != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      item.description!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: bText(12, color: BColors.s500),
                    ),
                  ],
                  const SizedBox(height: 6),
                  Text(
                    item.price.format(),
                    style: bText(
                      14,
                      weight: FontWeight.w800,
                      color: BColors.green,
                    ),
                  ),
                ],
              ),
            ),
            if (!available)
              Text(
                'Unavailable',
                style: bText(11, weight: FontWeight.w700, color: BColors.s400),
              )
            else if (canOrder) ...[
              if (qty > 0) ...[
                _QtyButton(
                  FontAwesomeIcons.minus,
                  label: 'Remove one ${item.name}',
                  filled: false,
                  onTap: onRemove,
                ),
                SizedBox(
                  width: 28,
                  child: Text(
                    '$qty',
                    textAlign: TextAlign.center,
                    style: bText(14, weight: FontWeight.w800),
                  ),
                ),
              ],
              _QtyButton(
                FontAwesomeIcons.plus,
                label: 'Add ${item.name}',
                filled: true,
                onTap: () => unawaited(onAdd()),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 28 px square, with a 44 px tap area.
class _QtyButton extends StatelessWidget {
  const _QtyButton(
    this.icon, {
    required this.label,
    required this.filled,
    required this.onTap,
  });

  final FaIconData icon;
  final String label;
  final bool filled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: InkResponse(
      onTap: onTap,
      radius: 22,
      child: SizedBox.square(
        dimension: 44,
        child: Center(
          child: Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: filled ? BColors.green : Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: BColors.green, width: 1.5),
            ),
            child: FaIcon(
              icon,
              size: 11,
              color: filled ? Colors.white : BColors.green,
            ),
          ),
        ),
      ),
    ),
  );
}
