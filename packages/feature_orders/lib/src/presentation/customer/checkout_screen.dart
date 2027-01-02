import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/src/data/order_providers.dart';
import 'package:feature_orders/src/data/promotions.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:feature_orders/src/presentation/customer/cod_gate.dart';
import 'package:feature_orders/src/presentation/customer/promo_widgets.dart';
import 'package:feature_orders/src/presentation/order_routes.dart';
import 'package:feature_orders/src/presentation/service_status.dart';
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

  /// B365-073: the customer collects the order at the store.
  bool _pickup = false;

  /// B365-051: false = the rider pays the store in cash at pick-up.
  bool _customerPaysStore = false;

  /// Promotions (B365-050): the chosen voucher and the server's price.
  String? _voucherId;
  CartPrice? _price;
  String? _priceFor;
  bool _pricing = false;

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

  String _priceKey(Store store, Cart cart) => [
    store.id,
    _voucherId ?? '-',
    for (final l in cart.lines) '${l.item.id}x${l.qty}',
  ].join('|');

  /// Ask the server for the cart price with promotions. Never computed here.
  Future<void> _reprice(Store store, Cart cart) async {
    final key = _priceKey(store, cart);
    if (_priceFor == key) return;
    _priceFor = key;
    setState(() => _pricing = true);
    try {
      final p = await ref.read(promotionRepositoryProvider).priceCart(
        store.id,
        [
          for (final l in cart.lines) (menuItemId: l.item.id, qty: l.qty),
        ],
        voucherId: _voucherId,
      );
      if (mounted && _priceFor == key) setState(() => _price = p);
    } on AppFailure {
      // Fall back to menu prices; the order is priced by the server anyway.
      if (mounted && _priceFor == key) setState(() => _price = null);
    } finally {
      if (mounted && _priceFor == key) setState(() => _pricing = false);
    }
  }

  void _pickVoucher(String? id) {
    setState(() {
      _voucherId = id;
      _key = IdempotencyKey.generate();
    });
  }

  Future<void> _place(Store store, Cart cart) async {
    final quote = _quote;
    final address = _address;
    if (!_pickup && (quote == null || address == null)) return;
    if (!_pickup && quote!.isExpired(DateTime.now())) {
      await _getQuote(store, address!);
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
            pickup: _pickup,
            quoteId: _pickup ? null : quote!.id,
            addressId: _pickup ? null : address!.id,
            items: [
              for (final l in cart.lines) (menuItemId: l.item.id, qty: l.qty),
            ],
            ifMissing: _ifMissing,
            note: _note.text,
            voucherId: _price?.voucherApplied ?? false ? _voucherId : null,
            customerPaysStore: _customerPaysStore && !_pickup,
          );
      ref.read(cartProvider.notifier).clear();
      if (mounted) context.go(OrderPaths.order(placed.orderId));
    } on RejectedFailure catch (e) {
      if (!mounted) return;
      showFailure(context, e);
      // The fee or route changed on the server: get a fresh quote (new
      // key), so the next tap places the order with the new fee.
      if (e.code == 'quote_expired' || e.code == 'quote_mismatch') {
        if (!_pickup) await _getQuote(store, address!);
      }
      if (e.code?.startsWith('voucher_') ?? false) {
        // The voucher stopped applying (used, ran out, ended): drop it.
        ref.invalidate(myVouchersProvider(store.id));
        _pickVoucher(null);
      }
      if (e.code == 'item_unavailable') {
        ref.invalidate(menuProvider(store.id));
        _key = IdempotencyKey.generate();
      }
    } on AppFailure catch (e) {
      // Network: keep the same key so "Try again" cannot double the order.
      if (mounted) showFailure(context, e);
    }
  }

  Future<void> _addAddress() async {
    await context.push(ProfilePaths.newAddress);
    ref.invalidate(myAddressesProvider);
  }

  Future<void> _pickAddress(Store store, List<SavedAddress> items) async {
    final picked = await showModalBottomSheet<SavedAddress>(
      context: context,
      backgroundColor: Colors.white,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheet) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            Text('Delivery address', style: bText(16, weight: FontWeight.w900)),
            const SizedBox(height: 12),
            for (final a in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _AddressBox(
                  a,
                  selected: a.id == _address?.id,
                  onTap: () => Navigator.pop(sheet, a),
                ),
              ),
            TextButton.icon(
              onPressed: () {
                Navigator.pop(sheet);
                unawaited(_addAddress());
              },
              icon: const FaIcon(FontAwesomeIcons.plus, size: 12),
              label: const Text('Add a new address'),
            ),
          ],
        ),
      ),
    );
    if (picked == null || picked.id == _address?.id) return;
    setState(() => _address = picked);
    await _getQuote(store, picked);
  }

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(cartProvider);
    final store = cart.store;
    final addresses = ref.watch(myAddressesProvider);

    if (store == null || cart.isEmpty) {
      return Scaffold(
        backgroundColor: BColors.s50,
        body: SafeArea(
          child: Column(
            children: [
              const PageHead('Your Order'),
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconTile(
                        FontAwesomeIcons.bagShopping,
                        size: 72,
                        iconSize: 28,
                        radius: 20,
                        color: BColors.green.withValues(alpha: 0.5),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Your cart is empty',
                        style: bText(16, weight: FontWeight.w800),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: 200,
                        child: ActionButton(
                          label: 'Browse Food',
                          onPressed: () async => context.go(OrderPaths.food),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Pick the default address once the list loads, then quote.
    final list = addresses.value;
    if (!_pickup && _address == null && list != null && list.isNotEmpty) {
      final a = list.firstWhere((x) => x.isDefault, orElse: () => list.first);
      _address = a;
      scheduleMicrotask(() => _getQuote(store, a));
    }

    if (_priceFor != _priceKey(store, cart)) {
      scheduleMicrotask(() => _reprice(store, cart));
    }
    final quote = _quote;
    final price = _price;
    final itemsTotal = price?.itemsTotal ?? cart.itemsTotal;
    final pickupFees = _pickup ? ref.watch(pickupFeesProvider) : null;
    final paysDirect = _customerPaysStore && !_pickup;
    final deposit = paysDirect ? itemsTotal : store.depositFor(itemsTotal);
    final flat = pickupFees?.value;
    final fee = _pickup
        ? (flat == null ? Money.zero : flat.booking + flat.convenience)
        : quote?.total ?? Money.zero;
    final feeKnown = _pickup ? flat != null : quote != null;
    final total = itemsTotal + fee;
    final cashDue = total - deposit;
    final address = _address;

    return Scaffold(
      backgroundColor: BColors.s50,
      body: SafeArea(
        child: Column(
          children: [
            PageHead('Your Order', subtitle: store.name),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  if (!_pickup)
                    ServiceStatusNote(
                      service: store.kind == StoreKind.pasalubong
                          ? ServiceKind.pasalubong
                          : ServiceKind.food,
                      lat: store.lat,
                      lng: store.lng,
                    ),
                  SectionCard(
                    title: 'How do you want to get it?',
                    icon: FontAwesomeIcons.bagShopping,
                    child: Column(
                      children: [
                        for (final (v, title, sub) in [
                          (
                            false,
                            'Delivery',
                            'A rider brings it to your address.',
                          ),
                          (
                            true,
                            'Pick-up',
                            'You collect it at ${store.name}. No rider and no '
                                'delivery fee.',
                          ),
                        ])
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: ChoiceBox(
                              key: Key(v ? 'get-pickup' : 'get-delivery'),
                              selected: _pickup == v,
                              title: title,
                              subtitle: sub,
                              onTap: () => setState(() {
                                _pickup = v;
                                _key = IdempotencyKey.generate();
                              }),
                            ),
                          ),
                      ],
                    ),
                  ),
                  SectionCard(
                    title: 'Items',
                    child: Column(
                      children: [
                        for (final l in cart.lines)
                          _ItemLine(
                            line: l,
                            onAdd: () => ref
                                .read(cartProvider.notifier)
                                .add(store, l.item),
                            onRemove: () => ref
                                .read(cartProvider.notifier)
                                .remove(l.item.id),
                          ),
                      ],
                    ),
                  ),
                  SectionCard(
                    title: 'Voucher',
                    icon: FontAwesomeIcons.ticket,
                    child: CheckoutVoucherPicker(
                      storeId: store.id,
                      selectedId: _voucherId,
                      onSelect: _pickVoucher,
                      refusal: price?.voucherMessage,
                      applied: price?.voucherApplied ?? false,
                    ),
                  ),
                  if (_pickup)
                    SectionCard(
                      title: 'Collect at',
                      icon: FontAwesomeIcons.store,
                      child: Text(
                        '${store.name}\n${store.street}\n'
                        'We tell you when it is ready. Show your order number '
                        'at the counter.',
                        style: bText(13, color: BColors.s700, height: 1.5),
                      ),
                    )
                  else
                    SectionCard(
                      title: 'Delivery Address',
                      icon: FontAwesomeIcons.locationDot,
                      child: addresses.when(
                        loading: () => const LinearProgressIndicator(),
                        error: (e, _) => ErrorView(
                          message: failureText(e, 'Could not load addresses.'),
                          onRetry: () async =>
                              ref.invalidate(myAddressesProvider),
                        ),
                        data: (items) => items.isEmpty || address == null
                            ? ChoiceBox(
                                key: const Key('checkout-add-address'),
                                selected: false,
                                title: 'Add a delivery address',
                                subtitle: 'Pin it on the map for the road fee.',
                                leading: const FaIcon(
                                  FontAwesomeIcons.plus,
                                  size: 13,
                                  color: BColors.green,
                                ),
                                onTap: () => unawaited(_addAddress()),
                              )
                            : _AddressBox(
                                address,
                                selected: true,
                                onChange: () =>
                                    unawaited(_pickAddress(store, items)),
                              ),
                      ),
                    ),
                  SectionCard(
                    title: 'Special Instructions',
                    child: TextField(
                      controller: _note,
                      maxLength: 300,
                      minLines: 2,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        hintText: 'Any special requests for your order...',
                      ),
                    ),
                  ),
                  SectionCard(
                    title: 'If an item is not available',
                    icon: FontAwesomeIcons.circleQuestion,
                    child: Column(
                      children: [
                        for (final (v, title, sub) in const [
                          (
                            IfMissing.remove,
                            'Alert me in the app',
                            'You can replace it one time. With no answer, it '
                                'is removed and the total goes down.',
                          ),
                          (
                            IfMissing.callMe,
                            'Call me',
                            'The store calls you first. You then replace it '
                                'one time in the app.',
                          ),
                        ])
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: ChoiceBox(
                              selected: _ifMissing == v,
                              title: title,
                              subtitle: sub,
                              onTap: () => setState(() => _ifMissing = v),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (!_pickup)
                    SectionCard(
                      title: 'Paying the store',
                      icon: FontAwesomeIcons.store,
                      child: Column(
                        children: [
                          for (final (v, title, sub) in [
                            (
                              false,
                              'The rider pays the store',
                              'The rider pays ${store.name} in cash at pick-up. '
                                  'You pay the rider everything at your door.',
                            ),
                            (
                              true,
                              'I pay the store directly',
                              'Pay ${store.name} the items total yourself, for '
                                  'example by GCash, then add proof in the chat. '
                                  'You pay the rider only the fees.',
                            ),
                          ])
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: ChoiceBox(
                                key: Key(
                                  'pay-store-${v ? 'customer' : 'rider'}',
                                ),
                                selected: _customerPaysStore == v,
                                title: title,
                                subtitle: sub,
                                onTap: () => setState(() {
                                  _customerPaysStore = v;
                                  _key = IdempotencyKey.generate();
                                }),
                              ),
                            ),
                        ],
                      ),
                    ),
                  if (deposit.centavos > 0)
                    _DepositNote(
                      store: store,
                      deposit: deposit,
                      cashDue: cashDue,
                      full: paysDirect,
                      pickup: _pickup,
                    ),
                  SectionCard(
                    title: 'Order Summary',
                    child: Column(
                      children: [
                        KeyValueRow(
                          'Subtotal',
                          (price?.listTotal ?? cart.itemsTotal).format(),
                        ),
                        if (price != null && price.discount.centavos > 0)
                          KeyValueRow(
                            'Store discount',
                            (Money.zero - price.discount).format(),
                            valueColor: BColors.okText,
                            key: const Key('checkout-discount'),
                          ),
                        if (_pickup) ...[
                          if (flat != null) ...[
                            KeyValueRow('Booking fee', flat.booking.format()),
                            KeyValueRow(
                              'Convenience fee',
                              flat.convenience.format(),
                            ),
                          ] else if (pickupFees!.hasError)
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Could not get the pick-up fee.',
                                    style: bText(12, color: BColors.danger),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () =>
                                      ref.invalidate(pickupFeesProvider),
                                  child: const Text('Try again'),
                                ),
                              ],
                            )
                          else
                            const KeyValueRow('Pick-up fee', 'Checking…'),
                        ] else if (_quoting)
                          const KeyValueRow('Delivery fee', 'Checking…')
                        else if (_quoteError != null)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    failureText(
                                      _quoteError!,
                                      'Could not get the delivery fee.',
                                    ),
                                    style: bText(12, color: BColors.danger),
                                  ),
                                ),
                                TextButton(
                                  onPressed: address == null
                                      ? null
                                      : () => unawaited(
                                          _getQuote(store, address),
                                        ),
                                  child: const Text('Try again'),
                                ),
                              ],
                            ),
                          )
                        else if (quote != null) ...[
                          KeyValueRow('Delivery fee', quote.fee.format()),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Row(
                              children: [
                                const FaIcon(
                                  FontAwesomeIcons.route,
                                  size: 10,
                                  color: BColors.s400,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'Road route ${quote.km.toStringAsFixed(1)} '
                                    'km. Fee uses the shortest road route.',
                                    style: bText(11, color: BColors.s400),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          KeyValueRow('Booking fee', quote.bookingFee.format()),
                          KeyValueRow(
                            'Convenience fee',
                            quote.convenienceFee.format(),
                          ),
                        ] else if (address != null && !address.hasPin)
                          Text(
                            'Pin this address on the map to get the fee.',
                            style: bText(12, color: BColors.orangeText),
                          ),
                        if (deposit.centavos > 0)
                          KeyValueRow(
                            paysDirect
                                ? 'You pay the store directly'
                                : 'Deposit to the store',
                            (Money.zero - deposit).format(),
                          ),
                        KeyValueRow(
                          'Payment',
                          _pickup ? 'Cash at the store' : 'Cash on delivery',
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 6),
                          child: Divider(height: 1, color: BColors.s100),
                        ),
                        KeyValueRow(
                          _pickup
                              ? 'Cash to pay at the store'
                              : 'Cash to pay the rider',
                          cashDue.format(),
                          bold: true,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  CodGate(
                    child: ActionButton(
                      key: const Key('place-order'),
                      label: !feeKnown
                          ? 'Place Order'
                          : 'Place Order · ${total.format()}',
                      onPressed: !feeKnown || (!_pickup && _quoting) || _pricing
                          ? null
                          : () => _place(store, cart),
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ItemLine extends StatelessWidget {
  const _ItemLine({
    required this.line,
    required this.onAdd,
    required this.onRemove,
  });

  final CartLine line;
  final VoidCallback onAdd;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: BColors.s100)),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(line.item.name, style: bText(13, weight: FontWeight.w700)),
                Text(
                  '${line.item.price.format()} each',
                  style: bText(11, color: BColors.s400),
                ),
              ],
            ),
          ),
          if (line.qty == 1)
            QtyButton(
              FontAwesomeIcons.trash,
              label: 'Remove ${line.item.name}',
              filled: false,
              color: BColors.danger,
              onTap: onRemove,
            )
          else
            QtyButton(
              FontAwesomeIcons.minus,
              label: 'Remove one ${line.item.name}',
              filled: false,
              onTap: onRemove,
            ),
          SizedBox(
            width: 20,
            child: Text(
              '${line.qty}',
              textAlign: TextAlign.center,
              style: bText(13, weight: FontWeight.w800),
            ),
          ),
          QtyButton(
            FontAwesomeIcons.plus,
            label: 'Add one ${line.item.name}',
            filled: true,
            onTap: onAdd,
          ),
          SizedBox(
            width: 64,
            child: Text(
              line.total.format(),
              textAlign: TextAlign.right,
              style: bText(13, weight: FontWeight.w800, color: BColors.green),
            ),
          ),
        ],
      ),
    ),
  );
}

class _AddressBox extends StatelessWidget {
  const _AddressBox(
    this.address, {
    required this.selected,
    this.onTap,
    this.onChange,
  });

  final SavedAddress address;
  final bool selected;
  final VoidCallback? onTap;
  final VoidCallback? onChange;

  @override
  Widget build(BuildContext context) => ChoiceBox(
    selected: selected,
    title: address.label.text,
    subtitle: address.hasPin
        ? address.oneLine
        : '${address.oneLine}\nPin this address on the map first.',
    leading: const FaIcon(
      FontAwesomeIcons.locationDot,
      size: 13,
      color: BColors.green,
    ),
    onTap: onTap ?? onChange,
    trailing: onChange == null
        ? null
        : Text(
            'Change',
            style: bText(12, weight: FontWeight.w800, color: BColors.green),
          ),
  );
}

class _DepositNote extends StatelessWidget {
  const _DepositNote({
    required this.store,
    required this.deposit,
    required this.cashDue,
    this.full = false,
    this.pickup = false,
  });

  final Store store;
  final Money deposit;
  final Money cashDue;

  /// The customer pays the store the whole items total (B365-051).
  final bool full;

  /// The customer collects it and pays the rest at the store.
  final bool pickup;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: const Color(0xFFFFF7ED),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: const Color(0xFFFED7AA)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const FaIcon(
          FontAwesomeIcons.moneyBillWave,
          size: 15,
          color: BColors.orangeText,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                full
                    ? 'Pay the store ${deposit.format()}'
                    : 'Large order: deposit ${deposit.format()}',
                style: bText(
                  13,
                  weight: FontWeight.w800,
                  color: const Color(0xFF9A3412),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                full
                    ? 'After you order, pay ${store.name} and add proof in the '
                          'chat within 30 minutes. The store starts when it '
                          'sees your payment. Cash to the rider is then '
                          '${cashDue.format()}.'
                    : '${store.name} asks a deposit on orders of '
                          '${store.depositThreshold?.format() ?? ''} or more. '
                          'After you order, pay it to the store and add proof '
                          'in the chat within 30 minutes. '
                          '${pickup ? 'Cash at the store' : 'Cash on delivery'} '
                          'is then ${cashDue.format()}.',
                style: bText(
                  12,
                  color: const Color(0xFF9A3412),
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
