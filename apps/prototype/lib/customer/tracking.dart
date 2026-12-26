import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../data/mock.dart';
import '../geo/geo.dart';
import '../widgets/chat.dart';
import '../widgets/common.dart';
import '../widgets/map_view.dart';
import '../widgets/ui.dart';
import 'customer_app.dart';
import 'account.dart';

/// Simulates one live order so the prototype can show each status and push.
class ActiveOrder extends ChangeNotifier {
  Order? order;
  double riderT = 0; // 0..1 along the route
  Timer? _timer;
  int _tick = 0;

  static const _foodPlan = [
    (OrderStatus.accepted, 10, 'Order accepted', '{r} accepted your order.'),
    (OrderStatus.preparing, 18, 'Preparing your order', '{r} started cooking.'),
    (
      OrderStatus.ready,
      30,
      'Ready for pickup',
      'Your food is packed and waiting for a rider.',
    ),
    (
      OrderStatus.assigned,
      36,
      'Rider assigned',
      'Ramon C. confirmed the road route and is going to the restaurant.',
    ),
    (
      OrderStatus.pickedUp,
      46,
      'Your order is on the way',
      'Ramon C. picked up your order from {r}.',
    ),
  ];
  static const _shopPlan = [
    (OrderStatus.accepted, 10, 'Order accepted', '{r} accepted your order.'),
    (
      OrderStatus.preparing,
      18,
      'Packing your order',
      '{r} is packing your pasalubong.',
    ),
    (
      OrderStatus.ready,
      30,
      'Ready for pickup',
      'Your pasalubong is packed and waiting for a rider.',
    ),
    (
      OrderStatus.assigned,
      36,
      'Rider assigned',
      'Ramon C. confirmed the road route and is going to the shop.',
    ),
    (
      OrderStatus.pickedUp,
      46,
      'Your order is on the way',
      'Ramon C. picked up your order from {r}.',
    ),
  ];
  static const _parcelPlan = [
    (
      OrderStatus.assigned,
      12,
      'Rider assigned',
      'Ramon C. confirmed the road route and is going to the pickup point.',
    ),
    (
      OrderStatus.pickedUp,
      28,
      'Parcel picked up',
      'Ramon C. picked up your parcel at {r}. It is on the way.',
    ),
  ];
  List<(OrderStatus, int, String, String)> get _plan => switch (order?.kind) {
    StoreKind.parcel => _parcelPlan,
    StoreKind.pasalubong => _shopPlan,
    _ => _foodPlan,
  };
  int get _pickTick => _plan.last.$2;

