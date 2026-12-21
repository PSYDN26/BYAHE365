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
      appBar: AppBar(title: Text(store.value?.name ?? 'Store')),
      bottomNavigationBar: cartHere
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(BSpace.lg),
                child: FilledButton(
                  key: const Key('view-cart'),
                  onPressed: () => unawaited(context.push(OrderPaths.checkout)),
                  child: Text(
                    'View cart  •  ${cart.count}  •  ${cart.itemsTotal.format()}',
                  ),
                ),
              ),
            )
          : null,
      body: switch ((store, menu)) {
        (AsyncError(:final error), _) ||
        (_, AsyncError(:final error)) => ErrorView(
          message: failureText(error, 'Could not load the store.'),
          onRetry: () async {
            ref
              ..invalidate(storeProvider(storeId))
              ..invalidate(menuProvider(storeId));
          },
        ),
        (AsyncData(value: final s), AsyncData(value: final m)) => _Menu(
          store: s,
          menu: m,
          onAdd: (i) => _add(context, ref, s, i),
        ),
        _ => const LoadingView(),
      },
    );
  }
}

class _Menu extends ConsumerWidget {
  const _Menu({required this.store, required this.menu, required this.onAdd});

  final Store store;
  final Menu menu;
  final Future<void> Function(MenuItem) onAdd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartProvider);
    final sections = menu.sections;
    final deposit = store.depositThreshold;
    return ListView(
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        if (store.coverUrl != null)
          AspectRatio(
            aspectRatio: 16 / 7,
            child: Image.network(store.coverUrl!, fit: BoxFit.cover),
          ),
        Padding(
          padding: const EdgeInsets.all(BSpace.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                store.name,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (store.description != null) ...[
                const SizedBox(height: BSpace.xs),
                Text(store.description!),
              ],
              const SizedBox(height: BSpace.xs),
              Text(
                '${store.street}  •  about ${store.prepMinutes} min to prepare',
                style: const TextStyle(color: BColors.muted),
              ),
              if (!store.acceptingOrders) ...[
                const SizedBox(height: BSpace.sm),
                const Text(
                  'This store is not taking orders right now.',
                  style: TextStyle(
                    color: BColors.danger,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
              if (deposit != null) ...[
                const SizedBox(height: BSpace.sm),
                Text(
                  'Orders of ${deposit.format()} or more need a deposit '
                  'paid to the store first.',
                  style: const TextStyle(color: BColors.orangeText),
                ),
              ],
            ],
          ),
        ),
        if (sections.isEmpty)
          const Padding(
            padding: EdgeInsets.all(BSpace.xl),
            child: Text('No menu items yet.', textAlign: TextAlign.center),
          ),
        for (final (title, items) in sections) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
            ),
          ),
          for (final item in items)
            ListTile(
              leading: Photo(item.photoUrl, size: 56),
              title: Text(
                item.name,
                style: TextStyle(
                  color: item.isAvailable ? null : BColors.s400,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                item.isAvailable
                    ? [
                        item.price.format(),
                        if (item.description != null) item.description!,
                      ].join('  •  ')
                    : 'Not available',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: !item.isAvailable || !store.acceptingOrders
                  ? null
                  : _QtyControl(
                      qty: cart.qtyOf(item.id),
                      onAdd: () => onAdd(item),
                      onRemove: () =>
                          ref.read(cartProvider.notifier).remove(item.id),
                    ),
            ),
        ],
      ],
    );
  }
}

class _QtyControl extends StatelessWidget {
  const _QtyControl({
    required this.qty,
    required this.onAdd,
    required this.onRemove,
  });

  final int qty;
  final Future<void> Function() onAdd;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (qty > 0) ...[
        IconButton(
          tooltip: 'Remove one',
          onPressed: onRemove,
          icon: const Icon(Icons.remove_circle_outline_rounded),
        ),
        Text('$qty', style: const TextStyle(fontWeight: FontWeight.w800)),
      ],
      IconButton(
        tooltip: 'Add',
        color: BColors.orange,
        onPressed: () => unawaited(onAdd()),
        icon: const Icon(Icons.add_circle_rounded),
      ),
    ],
  );
}
