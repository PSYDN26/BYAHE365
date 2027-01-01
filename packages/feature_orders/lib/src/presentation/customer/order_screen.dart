import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/src/data/calls.dart';
import 'package:feature_orders/src/data/order_providers.dart';
import 'package:feature_orders/src/data/support.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:feature_orders/src/domain/repositories.dart';
import 'package:feature_orders/src/presentation/calls_screen.dart';
import 'package:feature_orders/src/presentation/chat_screen.dart';
import 'package:feature_orders/src/presentation/customer/item_change.dart';
import 'package:feature_orders/src/presentation/customer/rate_store_card.dart';
import 'package:feature_orders/src/presentation/deposit_qr.dart';
import 'package:feature_orders/src/presentation/merchant/live_orders_screen.dart';
import 'package:feature_orders/src/presentation/order_routes.dart';
import 'package:feature_orders/src/presentation/order_times.dart';
import 'package:feature_orders/src/presentation/rider/route_card.dart';
import 'package:feature_orders/src/presentation/support_screens.dart';
import 'package:feature_orders/src/presentation/tracking.dart';
import 'package:feature_orders/src/presentation/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Live order page for the customer, the rider and the merchant
/// (prototype TrackingPage, without the map until live rider GPS exists).
class OrderScreen extends ConsumerWidget {
  const OrderScreen({required this.orderId, super.key});