  void start(Order o) {
    order = o;
    if (o.deposit > 0) chatHub.watch(o);
    riderT = 0;
    _tick = 0;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 250), (_) => _step());
    notifyListeners();
  }

  void cancel() {
    _timer?.cancel();
    order?.status = OrderStatus.cancelled;
    notifyListeners();
  }

  void _step() {
    final o = order;
    if (o == null) return;
    if (o.status == OrderStatus.cancelled) {
      // Cancelled by the store or by the 30-minute deposit rule.
      _timer?.cancel();
      _push(
        'Order cancelled',
        o.deposit > 0 && !o.depositOk
            ? 'No proof of deposit within 30 minutes.'
            : '${o.pickupName} cancelled your order.',
      );
      pastOrders.insert(0, o);
      order = null;
      notifyListeners();
      return;
    }
    if (o.needsDeposit)
      return; // hold: the store starts only after the deposit is confirmed
    _tick++;
    for (final p in _plan) {
      if (_tick == p.$2) {
        o.status = p.$1;
        if (p.$1 == OrderStatus.assigned) o.rider = 'Ramon C.';
        // Demo: on a 2+ item order the store marks the last item "not available" when it accepts,
        // and the customer's checkout choice is applied.
        if (p.$1 == OrderStatus.accepted &&
            !o.isParcel &&
            o.lines.length >= 2) {
          final l = o.lines.last..unavailable = true;
          _push(
            o.ifMissing == IfMissing.remove
                ? 'Order accepted · 1 item removed'
                : '${o.pickupName} called you',
            o.ifMissing == IfMissing.remove
                ? '${l.item.name} is not available, so it was removed. New total ${peso(o.total)}.'
                : '${l.item.name} is not available. You agreed on the call to remove it. New total ${peso(o.total)}.',
          );
          continue;
        }
        _push(p.$3, p.$4.replaceAll('{r}', o.pickupName));
      }
    }
    if (o.status == OrderStatus.pickedUp) {
      riderT = ((_tick - _pickTick) / 90).clamp(0, 1);
      if (riderT >= 1) {
        o.status = OrderStatus.delivered;
        _push(
          o.isParcel ? 'Parcel delivered' : 'Order delivered',
          o.isParcel && o.parcel!.payer == 'Recipient'
              ? '${o.parcel!.recipient} paid ${peso(o.total)} cash to the rider. Salamat!'
              : 'Please pay ${peso(o.total)} cash to the rider. Salamat!',
        );
        pastOrders.insert(0, o);
        order = null;
        _timer?.cancel();
      }
    }
    notifyListeners();
  }

  void _push(String title, String body) {
    inbox.add(Notice(title, body, 'Just now', NoticeType.order));
    final ov = customerNavKey.currentState?.overlay;
    if (ov != null) showPushBannerOn(ov, title, body);
  }
}

final activeOrder = ActiveOrder();

const _parcelSteps = [
  (OrderStatus.pending, 'Booking Placed', FA.receipt),
  (OrderStatus.assigned, 'Rider Assigned', FA.userCheck),
  (OrderStatus.pickedUp, 'Picked Up · On the Way', FA.motorcycle),
  (OrderStatus.delivered, 'Delivered', FA.houseCircleCheck),
];

const _steps = [
  (OrderStatus.pending, 'Order Placed', FA.receipt),
  (OrderStatus.accepted, 'Accepted by Restaurant', FA.solidCircleCheck),
  (OrderStatus.preparing, 'Preparing Your Order', FA.fireBurner),
  (OrderStatus.ready, 'Ready for Pickup', FA.box),
  (OrderStatus.assigned, 'Rider Assigned', FA.userCheck),
  (OrderStatus.pickedUp, 'On the Way', FA.motorcycle),
  (OrderStatus.delivered, 'Delivered', FA.houseCircleCheck),
];

Color statusColor(OrderStatus s) => switch (s) {
  OrderStatus.pending => BColors.orangeText,
  OrderStatus.accepted => BColors.blue,
  OrderStatus.preparing => const Color(0xFFB45309),
  OrderStatus.ready => BColors.green,
  OrderStatus.assigned => BColors.purple,
  OrderStatus.pickedUp => const Color(0xFF0E7490),
  OrderStatus.delivered => BColors.green,
  OrderStatus.cancelled => const Color(0xFFDC2626),
};

/// React OrderTrackingPage, plus the agreed hex map card (road route + hexes).
class TrackingPage extends StatelessWidget {
  final Order order;
  const TrackingPage(this.order, {super.key});

