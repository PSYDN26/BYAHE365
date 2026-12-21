import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/src/data/order_providers.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:feature_orders/src/presentation/customer/cod_gate.dart';
import 'package:feature_orders/src/presentation/order_routes.dart';
import 'package:feature_orders/src/presentation/widgets.dart';
import 'package:feature_profile/feature_profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Cart, address, server fee quote and "Place order" (cash only).
class CheckoutScreen extends ConsumerStatefulWidget {
  const CheckoutScreen({super.key});

  @override
  ConsumerState<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends ConsumerState<CheckoutScreen> {
  final _note = TextEditingController();
  SavedAddress? _address;
  FeeQuote? _quote;
  Object? _quoteError;
  bool _quoting = false;
  IfMissing _ifMissing = IfMissing.remove;

  /// One key per "place this order" intent. A retry after a network error
  /// reuses it, so the server never makes two orders. A new quote = new key.
  IdempotencyKey _key = IdempotencyKey.generate();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _getQuote(Store store, SavedAddress a) async {
    if (!a.hasPin) return;
    setState(() {
      _quoting = true;
      _quoteError = null;
      _quote = null;
    });
    try {
      final q = await ref
          .read(quoteRepositoryProvider)
          .create(
            service: store.kind.service,
            pickup: (lat: store.lat, lng: store.lng),
            dropoff: (lat: a.lat!, lng: a.lng!),
          );
      if (!mounted) return;
      setState(() {
        _quote = q;
        _key = IdempotencyKey.generate();
      });
    } on Object catch (e) {
      if (mounted) setState(() => _quoteError = e);
    } finally {
      if (mounted) setState(() => _quoting = false);
    }
  }

  Future<void> _place(Store store, Cart cart) async {
    final quote = _quote;
    final address = _address;
    if (quote == null || address == null) return;
    if (quote.isExpired(DateTime.now())) {
      await _getQuote(store, address);
      if (mounted) {
        showFailure(
          context,
          const RejectedFailure('The delivery fee was updated. Please check.'),
        );
      }
      return;
    }
    try {
      final placed = await ref
          .read(orderRepositoryProvider)
          .placeStoreOrder(
            key: _key,
            storeId: store.id,
            quoteId: quote.id,
            addressId: address.id,
            items: [
              for (final l in cart.lines) (menuItemId: l.item.id, qty: l.qty),
            ],
            ifMissing: _ifMissing,
            note: _note.text,
          );
      ref.read(cartProvider.notifier).clear();
      if (mounted) context.go(OrderPaths.order(placed.orderId));
    } on RejectedFailure catch (e) {
      if (!mounted) return;
      showFailure(context, e);
      if (e.code == 'quote_expired') await _getQuote(store, address);
      if (e.code == 'item_unavailable') {
        ref.invalidate(menuProvider(store.id));
        _key = IdempotencyKey.generate();
      }
    } on AppFailure catch (e) {
      // Network: keep the same key so "Try again" cannot double the order.
      if (mounted) showFailure(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(cartProvider);
    final store = cart.store;
    final addresses = ref.watch(myAddressesProvider);

    if (store == null || cart.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Cart')),
        body: const EmptyView(
          icon: Icons.shopping_bag_outlined,
          title: 'Your cart is empty',
          message: 'Add items from a store first.',
        ),
      );
    }

    // Pick the default address once the list loads, then quote.
    final list = addresses.value;
    if (_address == null && list != null && list.isNotEmpty) {
      final a = list.firstWhere((x) => x.isDefault, orElse: () => list.first);
      _address = a;
      scheduleMicrotask(() => _getQuote(store, a));
    }

    final quote = _quote;
    final deposit = store.depositFor(cart.itemsTotal);
    final fee = quote?.fee ?? Money.zero;
    final cashDue = cart.itemsTotal + fee - deposit;

    return Scaffold(
      appBar: AppBar(title: const Text('Checkout')),
      body: ListView(
        padding: const EdgeInsets.all(BSpace.lg),
        children: [
          Text(
            store.name,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
          ),
          const SizedBox(height: BSpace.sm),
          for (final l in cart.lines)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l.item.name),
              subtitle: Text(l.item.price.format()),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Remove one',
                    onPressed: () =>
                        ref.read(cartProvider.notifier).remove(l.item.id),
                    icon: const Icon(Icons.remove_circle_outline_rounded),
                  ),
                  Text('${l.qty}'),
                  IconButton(
                    tooltip: 'Add one',
                    onPressed: () =>
                        ref.read(cartProvider.notifier).add(store, l.item),
                    icon: const Icon(Icons.add_circle_outline_rounded),
                  ),
                ],
              ),
            ),
          const Divider(height: BSpace.xl),
          const Text(
            'Deliver to',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          addresses.when(
            loading: () => const LinearProgressIndicator(),
            error: (e, _) => Text(failureText(e, 'Could not load addresses.')),
            data: (items) => items.isEmpty
                ? TextButton.icon(
                    onPressed: () async {
                      await context.push(ProfilePaths.newAddress);
                      ref.invalidate(myAddressesProvider);
                    },
                    icon: const Icon(Icons.add_location_alt_rounded),
                    label: const Text('Add a delivery address'),
                  )
                : RadioGroup<String>(
                    groupValue: _address?.id,
                    onChanged: (id) {
                      final a = items.firstWhere((x) => x.id == id);
                      setState(() => _address = a);
                      unawaited(_getQuote(store, a));
                    },
                    child: Column(
                      children: [
                        for (final a in items)
                          RadioListTile<String>(
                            contentPadding: EdgeInsets.zero,
                            value: a.id,
                            title: Text(a.label.text),
                            subtitle: Text(
                              a.hasPin
                                  ? a.oneLine
                                  : '${a.oneLine}\nPin this address on the map first.',
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
          const Divider(height: BSpace.xl),
          const Text(
            'If an item is not available',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          RadioGroup<IfMissing>(
            groupValue: _ifMissing,
            onChanged: (v) => setState(() => _ifMissing = v!),
            child: const Column(
              children: [
                RadioListTile(
                  contentPadding: EdgeInsets.zero,
                  value: IfMissing.remove,
                  title: Text('Remove the item'),
                ),
                RadioListTile(
                  contentPadding: EdgeInsets.zero,
                  value: IfMissing.callMe,
                  title: Text('Call me'),
                ),
              ],
            ),
          ),
          TextField(
            controller: _note,
            maxLength: 300,
            decoration: const InputDecoration(
              labelText: 'Note to the store (optional)',
            ),
          ),
          const SizedBox(height: BSpace.md),
          MoneyRow('Items', cart.itemsTotal),
          if (_quoting)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: Text('Checking the delivery fee…'),
            )
          else if (_quoteError != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(
                failureText(_quoteError!, 'Could not get the delivery fee.'),
                style: const TextStyle(color: BColors.danger),
              ),
            )
          else if (quote != null)
            MoneyRow(
              'Delivery (${quote.km.toStringAsFixed(1)} km road route)',
              quote.fee,
            ),
          if (deposit.centavos > 0)
            MoneyRow('Deposit paid to the store first', Money.zero - deposit),
          MoneyRow('Cash to pay the rider', cashDue, bold: true),
          const SizedBox(height: BSpace.xs),
          const Text(
            'Cash only. The rider collects at your door.',
            style: TextStyle(color: BColors.muted),
          ),
          const SizedBox(height: BSpace.lg),
          CodGate(
            child: ActionButton(
              key: const Key('place-order'),
              label: 'Place order',
              variant: ActionButtonVariant.accent,
              onPressed: quote == null || _quoting
                  ? null
                  : () => _place(store, cart),
            ),
          ),
        ],
      ),
    );
  }
}
