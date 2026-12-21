import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/src/data/order_providers.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:feature_orders/src/presentation/merchant/live_orders_screen.dart';
import 'package:feature_orders/src/presentation/order_routes.dart';
import 'package:feature_orders/src/presentation/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Live order page for the customer, the rider and the merchant.
class OrderScreen extends ConsumerWidget {
  const OrderScreen({required this.orderId, super.key});

  final String orderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final order = ref.watch(orderProvider(orderId));
    return Scaffold(
      appBar: AppBar(title: Text(order.value?.code ?? 'Order')),
      body: order.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(
          message: failureText(e, 'Could not load this order.'),
          onRetry: () async => ref.invalidate(orderProvider(orderId)),
        ),
        data: (o) => OrderDetail(
          order: o,
          merchantTools:
              ref.watch(authSessionProvider).value?.role == AppRole.merchant &&
                  o.status == OrderStatus.placed
              ? MissingItemsPicker(order: o)
              : null,
        ),
      ),
    );
  }
}

/// Order body: progress, items, money, and the actions this person may take.
class OrderDetail extends ConsumerWidget {
  const OrderDetail({required this.order, this.merchantTools, super.key});

  final Order order;

  /// Extra widget shown above the actions (merchant: "not available" list).
  final Widget? merchantTools;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final o = order;
    final missing = o.items.where((i) => !i.isAvailable).toList();
    return ListView(
      padding: const EdgeInsets.all(BSpace.lg),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${serviceLabel(o.service)}  •  ${o.code}',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 18,
                ),
              ),
            ),
            StatusChip(o.status),
          ],
        ),
        const SizedBox(height: BSpace.md),
        OrderProgress(order: o),
        if (o.status == OrderStatus.awaitingDeposit) ...[
          const SizedBox(height: BSpace.md),
          Card(
            color: BColors.cream,
            child: Padding(
              padding: const EdgeInsets.all(BSpace.md),
              child: Text(
                'This is a large order. Pay the deposit of '
                '${o.deposit.format()} to the store. The store checks it, '
                'then starts your order. Without a deposit the order is '
                'cancelled after 30 minutes.',
              ),
            ),
          ),
        ],
        if (missing.isNotEmpty) ...[
          const SizedBox(height: BSpace.md),
          Card(
            color: BColors.cream,
            child: Padding(
              padding: const EdgeInsets.all(BSpace.md),
              child: Text(
                o.ifMissing == IfMissing.callMe
                    ? 'Some items are not available. The store will call you.'
                    : 'Some items are not available and were removed. '
                          'The total is updated.',
              ),
            ),
          ),
        ],
        const SizedBox(height: BSpace.lg),
        _Place(
          icon: Icons.storefront_rounded,
          title: o.isExpress ? 'Pick-up' : 'From',
          text: o.pickupText,
        ),
        _Place(
          icon: Icons.flag_rounded,
          title: 'Drop-off',
          text: [o.dropoffText, ?o.dropoffLandmark].join('\n'),
        ),
        if (o.isExpress) ...[
          _Place(
            icon: Icons.inventory_2_rounded,
            title: 'Parcel (${sizeLabel(o.parcelSize ?? ParcelSize.small)})',
            text: [
              ?o.parcelDescription,
              'To: ${o.recipientName ?? ''} ${o.recipientPhone ?? ''}',
              if (o.payer == ExpressPayer.recipient)
                'Recipient pays at drop-off'
              else
                'Sender pays at pick-up',
            ].join('\n'),
          ),
        ],
        if (o.note != null)
          _Place(
            icon: Icons.sticky_note_2_rounded,
            title: 'Note',
            text: o.note!,
          ),
        if (o.items.isNotEmpty) ...[
          const Divider(height: BSpace.xl),
          for (final i in o.items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Text('${i.qty}×  '),
                  Expanded(
                    child: Text(
                      i.isAvailable ? i.name : '${i.name} (not available)',
                      style: TextStyle(
                        decoration: i.isAvailable
                            ? null
                            : TextDecoration.lineThrough,
                        color: i.isAvailable ? null : BColors.s400,
                      ),
                    ),
                  ),
                  Text(
                    i.total.format(),
                    style: TextStyle(
                      decoration: i.isAvailable
                          ? null
                          : TextDecoration.lineThrough,
                      color: i.isAvailable ? null : BColors.s400,
                    ),
                  ),
                ],
              ),
            ),
        ],
        const Divider(height: BSpace.xl),
        if (!o.isExpress) MoneyRow('Items', o.itemsTotal),
        MoneyRow('Delivery', o.deliveryFee),
        if (o.deposit.centavos > 0)
          MoneyRow('Deposit to the store', Money.zero - o.deposit),
        MoneyRow('Cash to the rider', o.cashDue, bold: true),
        const SizedBox(height: BSpace.lg),
        ?merchantTools,
        OrderActions(order: o),
        OutlinedButton.icon(
          key: const Key('open-chat'),
          onPressed: () => unawaited(context.push(OrderPaths.chat(o.id))),
          icon: const Icon(Icons.chat_bubble_outline_rounded),
          label: Text(o.status.isActive ? 'Chat' : 'Chat history and report'),
        ),
      ],
    );
  }
}

class _Place extends StatelessWidget {
  const _Place({required this.icon, required this.title, required this.text});

  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon, color: BColors.green),
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
    subtitle: Text(text),
  );
}

/// Simple step bar: Placed → Accepted → Preparing → On the way → Delivered.
class OrderProgress extends StatelessWidget {
  const OrderProgress({required this.order, super.key});

  final Order order;

  @override
  Widget build(BuildContext context) {
    if (order.status == OrderStatus.cancelled ||
        order.status == OrderStatus.declined) {
      return Text(
        order.status == OrderStatus.declined
            ? 'The store could not take this order. You pay nothing.'
            : 'This order was cancelled.',
        style: const TextStyle(color: BColors.danger),
      );
    }
    final steps = order.isExpress
        ? const [
            OrderStatus.placed,
            OrderStatus.accepted,
            OrderStatus.pickedUp,
            OrderStatus.delivered,
          ]
        : const [
            OrderStatus.placed,
            OrderStatus.accepted,
            OrderStatus.preparing,
            OrderStatus.ready,
            OrderStatus.pickedUp,
            OrderStatus.delivered,
          ];
    final at = steps.indexOf(order.status);
    return Row(
      children: [
        for (var i = 0; i < steps.length; i++)
          Expanded(
            child: Column(
              children: [
                Container(
                  height: 6,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(
                    color: i <= at ? BColors.green : BColors.line,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  order.isExpress && steps[i] == OrderStatus.accepted
                      ? 'Rider found'
                      : steps[i].label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    color: i <= at ? BColors.ink : BColors.muted,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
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
          step(OrderStatus.ready, 'Ready for pick-up'),
          step(OrderStatus.cancelled, 'Cancel', confirm: 'Cancel this order?'),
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

  IdempotencyKey _keyFor(OrderStep s) => _keys.putIfAbsent(
    '${widget.order.id}:${widget.order.version}:${s.to.wire}',
    IdempotencyKey.generate,
  );

  Future<void> _run(OrderStep s) async {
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
              style: FilledButton.styleFrom(backgroundColor: BColors.danger),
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
          ActionButton(
            key: Key('move-${s.to.wire}'),
            label: s.label,
            variant: s.danger
                ? ActionButtonVariant.outline
                : ActionButtonVariant.primary,
            onPressed: () => _run(s),
          ),
          const SizedBox(height: BSpace.sm),
        ],
      ],
    );
  }
}