  @override
  Widget build(BuildContext context) {
    return cShell(
      context,
      active: 2,
      hideNav: true,
      child: ListenableBuilder(
        listenable: Listenable.merge([activeOrder, chatHub]),
        builder: (context, _) {
          final o = order;
          final live = activeOrder.order == o;
          final done = o.status == OrderStatus.delivered;
          final t = done
              ? 1.0
              : (live && o.status == OrderStatus.pickedUp
                    ? activeOrder.riderT
                    : 0.0);
          final steps = o.isParcel ? _parcelSteps : _steps;
          final idx = steps.indexWhere((s) => s.$1 == o.status);
          final c = statusColor(o.status);
          return Column(
            children: [
              PageHead(
                o.title,
                sub: '#${o.code}',
                onBack: () => Navigator.of(context).pushAndRemoveUntil(
                  instant(const MyOrdersPage()),
                  (r) => false,
                ),
                trailing: Chip2(
                  o.status.label,
                  bg: c.withValues(alpha: 0.08),
                  fg: c,
                  size: 12,
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (o.deposit > 0) _depositBox(context, o),
                    if (o.status == OrderStatus.cancelled && o.depositOk)
                      _ticketBox(context, o),
                    if (!o.isParcel && idx <= 3 && !o.needsDeposit)
                      _banner(
                        const Color(0xFFFFF7ED),
                        const Color(0xFFFED7AA),
                        FA.solidClock,
                        BColors.orange,
                        o.kind == StoreKind.pasalubong
                            ? 'Estimated Packing Time'
                            : 'Estimated Preparation Time',
                        '15 minutes',
                        const Color(0xFF9A3412),
                      ),
                    if (o.rider != null) ...[
                      _banner(
                        const Color(0xFFF0FDF4),
                        const Color(0xFFBBF7D0),
                        FA.motorcycle,
                        BColors.green,
                        'Your Rider',
                        '${o.rider} · MC 4512',
                        BColors.green,
                      ),
                    ],
                    if (o.rider != null || (!o.isParcel && o.active))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: ChatCallButtons(o, ChatSide.customer),
                      ),
                    Box(
                      border: null,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Order Status', style: ts(14, w: w8)),
                          const SizedBox(height: 16),
                          for (var i = 0; i < steps.length; i++)
                            _step(steps, i, idx, last: i == steps.length - 1),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    _mapCard(o, t, done),
                    const SizedBox(height: 12),
                    Box(
                      border: null,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            o.isParcel ? 'Parcel Details' : 'Order Items',
                            style: ts(14, w: w8),
                          ),
                          const SizedBox(height: 10),
                          if (o.isParcel) ...[
                            KV('Size', o.parcel!.size),
                            KV('Item', o.parcel!.description),
                            KV(
                              'Recipient',
                              '${o.parcel!.recipient} · ${o.parcel!.phone}',
                            ),
                            KV('Cash paid by', o.parcel!.payer),
                            if (o.parcel!.sizeFee > 0)
                              KV('Size add-on', peso(o.parcel!.sizeFee)),
                          ],
                          for (final l in o.lines)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${l.item.name} × ${l.qty}',
                                      style:
                                          ts(
                                            13,
                                            color: l.unavailable
                                                ? BColors.s400
                                                : BColors.s700,
                                          ).copyWith(
                                            decoration: l.unavailable
                                                ? TextDecoration.lineThrough
                                                : null,
                                          ),
                                    ),
                                  ),
                                  if (l.unavailable) ...[
                                    Text(
                                      'Not available',
                                      style: ts(
                                        11,
                                        w: w7,
                                        color: const Color(0xFFDC2626),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                  Text(
                                    peso(l.qty * l.item.price),
                                    style:
                                        ts(
                                          13,
                                          w: w8,
                                          color: l.unavailable
                                              ? BColors.s400
                                              : BColors.green,
                                        ).copyWith(
                                          decoration: l.unavailable
                                              ? TextDecoration.lineThrough
                                              : null,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Delivery fee (${o.route.km.toStringAsFixed(1)} km)',
                                    style: ts(13, color: BColors.s700),
                                  ),
                                ),
                                Text(
                                  peso(o.fee - (o.parcel?.sizeFee ?? 0)),
                                  style: ts(13, w: w8, color: BColors.green),
                                ),
                              ],
                            ),
                          ),
                          const Divider(height: 16, color: BColors.s100),
                          if (o.depositOk) ...[
                            KV('Order total', peso(o.total)),
                            KV('Deposit paid to store', '−${peso(o.deposit)}'),
                          ],
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  o.depositOk
                                      ? 'Cash due on delivery'
                                      : 'Total · Cash',
                                  style: ts(14, w: w9),
                                ),
                              ),
                              Text(
                                peso(o.cashDue),
                                style: ts(14, w: w9, color: BColors.green),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Box(
                      border: null,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (o.isParcel) ...[
                            Row(
                              children: [
                                fa(
                                  FA.boxOpen,
                                  size: 13,
                                  color: BColors.orangeText,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Pickup · ${o.parcel!.pickup.label}',
                                  style: ts(14, w: w8),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              o.parcel!.pickup.line,
                              style: ts(13, color: BColors.s500, h: 1.5),
                            ),
                            const SizedBox(height: 14),
                          ],
                          Row(
                            children: [
                              fa(
                                FA.locationDot,
                                size: 13,
                                color: BColors.green,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                o.isParcel
                                    ? 'Drop-off · ${o.dropoff.label}'
                                    : 'Delivery Address',
                                style: ts(14, w: w8),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            o.dropoff.line,
                            style: ts(13, color: BColors.s500, h: 1.5),
                          ),
                        ],
                      ),
                    ),
                    if (o.status == OrderStatus.pending) ...[
                      const SizedBox(height: 12),
                      GestureDetector(
                        onTap: () {
                          activeOrder.cancel();
                          snack(context, 'Order cancelled');
                        },
                        child: Container(
                          height: 50,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF2F2),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: const Color(0xFFFECACA),
                              width: 1.5,
                            ),
                          ),
                          child: Text(
                            o.isParcel ? 'Cancel Booking' : 'Cancel Order',
                            style: ts(
                              14,
                              w: w7,
                              color: const Color(0xFFDC2626),
                            ),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  String _mmss(Duration d) =>
      '${d.inMinutes.toString().padLeft(2, '0')}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  Widget _depositBox(BuildContext context, Order o) {
    final ok = o.depositOk;
    final sent = o.depositProof != null;
    final (bg, line, tc) = ok
        ? (BColors.mint, const Color(0xFFA7F3D0), BColors.greenDark)
        : (
            const Color(0xFFFFF7ED),
            const Color(0xFFFED7AA),
            const Color(0xFF9A3412),
          );
    final title = ok
        ? 'Deposit confirmed'
        : (sent
              ? 'Proof sent · waiting for the store'
              : 'Large order: deposit needed');
    final body = ok
        ? '${peso(o.deposit)} paid to ${o.restaurant.name}. Cash due on delivery: ${peso(o.cashDue)}.'
        : (sent
              ? 'The store checks your proof of ${peso(o.deposit)}. Then they start your order.'
              : 'Send ${peso(o.deposit)} (${o.restaurant.depositRuleText}) to the store\'s official account, then add proof in the chat. '
                    'Auto-cancel in ${_mmss(chatHub.left(o))}.');
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              fa(
                ok ? FA.solidCircleCheck : FA.moneyBillWave,
                size: 15,
                color: tc,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: ts(14, w: w8, color: tc),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(body, style: ts(12, color: tc, h: 1.45)),
          if (!ok && o.active) ...[
            const SizedBox(height: 10),
            GreenButton(
              sent ? 'Open chat' : 'Pay deposit in chat',
              icon: FA.solidCommentDots,
              height: 44,
              color: BColors.orange,
              onTap: () => openChat(context, o, ChatSide.customer),
            ),
          ],
        ],
      ),
    );
  }

  Widget _ticketBox(BuildContext context, Order o) {
    final t = chatHub.tickets.where((t) => t.orderCode == o.code).firstOrNull;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFECACA)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'The store cancelled after your deposit',
            style: ts(14, w: w8, color: const Color(0xFF991B1B)),
          ),
          const SizedBox(height: 6),
          Text(
            t == null
                ? 'If ${o.restaurant.name} has not returned your ${peso(o.deposit)}, file a ticket. A Byahe365 support agent (CSR) follows it up with the store.'
                : 'Ticket ${t.id} · ${t.status}. A Byahe365 support agent is on it.',
            style: ts(12, color: const Color(0xFF991B1B), h: 1.45),
          ),
          if (t == null) ...[
            const SizedBox(height: 10),
            GreenButton(
              'File a ticket',
              icon: FA.ticket,
              height: 44,
              color: const Color(0xFFDC2626),
              onTap: () => showTicketSheet(context, o),
            ),
          ],
        ],
      ),
    );
  }