  final String orderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final order = ref.watch(orderProvider(orderId));
    final o = order.value;
    final role = ref.watch(authSessionProvider).value?.role;
    return Scaffold(
      backgroundColor: context.colors.s50,
      body: SafeArea(
        child: Column(
          children: [
            PageHead(
              o == null ? 'Order' : orderTitle(o),
              subtitle: o == null ? null : '#${o.code}',
              onBack: () => context.canPop() ? context.pop() : context.go('/'),
              trailing: o == null
                  ? null
                  : StatusChip(
                      o.status,
                      label: o.statusText(
                        forCustomer: role == AppRole.customer,
                      ),
                    ),
            ),
            Expanded(
              child: switch (order) {
                AsyncValue(error: RejectedFailure(code: orderHiddenCode))
                    when ref.watch(authSessionProvider).value?.role ==
                        AppRole.deliveryRider =>
                  EmptyView(
                    key: const Key('rider-job-hidden'),
                    icon: Icons.two_wheeler_rounded,
                    title: 'This job is not yours',
                    message:
                        'You can open a job after you take it. It may still '
                        'be free, or another rider has it.',
                    actionLabel: 'See available jobs',
                    onAction: () async {
                      ref.read(wantedJobProvider.notifier).open(orderId);
                      context.go('/home');
                    },
                  ),
                AsyncValue(:final value?) => OrderDetail(
                  order: value,
                  merchantTools:
                      role == AppRole.merchant &&
                          value.status == OrderStatus.placed
                      ? StoreItemTools(order: value)
                      : null,
                ),
                // Riverpod says "loading" while it tries again after an error:
                // show the error, not an endless spinner.
                AsyncValue(:final error?) => ErrorView(
                  message: failureText(error, 'Could not load this order.'),
                  onRetry: () async => ref.invalidate(orderProvider(orderId)),
                ),
                _ => const LoadingView(),
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Short title: the store for food and pasalubong, the drop-off for parcels.
String orderTitle(Order o) =>
    o.isExpress ? 'Parcel to ${o.dropoffText}' : o.pickupText;

/// Order body: progress, items, money, and the actions this person may take.
class OrderDetail extends ConsumerWidget {
  const OrderDetail({required this.order, this.merchantTools, super.key});

  final Order order;

  /// Extra widget shown above the actions (merchant: "not available" list).
  final Widget? merchantTools;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final o = order;
    final missing = o.missingItems;
    // Merchants and riders act on the order: their buttons go on top.
    final role = ref.watch(authSessionProvider).value?.role;
    final worker = role != null && role != AppRole.customer;
    final warmBg = context.colors.warmSoft;
    final warmLine = context.colors.warmLine;
    final warmText = context.colors.warmText;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (role == AppRole.deliveryRider &&
            o.status.isActive &&
            o.customerId == ref.watch(authSessionProvider).value?.userId)
          _Banner(
            key: const Key('rider-own-order'),
            background: warmBg,
            line: warmLine,
            icon: FontAwesomeIcons.circleExclamation,
            iconColor: context.colors.orangeText,
            textColor: warmText,
            title: 'This is your own order',
            text:
                'You ordered it with this same number, so you cannot deliver '
                'it. Another rider must take it. Follow it in the Customer '
                'app.',
          ),
        // Whose turn it is comes before every button.
        if (o.changeTurn != null) ItemChangeCard(order: o, role: role),
        if (o.hasArrival && !worker) ArrivalCard(order: o),
        if (o.isPickup && !worker) CollectCard(order: o),
        if (o.isPickup && worker && o.status.isActive)
          _Banner(
            key: const Key('pickup-banner'),
            background: context.colors.okSoft,
            line: context.colors.okLine,
            icon: FontAwesomeIcons.bagShopping,
            iconColor: context.colors.green,
            textColor: context.colors.green,
            title: 'Customer pick-up',
            text:
                'No rider. The customer collects it at the store and pays '
                '${o.cashDue.format()} in cash there. ${o.fees.format()} of it '
                'is the Byahe365 fee.',
          ),
        if (o.isCooking && worker)
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: KitchenTime(o.readyDueAt!),
            ),
          ),
        if (worker) ...[
          ?merchantTools,
          OrderActions(order: o),
        ],
        if (o.status == OrderStatus.awaitingDeposit)
          _Banner(
            background: warmBg,
            line: warmLine,
            icon: FontAwesomeIcons.moneyBillWave,
            iconColor: context.colors.orangeText,
            textColor: warmText,
            title: 'Large order: deposit ${o.deposit.format()}',
            text: worker
                ? 'The customer pays this to you first and sends the proof in '
                      'the chat. No approved QR on your Store page? Send your '
                      'payment details in the chat. Without a deposit the '
                      'order is cancelled after 30 minutes.'
                : 'Pay the deposit to the store and add proof in the chat. '
                      'The store checks it, then starts your order. Without a '
                      'deposit the order is cancelled after 30 minutes.',
          ),
        if (o.status == OrderStatus.awaitingDeposit && !worker)
          DepositQrCard(orderId: o.id),
        if (o.changeTurn == null && missing.isNotEmpty)
          _Banner(
            background: warmBg,
            line: warmLine,
            icon: FontAwesomeIcons.circleExclamation,
            iconColor: context.colors.orangeText,
            textColor: warmText,
            title: 'Some items are not available',
            text: o.ifMissing == IfMissing.callMe
                ? 'The store will call you.'
                : 'They were removed and the total is updated.',
          ),
        if (o.riderId != null && o.status.isActive)
          _Banner(
            background: context.colors.okSoft,
            line: context.colors.okLine,
            icon: FontAwesomeIcons.motorcycle,
            iconColor: context.colors.green,
            textColor: context.colors.green,
            title: 'Your rider',
            text: 'A rider has your order. Chat with them below.',
          ),
        // A pick-up map shows the way to the store, so only the customer needs it.
        if (o.status.isActive &&
            o.status != OrderStatus.awaitingDeposit &&
            !(o.isPickup && worker))
          OrderTrackingMap(orderId: o.id, storeOnly: o.isPickup),
        if (role == AppRole.deliveryRider &&
            o.riderId != null &&
            o.riderId == ref.watch(authSessionProvider).value?.userId)
          RiderRouteCard(order: o),
        for (final to in callTargetsFor(
          o,
          role,
          ref.watch(authSessionProvider).value?.userId,
        ))
          CallButton(orderId: o.id, to: to),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: ActionButton(
            key: const Key('open-chat'),
            label: o.status.isActive ? 'Chat' : 'Chat history and report',
            variant: ActionButtonVariant.outline,
            onPressed: () async => openOrderChat(context, ref, o.id),
          ),
        ),
        if (!worker) RateStoreCard(order: o),
        if (!worker && o.storeId != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: ActionButton(
              key: const Key('order-view-store'),
              label: 'View store',
              icon: Icons.storefront_rounded,
              variant: ActionButtonVariant.outline,
              onPressed: () async => context.push(OrderPaths.store(o.storeId!)),
            ),
          ),
        if (!worker)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: ActionButton(
              key: const Key('order-help'),
              label: o.status == OrderStatus.cancelled && o.deposit.centavos > 0
                  ? 'Ask for your deposit back'
                  : 'Get help with this order',
              variant: ActionButtonVariant.outline,
              onPressed: () async => context.push(
                SupportPaths.newForOrder(
                  o.id,
                  topic:
                      o.status == OrderStatus.cancelled &&
                          o.deposit.centavos > 0
                      ? SupportTopic.depositRefund
                      : null,
                ),
              ),
            ),
          ),
        BCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Order Status',
                style: context.bText(14, weight: FontWeight.w800),
              ),
              const SizedBox(height: 16),
              OrderProgress(order: o),
            ],
          ),
        ),
        const SizedBox(height: 12),
        BCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                o.isExpress ? 'Parcel Details' : 'Order Items',
                style: context.bText(14, weight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              if (o.isExpress) ...[
                KeyValueRow(
                  'Size',
                  sizeLabel(o.parcelSize ?? ParcelSize.small),
                ),
                if (o.parcelDescription != null)
                  KeyValueRow('Item', o.parcelDescription!),
                if (o.senderName != null || o.senderPhone != null)
                  KeyValueRow(
                    'Sender',
                    [?o.senderName, ?o.senderPhone].join(' · '),
                    key: const Key('order-parcel-sender'),
                  ),
                KeyValueRow(
                  'Recipient',
                  [?o.recipientName, ?o.recipientPhone].join(' · '),
                ),
                KeyValueRow(
                  'Cash paid by',
                  o.payer == ExpressPayer.recipient ? 'Recipient' : 'Sender',
                ),
              ],
              // Riders see only what they pick up.
              for (final i
                  in role == AppRole.deliveryRider ? o.availableItems : o.items)
                _ItemRow(i),
              if (o.discount.centavos > 0)
                KeyValueRow(
                  'Store discount (already in the prices)',
                  (Money.zero - o.discount).format(),
                  valueColor: context.colors.okText,
                  key: const Key('order-discount'),
                ),
              if (!o.isPickup) _MoneyLine('Delivery fee', o.deliveryFee),
              // Orders from before B365-097 have no fixed fees.
              if (o.isPickup ||
                  (o.bookingFee + o.convenienceFee).centavos > 0) ...[
                _MoneyLine('Booking fee', o.bookingFee),
                _MoneyLine('Convenience fee', o.convenienceFee),
              ],
              Divider(height: 16, color: context.colors.s100),
              if (o.deposit.centavos > 0) ...[
                KeyValueRow(
                  'Order total',
                  (o.itemsTotal + o.fees).format(),
                ),
                KeyValueRow(
                  o.customerPaidStore
                      ? 'Paid to the store directly'
                      : 'Deposit to the store',
                  (Money.zero - o.deposit).format(),
                ),
              ],
              if (o.storeRefund.centavos > 0 && role != AppRole.deliveryRider)
                KeyValueRow(
                  worker
                      ? 'The store returns to the customer'
                      : 'The store returns to you',
                  o.storeRefund.format(),
                  valueColor: context.colors.orangeText,
                  key: const Key('order-store-refund'),
                ),
              if (o.storeCash.centavos > 0)
                KeyValueRow(
                  worker
                      ? 'You pay the store at pick-up'
                      : 'The rider pays the store at pick-up',
                  o.storeCash.format(),
                  key: const Key('order-store-cash'),
                ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      o.isPickup
                          ? 'Cash to pay at the store'
                          : 'Cash to pay the rider',
                      style: context.bText(14, weight: FontWeight.w900),
                    ),
                  ),
                  Text(
                    o.cashDue.format(),
                    style: context.bText(
                      14,
                      weight: FontWeight.w900,
                      color: context.colors.green,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        BCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Place(
                icon: o.isExpress
                    ? FontAwesomeIcons.boxOpen
                    : FontAwesomeIcons.store,
                color: context.colors.orangeText,
                title: o.isPickup
                    ? 'Collect at'
                    : o.isExpress
                    ? 'Pick-up'
                    : 'From',
                text: o.pickupText,
              ),
              if (!o.isPickup) ...[
                const SizedBox(height: 14),
                _Place(
                  icon: FontAwesomeIcons.locationDot,
                  color: context.colors.green,
                  title: o.isExpress ? 'Drop-off' : 'Delivery Address',
                  text: [o.dropoffText, ?o.dropoffLandmark].join('\n'),
                ),
              ],
              if (o.note != null) ...[
                const SizedBox(height: 14),
                _Place(
                  icon: FontAwesomeIcons.noteSticky,
                  color: context.colors.s500,
                  title: 'Note',
                  text: o.note!,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (!worker) ...[?merchantTools, OrderActions(order: o)],
        const SizedBox(height: 24),
      ],
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({
    required this.background,
    required this.line,
    required this.icon,
    required this.iconColor,
    required this.textColor,
    required this.title,
    required this.text,
    super.key,
  });

  final Color background;
  final Color line;
  final FaIconData icon;
  final Color iconColor;
  final Color textColor;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: line),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: FaIcon(icon, size: 16, color: iconColor),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: context.bText(
                  12,
                  weight: FontWeight.w800,
                  color: textColor,
                ),
              ),
              Text(
                text,
                style: context.bText(13, color: textColor, height: 1.4),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _ItemRow extends StatelessWidget {
  const _ItemRow(this.item);

  final OrderItem item;

  @override
  Widget build(BuildContext context) {
    final off = !item.isAvailable;
    final strike = off ? TextDecoration.lineThrough : null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${item.name} × ${item.qty}'
              '${item.discountPercent > 0 ? '  (-${item.discountPercent}%)' : ''}',
              style: context
                  .bText(
                    13,
                    color: off ? context.colors.s400 : context.colors.s700,
                  )
                  .copyWith(decoration: strike),
            ),
          ),
          if (!off && item.addedLater) ...[
            Text(
              'New',
              style: context.bText(
                11,
                weight: FontWeight.w700,
                color: context.colors.okText,
              ),
            ),
            const SizedBox(width: 8),
          ],
          if (off) ...[
            Text(
              'Not available',
              style: context.bText(
                11,
                weight: FontWeight.w700,
                color: context.colors.dangerText,
              ),
            ),
            const SizedBox(width: 8),
          ],
          Text(
            item.total.format(),
            style: context
                .bText(
                  13,
                  weight: FontWeight.w800,
                  color: off ? context.colors.s400 : context.colors.green,
                )
                .copyWith(decoration: strike),
          ),
        ],
      ),
    );
  }
}

