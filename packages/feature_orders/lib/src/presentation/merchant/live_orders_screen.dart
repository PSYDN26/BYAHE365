import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_notify/byahe_notify.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/src/data/order_providers.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:feature_orders/src/presentation/customer/order_screen.dart';
import 'package:feature_orders/src/presentation/order_routes.dart';
import 'package:feature_orders/src/presentation/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Merchant live orders (POS layout on wide screens: list | workspace).
/// New orders blink until accepted (D26). No pop-ups.
class LiveOrdersView extends ConsumerStatefulWidget {
  const LiveOrdersView({super.key});

  @override
  ConsumerState<LiveOrdersView> createState() => _LiveOrdersViewState();
}

class _LiveOrdersViewState extends ConsumerState<LiveOrdersView> {
  String? _selected;

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(myStoreProvider);
    return store.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(
        message: failureText(e, 'Could not load your store.'),
        onRetry: () async => ref.invalidate(myStoreProvider),
      ),
      data: (s) {
        if (s == null) {
          return EmptyView(
            icon: Icons.storefront_rounded,
            title: 'Set up your store',
            message: 'Add your store name and location to start.',
            actionLabel: 'Set up store',
            onAction: () async {
              await context.push(OrderPaths.storeSetup);
              ref.invalidate(myStoreProvider);
            },
          );
        }
        if (s.status != StoreStatus.live) {
          return EmptyView(
            icon: Icons.hourglass_top_rounded,
            title: s.status == StoreStatus.paused
                ? 'Your store is paused'
                : 'Your store is under review',
            message: 'You can add your menu now. Orders start when the store is live.',
            actionLabel: 'Edit menu',
            onAction: () async => context.push(OrderPaths.menuEditor),
          );
        }
        return _Board(
          store: s,
          selected: _selected,
          onSelect: (id) => setState(() => _selected = id),
        );
      },
    );
  }
}

class _Board extends ConsumerWidget {
  const _Board({
    required this.store,
    required this.selected,
    required this.onSelect,
  });

  final Store store;
  final String? selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orders = ref.watch(storeOrdersProvider(store.id));
    // Loud alert when a new order arrives while the board is open.
    ref.listen(storeOrdersProvider(store.id), (prev, next) {
      Set<String> fresh(List<Order>? l) => {
        for (final o in l ?? const <Order>[])
          if (o.status == OrderStatus.placed ||
              o.status == OrderStatus.awaitingDeposit)
            o.id,
      };
      final before = fresh(prev?.value);
      if (prev?.value != null &&
          fresh(next.value).difference(before).isNotEmpty) {
        unawaited(playAlert());
      }
    });
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return orders.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(
        message: failureText(e, 'Could not load orders.'),
        onRetry: () async => ref.invalidate(storeOrdersProvider(store.id)),
      ),
      data: (list) {
        final listView = list.isEmpty
            ? const EmptyView(
                icon: Icons.receipt_long_rounded,
                title: 'No active orders',
                message: 'New orders show here and blink until you accept.',
              )
            : ListView.separated(
                padding: const EdgeInsets.all(BSpace.md),
                itemCount: list.length,
                separatorBuilder: (_, _) => const SizedBox(height: BSpace.sm),
                itemBuilder: (context, i) {
                  final o = list[i];
                  return _OrderTile(
                    order: o,
                    selected: o.id == selected,
                    onTap: () => wide
                        ? onSelect(o.id)
                        : unawaited(context.push(OrderPaths.order(o.id))),
                  );
                },
              );
        if (!wide) return listView;
        Order? current;
        for (final o in list) {
          if (o.id == selected) current = o;
        }
        return Row(
          children: [
            SizedBox(width: 360, child: listView),
            const VerticalDivider(width: 1),
            Expanded(
              child: current == null
                  ? const EmptyView(
                      icon: Icons.touch_app_rounded,
                      title: 'Pick an order',
                      message: 'Open an order from the list to work on it.',
                    )
                  : OrderDetail(
                      key: ValueKey(current.id),
                      order: current,
                      merchantTools: current.status == OrderStatus.placed
                          ? MissingItemsPicker(order: current)
                          : null,
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _OrderTile extends StatefulWidget {
  const _OrderTile({
    required this.order,
    required this.selected,
    required this.onTap,
  });

  final Order order;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_OrderTile> createState() => _OrderTileState();
}

class _OrderTileState extends State<_OrderTile>
    with SingleTickerProviderStateMixin {
  late final AnimationController _blink = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );

  bool get _isNew => widget.order.status == OrderStatus.placed;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(_OrderTile old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (_isNew && !_blink.isAnimating) {
      _blink.repeat(reverse: true);
    } else if (!_isNew && _blink.isAnimating) {
      _blink
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _blink.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    final age = DateTime.now().difference(o.placedAt).inMinutes;
    return AnimatedBuilder(
      animation: _blink,
      builder: (context, child) => Card(
        color: _isNew
            ? Color.lerp(BColors.cream, const Color(0xFFFFD9B8), _blink.value)
            : widget.selected
            ? BColors.mint
            : null,
        child: child,
      ),
      child: ListTile(
        onTap: widget.onTap,
        title: Text(
          '${o.code}  •  ${o.items.fold(0, (n, i) => n + i.qty)} items',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        subtitle: Text('$age min ago  •  ${o.itemsTotal.format()}'),
        trailing: StatusChip(o.status),
      ),
    );
  }
}

/// D24: before Accept, the merchant ticks items that are not available.
class MissingItemsPicker extends ConsumerStatefulWidget {
  const MissingItemsPicker({required this.order, super.key});

  final Order order;

  @override
  ConsumerState<MissingItemsPicker> createState() => _MissingItemsPickerState();
}

class _MissingItemsPickerState extends ConsumerState<MissingItemsPicker> {
  final _picked = <String>{};
  IdempotencyKey _key = IdempotencyKey.generate();

  Future<void> _save() async {
    try {
      final total = await ref
          .read(orderRepositoryProvider)
          .markItemsUnavailable(
            key: _key,
            orderId: widget.order.id,
            orderItemIds: _picked.toList(),
          );
      _key = IdempotencyKey.generate();
      if (!mounted) return;
      setState(_picked.clear);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Updated. New items total: ${total.format()}')),
      );
      ref.invalidate(orderProvider(widget.order.id));
    } on AppFailure catch (e) {
      if (mounted) showFailure(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.order.items.where((i) => i.isAvailable).toList();
    if (items.isEmpty) return const SizedBox.shrink();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(BSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Any item not available?',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            if (widget.order.ifMissing == IfMissing.callMe)
              const Text(
                'The customer asked you to call first.',
                style: TextStyle(color: BColors.orangeText),
              ),
            for (final i in items)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _picked.contains(i.id),
                title: Text('${i.qty}× ${i.name}'),
                onChanged: (v) => setState(
                  () => (v ?? false) ? _picked.add(i.id) : _picked.remove(i.id),
                ),
              ),
            ActionButton(
              label: 'Mark not available',
              variant: ActionButtonVariant.outline,
              onPressed: _picked.isEmpty ? null : _save,
            ),
          ],
        ),
      ),
    );
  }
}