  Widget _banner(
    Color bg,
    Color line,
    FaIconData icon,
    Color ic,
    String title,
    String sub,
    Color tc,
  ) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: line),
    ),
    child: Row(
      children: [
        fa(icon, size: 16, color: ic),
        const SizedBox(width: 10),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: ts(12, w: w8, color: tc),
            ),
            Text(sub, style: ts(13, color: tc)),
          ],
        ),
      ],
    ),
  );

  Widget _step(
    List<(OrderStatus, String, FaIconData)> steps,
    int i,
    int idx, {
    bool last = false,
  }) {
    final done = i < idx || (i == idx && i == steps.length - 1);
    final active = i == idx && !done;
    return IntrinsicHeight(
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
                      ? BColors.green
                      : (active
                            ? BColors.green.withValues(alpha: 0.13)
                            : BColors.s100),
                  border: active
                      ? Border.all(color: BColors.orange, width: 2)
                      : null,
                ),
                child: fa(
                  steps[i].$3,
                  size: 12,
                  color: done
                      ? Colors.white
                      : (active ? BColors.green : BColors.s400),
                ),
              ),
              if (!last)
                Expanded(
                  child: Container(
                    width: 2,
                    constraints: const BoxConstraints(minHeight: 24),
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    color: done ? BColors.green : BColors.s100,
                  ),
                ),
            ],
          ),
          const SizedBox(width: 12),
          Padding(
            padding: const EdgeInsets.only(top: 7),
            child: Text(
              steps[i].$2,
              style: ts(
                13,
                w: done || active ? w7 : w5,
                color: done || active ? BColors.s900 : BColors.s400,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The React page shows a Leaflet map here. The Flutter app shows the
  /// confirmed road route with H3-size hex cells (agreed change).
  Widget _mapCard(Order o, double t, bool done) {
    final planned = hexGrid.cellsAlong(o.route.points);
    final traveled = pathUntil(o.route.points, t);
    final visited = t > 0 ? hexGrid.cellsAlong(traveled) : <Hex>[];
    final riderAt = pointAlong(o.route.points, t);
    final showRider = o.status == OrderStatus.pickedUp || done;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: BColors.s100),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 220,
            child: ByaheMap(
              fit: o.route.points,
              routes: [o.route],
              traveled: traveled,
              hexes: [
                HexLayerData(
                  planned,
                  BColors.green.withValues(alpha: 0.14),
                  BColors.green.withValues(alpha: 0.5),
                ),
                HexLayerData(
                  visited,
                  BColors.orange.withValues(alpha: 0.22),
                  BColors.orange.withValues(alpha: 0.6),
                ),
              ],
              pins: [
                MapPin(
                  o.restaurant.location,
                  o.isParcel ? Icons.inventory_2 : Icons.storefront,
                  BColors.orangeDeep,
                ),
                MapPin(
                  o.dropoff.pin,
                  o.isParcel ? Icons.location_on : Icons.home,
                  BColors.green,
                ),
                if (showRider) MapPin(riderAt, Icons.two_wheeler, BColors.s900),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Row(
              children: [
                fa(FA.route, size: 10, color: BColors.s400),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Road route ${o.route.km.toStringAsFixed(2)} km · ${planned.length} hexes · ${visited.length} passed',
                    style: ts(11, color: BColors.s400),
                  ),
                ),
                if (!done && showRider)
                  Text(
                    'ETA ${(o.route.minutes * (1 - t)).ceil()} min',
                    style: ts(11, w: w8, color: BColors.green),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