class _MoneyLine extends StatelessWidget {
  const _MoneyLine(this.label, this.amount);

  final String label;
  final Money amount;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: context.bText(13, color: context.colors.s700),
          ),
        ),
        Text(
          amount.format(),
          style: context.bText(
            13,
            weight: FontWeight.w800,
            color: context.colors.green,
          ),
        ),
      ],
    ),
  );
}

class _Place extends StatelessWidget {
  const _Place({
    required this.icon,
    required this.color,
    required this.title,
    required this.text,
  });

  final FaIconData icon;
  final Color color;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          FaIcon(icon, size: 13, color: color),
          const SizedBox(width: 8),
          Text(title, style: context.bText(14, weight: FontWeight.w800)),
        ],
      ),
      const SizedBox(height: 8),
      Text(
        text,
        style: context.bText(13, color: context.colors.s500, height: 1.5),
      ),
    ],
  );
}

/// Vertical step list (prototype tracking), with the times the store gave: done = green, current = ring.
class OrderProgress extends StatelessWidget {
  const OrderProgress({required this.order, super.key});

  final Order order;

  String? _note(BuildContext context, OrderStatus step) => switch (step) {
    OrderStatus.preparing when order.isCooking =>
      'Ready about ${clockText(context, order.readyDueAt!)}',
    OrderStatus.delivered when order.hasArrival =>
      'Estimated arrival ${arrivalWindow(context, order.etaAt!)}',
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    if (order.status == OrderStatus.cancelled ||
        order.status == OrderStatus.declined) {
      return Text(
        order.status == OrderStatus.declined
            ? 'The store could not take this order. You pay nothing.'
            : 'This order was cancelled.',
        style: context.bText(
          13,
          weight: FontWeight.w700,
          color: context.colors.danger,
        ),
      );
    }
    final pasa = order.service == ServiceKind.pasalubong;
    final steps = <(OrderStatus, String, FaIconData)>[
      if (order.status == OrderStatus.awaitingDeposit)
        (
          OrderStatus.awaitingDeposit,
          'Waiting for deposit',
          FontAwesomeIcons.moneyBillWave,
        ),
      if (order.isExpress) ...[
        (OrderStatus.placed, 'Booking Placed', FontAwesomeIcons.receipt),
        (OrderStatus.accepted, 'Rider Assigned', FontAwesomeIcons.userCheck),
        (
          OrderStatus.pickedUp,
          'Picked Up · On the Way',
          FontAwesomeIcons.motorcycle,
        ),
      ] else ...[
        (OrderStatus.placed, 'Order Placed', FontAwesomeIcons.receipt),
        (
          OrderStatus.accepted,
          pasa ? 'Accepted by the Shop' : 'Accepted by Restaurant',
          FontAwesomeIcons.solidCircleCheck,
        ),
        (
          OrderStatus.preparing,
          pasa ? 'Packing Your Order' : 'Preparing Your Order',
          FontAwesomeIcons.fireBurner,
        ),
        (
          OrderStatus.ready,
          order.isPickup ? 'Ready to Collect' : 'Ready for Pickup',
          FontAwesomeIcons.box,
        ),
        if (!order.isPickup)
          (OrderStatus.pickedUp, 'On the Way', FontAwesomeIcons.motorcycle),
      ],
      if (order.isPickup)
        (OrderStatus.delivered, 'Collected', FontAwesomeIcons.bagShopping)
      else
        (
          OrderStatus.delivered,
          'Delivered',
          FontAwesomeIcons.houseCircleCheck,
        ),
    ];
    final at = steps.indexWhere((s) => s.$1 == order.status);
    return Column(
      children: [
        for (var i = 0; i < steps.length; i++)
          _Step(
            icon: steps[i].$3,
            label: steps[i].$2,
            note: _note(context, steps[i].$1),
            done: i < at || (i == at && i == steps.length - 1),
            active: i == at && i != steps.length - 1,
            last: i == steps.length - 1,
          ),
      ],
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.icon,
    required this.label,
    required this.done,
    required this.active,
    required this.last,
    this.note,
  });

  final FaIconData icon;
  final String label;

  /// A small line under the label, e.g. the estimated arrival.
  final String? note;
  final bool done;
  final bool active;
  final bool last;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Column(
          children: [
            Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: done
                    ? context.colors.fill
                    : (active
                          ? context.colors.green.withValues(alpha: 0.13)
                          : context.colors.s100),
                border: active
                    ? Border.all(color: context.colors.orange, width: 2)
                    : null,
              ),
              child: FaIcon(
                icon,
                size: 12,
                color: done
                    ? Colors.white
                    : (active ? context.colors.green : context.colors.s400),
              ),
            ),
            if (!last)
              Expanded(
                child: Container(
                  width: 2,
                  constraints: const BoxConstraints(minHeight: 24),
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  color: done ? context.colors.fill : context.colors.s100,
                ),
              ),
          ],
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 7),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: context.bText(
                    13,
                    weight: done || active ? FontWeight.w700 : FontWeight.w500,
                    color: done || active
                        ? context.colors.s900
                        : context.colors.s400,
                  ),
                ),
                if (note != null)
                  Text(
                    note!,
                    style: context.bText(
                      12,
                      weight: FontWeight.w700,
                      color: context.colors.green,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

/// Who this person may call about the order (B365-033). A store has one
/// device (D60), so it can call in every mode, POS too. The server checks that
/// the caller is on the order.
List<CallTarget> callTargetsFor(Order o, AppRole? role, String? userId) {
  if (!o.status.isActive) return const [];
  final storeCanTalk = o.storeId != null && o.status != OrderStatus.pickedUp;
  return switch (role) {
    AppRole.customer => [
      if (o.riderId != null) CallTarget.rider,
      if (storeCanTalk) CallTarget.store,
    ],
    AppRole.deliveryRider when o.riderId != null && o.riderId == userId => [
      CallTarget.customer,
      if (storeCanTalk) CallTarget.store,
    ],
    AppRole.merchant => [
      // The owner who ordered from their own store cannot call themselves.
      if (o.customerId != userId) CallTarget.customer,
      if (o.riderId != null) CallTarget.rider,
    ],
    _ => const [],
  };
}

/// A next step this person may take. Mirrors `food.order_status_rules`; the
/// server still checks every move.
typedef OrderStep = ({
  OrderStatus to,
  String label,
  bool danger,
  String? confirm,
});

List<OrderStep> stepsFor(Order o, AppRole? role, String? userId) {
  OrderStep step(OrderStatus to, String label, {String? confirm}) =>
      (to: to, label: label, danger: confirm != null, confirm: confirm);
  final s = o.status;
  switch (role) {
    case AppRole.customer:
      final canCancel = o.isExpress
          ? s == OrderStatus.placed || s == OrderStatus.accepted
          : s == OrderStatus.placed || s == OrderStatus.awaitingDeposit;
      return [
        if (canCancel)
          step(
            OrderStatus.cancelled,
            'Cancel order',
            confirm: 'Cancel this order?',
          ),
      ];
    case AppRole.deliveryRider:
      if (o.riderId != userId) return const [];
      return [
        if ((o.isExpress && s == OrderStatus.accepted) ||
            (!o.isExpress && s == OrderStatus.ready))
          step(OrderStatus.pickedUp, 'Picked up'),
        if (s == OrderStatus.pickedUp)
          step(OrderStatus.delivered, 'Delivered, cash received'),
      ];
    case AppRole.merchant:
      if (o.isExpress) return const [];
      return switch (s) {
        OrderStatus.awaitingDeposit => [
          step(OrderStatus.placed, 'Deposit received'),
          step(
            OrderStatus.cancelled,
            'Cancel',
            confirm: 'Cancel this order? The customer is told.',
          ),
        ],
        OrderStatus.placed => [
          // During an item change the store waits, or accepts with the
          // check of the new items (StoreItemTools).
          if (!o.customerChoosing && !o.storeChecking)
            step(OrderStatus.accepted, 'Accept'),
          step(
            OrderStatus.declined,
            'Decline',
            confirm: 'Decline this order? The customer is told.',
          ),
        ],
        OrderStatus.accepted => [
          step(OrderStatus.preparing, 'Start preparing'),
          step(OrderStatus.cancelled, 'Cancel', confirm: 'Cancel this order?'),
        ],
        OrderStatus.preparing => [
          step(
            OrderStatus.ready,
            o.isPickup ? 'Ready to collect' : 'Ready for pick-up',
          ),
          step(OrderStatus.cancelled, 'Cancel', confirm: 'Cancel this order?'),
        ],
        OrderStatus.ready when o.isPickup => [
          step(OrderStatus.delivered, 'Collected, cash received'),
          step(
            OrderStatus.cancelled,
            'Customer did not come',
            confirm: 'Cancel this order? The customer is told.',
          ),
        ],
        _ => const [],
      };
    case AppRole.csr ||
        AppRole.adminManager ||
        AppRole.adminExecutive ||
        AppRole.superAdmin:
      // Support may cancel any active order (food.order_status_rules).
      return [
        if (s.isActive)
          step(
            OrderStatus.cancelled,
            'Cancel (support)',
            confirm: 'Cancel this order for everyone? This is logged.',
          ),
      ];
    case _:
      return const [];
  }
}

class OrderActions extends ConsumerStatefulWidget {
  const OrderActions({required this.order, super.key});

  final Order order;

  @override
  ConsumerState<OrderActions> createState() => _OrderActionsState();
}

class _OrderActionsState extends ConsumerState<OrderActions> {
  /// One key per (order version, target). A network retry reuses it.
  final _keys = <String, IdempotencyKey>{};

  /// Minutes the restaurant chose, before Accept.
  int? _prep;

  bool _needsPrep(OrderStep s) =>
      s.to == OrderStatus.accepted && widget.order.needsPrepTime;

  IdempotencyKey _keyFor(OrderStep s) => _keys.putIfAbsent(
    '${widget.order.id}:${widget.order.version}:${s.to.wire}'
    ':${_needsPrep(s) ? _prep : ''}',
    IdempotencyKey.generate,
  );

  Future<void> _run(OrderStep s) async {
    if (_needsPrep(s) &&
        !await confirmPrepTime(context, widget.order, _prep!)) {
      return;
    }
    if (!mounted) return;
    if (s.confirm != null) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(s.confirm!),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('No'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: context.colors.danger,
              ),
              onPressed: () => Navigator.pop(context, true),
              child: Text(s.label),
            ),
          ],
        ),
      );
      if (!(ok ?? false)) return;
    }
    try {
      await ref
          .read(orderRepositoryProvider)
          .move(
            key: _keyFor(s),
            orderId: widget.order.id,
            from: widget.order.status,
            to: s.to,
            prepMinutes: _needsPrep(s) ? _prep : null,
          );
      // The live stream updates the screen; refresh in case realtime is slow.
      ref.invalidate(orderProvider(widget.order.id));
    } on RejectedFailure catch (e) {
      if (mounted) showFailure(context, e);
      ref.invalidate(orderProvider(widget.order.id));
    } on AppFailure catch (e) {
      if (mounted) showFailure(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(authSessionProvider).value;
    final steps = stepsFor(widget.order, session?.role, session?.userId);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final s in steps) ...[
          if (_needsPrep(s)) ...[
            PrepTimeField(
              pickup: widget.order.isPickup,
              onChanged: (m) => setState(() => _prep = m),
            ),
            const SizedBox(height: BSpace.sm),
          ],
          ActionButton(
            key: Key('move-${s.to.wire}'),
            label: s.label,
            variant: s.danger
                ? ActionButtonVariant.danger
                : ActionButtonVariant.primary,
            onPressed: _needsPrep(s) && _prep == null ? null : () => _run(s),
          ),
          const SizedBox(height: BSpace.sm),
        ],
      ],
    );
  }
}
