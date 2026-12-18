import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../data/chat.dart';
import '../data/mock.dart';
import '../geo/geo.dart';
import '../widgets/chat_ui.dart';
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
    (OrderStatus.ready, 30, 'Ready for pickup', 'Your food is packed and waiting for a rider.'),
    (OrderStatus.assigned, 36, 'Rider assigned', 'Ramon C. confirmed the road route and is going to the restaurant.'),
    (OrderStatus.pickedUp, 46, 'Your order is on the way', 'Ramon C. picked up your order from {r}.'),
  ];
  static const _giftPlan = [
    (OrderStatus.accepted, 10, 'Order accepted', '{r} accepted your order.'),
    (OrderStatus.preparing, 18, 'Packing your pasalubong', '{r} is packing your order.'),
    (OrderStatus.ready, 30, 'Ready for pickup', 'Your pasalubong is packed and waiting for a rider.'),
    (OrderStatus.assigned, 36, 'Rider assigned', 'Ramon C. confirmed the road route and is going to the shop.'),
    (OrderStatus.pickedUp, 46, 'Your order is on the way', 'Ramon C. picked up your order from {r}.'),
  ];
  static const _parcelPlan = [
    (OrderStatus.assigned, 12, 'Rider assigned', 'Ramon C. confirmed the road route and is going to the pickup point.'),
    (OrderStatus.pickedUp, 24, 'Parcel picked up', 'Ramon C. picked up your parcel. It is on the way.'),
  ];

  List<(OrderStatus, int, String, String)> get _plan => switch (order?.kind) {
    ShopKind.express => _parcelPlan,
    ShopKind.pasalubong => _giftPlan,
    _ => _foodPlan,
  };

  void start(Order o) {
    order = o;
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
    _tick++;
    for (final p in _plan) {
      if (_tick == p.$2) {
        o.status = p.$1;
        if (p.$1 == OrderStatus.assigned) o.rider = 'Ramon C.';
        _push(p.$3, p.$4.replaceAll('{r}', o.restaurant.name));
      }
    }
    if (o.status == OrderStatus.pickedUp) {
      riderT = ((_tick - _plan.last.$2) / 90).clamp(0, 1);
      if (riderT >= 1) {
        o.status = OrderStatus.delivered;
        final p = o.parcel;
        if (p == null) {
          _push('Order delivered', 'Please pay ${peso(o.total)} cash to the rider. Salamat!');
        } else {
          _push(
            'Parcel delivered',
            p.recipientPays ? '${p.recipient} received it and paid ${peso(o.total)} cash.' : '${p.recipient} received your parcel. Salamat!',
          );
        }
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

List<(OrderStatus, String, FaIconData)> stepsFor(ShopKind k) => switch (k) {
  ShopKind.express => const [
    (OrderStatus.pending, 'Booking Placed', FA.receipt),
    (OrderStatus.assigned, 'Rider Assigned', FA.userCheck),
    (OrderStatus.pickedUp, 'Picked Up, On the Way', FA.motorcycle),
    (OrderStatus.delivered, 'Delivered to Recipient', FA.houseCircleCheck),
  ],
  _ => [
    (OrderStatus.pending, 'Order Placed', FA.receipt),
    (OrderStatus.accepted, k == ShopKind.food ? 'Accepted by Restaurant' : 'Accepted by Shop', FA.solidCircleCheck),
    (OrderStatus.preparing, k == ShopKind.food ? 'Preparing Your Order' : 'Packing Your Order', k == ShopKind.food ? FA.fireBurner : FA.gift),
    (OrderStatus.ready, 'Ready for Pickup', FA.box),
    (OrderStatus.assigned, 'Rider Assigned', FA.userCheck),
    (OrderStatus.pickedUp, 'On the Way', FA.motorcycle),
    (OrderStatus.delivered, 'Delivered', FA.houseCircleCheck),
  ],
};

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
      active: 1,
      hideNav: true,
      child: ListenableBuilder(
        listenable: activeOrder,
        builder: (context, _) {
          final o = order;
          final live = activeOrder.order == o;
          final done = o.status == OrderStatus.delivered;
          final t = done ? 1.0 : (live && o.status == OrderStatus.pickedUp ? activeOrder.riderT : 0.0);
          final steps = stepsFor(o.kind);
          final idx = steps.indexWhere((s) => s.$1 == o.status);
          final c = statusColor(o.status);
          return Column(
            children: [
              PageHead(
                o.title,
                sub: '#${o.code}',
                onBack: () => Navigator.of(context).pushAndRemoveUntil(instant(const MyOrdersPage()), (r) => false),
                trailing: Chip2(o.statusText, bg: c.withValues(alpha: 0.08), fg: c, size: 12),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (!o.isParcel && idx <= 3)
                      _banner(
                        const Color(0xFFFFF7ED),
                        const Color(0xFFFED7AA),
                        FA.solidClock,
                        BColors.orange,
                        o.kind == ShopKind.food ? 'Estimated Preparation Time' : 'Estimated Packing Time',
                        o.kind == ShopKind.food ? '15 minutes' : '20 minutes',
                        const Color(0xFF9A3412),
                      ),
                    if (o.isParcel && o.status == OrderStatus.pending)
                      _banner(
                        const Color(0xFFFFF7ED),
                        const Color(0xFFFED7AA),
                        FA.magnifyingGlassLocation,
                        BColors.orange,
                        'Finding a rider',
                        'Usually under 5 minutes',
                        const Color(0xFF9A3412),
                      ),
                    if (o.removed.isNotEmpty)
                      _banner(
                        const Color(0xFFFEF2F2),
                        const Color(0xFFFECACA),
                        FA.circleExclamation,
                        const Color(0xFFDC2626),
                        '${o.removed.length == 1 ? 'An item was' : '${o.removed.length} items were'} not available',
                        '${o.removed.map((l) => l.item.name).join(', ')} removed. New total ${peso(o.total)}.',
                        const Color(0xFF991B1B),
                      ),
                    if (o.rider != null) _riderCard(o),
                    Box(
                      border: null,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Order Status', style: ts(14, w: w8)),
                          const SizedBox(height: 16),
                          for (var i = 0; i < steps.length; i++) _step(steps, i, idx, last: i == steps.length - 1),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    _mapCard(o, t, done),
                    const SizedBox(height: 12),
                    if (o.isParcel) _parcelCard(o) else Box(
                      border: null,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Order Items', style: ts(14, w: w8)),
                          const SizedBox(height: 10),
                          for (final l in o.lines)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${l.item.name} × ${l.qty}${l.unavailable ? ' · not available' : ''}',
                                      style: ts(13, color: l.unavailable ? BColors.s400 : BColors.s700).copyWith(decoration: l.unavailable ? TextDecoration.lineThrough : null),
                                    ),
                                  ),
                                  Text(l.unavailable ? peso(0) : peso(l.qty * l.item.price), style: ts(13, w: w8, color: l.unavailable ? BColors.s400 : BColors.green)),
                                ],
                              ),
                            ),
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              children: [
                                Expanded(child: Text('Delivery fee (${o.route.km.toStringAsFixed(1)} km)', style: ts(13, color: BColors.s700))),
                                Text(peso(o.fee), style: ts(13, w: w8, color: BColors.green)),
                              ],
                            ),
                          ),
                          const Divider(height: 16, color: BColors.s100),
                          Row(
                            children: [
                              Expanded(child: Text('Total · Cash', style: ts(14, w: w9))),
                              Text(peso(o.total), style: ts(14, w: w9, color: BColors.green)),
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
                          Row(
                            children: [
                              fa(FA.locationDot, size: 13, color: BColors.green),
                              const SizedBox(width: 8),
                              Text('Delivery Address', style: ts(14, w: w8)),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(o.dropoff.line, style: ts(13, color: BColors.s500, h: 1.5)),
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
                            border: Border.all(color: const Color(0xFFFECACA), width: 1.5),
                          ),
                          child: Text('Cancel Order', style: ts(14, w: w7, color: const Color(0xFFDC2626))),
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

  /// Rider card with chat and in-app call. No phone number is shown: both go through the app,
  /// and only while the order is ongoing (see ChatHub.isOpen).
  Widget _riderCard(Order o) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: const Color(0xFFF0FDF4), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFBBF7D0))),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Initials(o.rider!.substring(0, 1), size: 36),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Your Rider', style: ts(12, w: w8, color: BColors.green)),
                  Text(o.rider!, style: ts(14, w: w8)),
                ],
              ),
            ),
            fa(FA.motorcycle, size: 16, color: BColors.green),
          ],
        ),
        const SizedBox(height: 12),
        ChatCallBar(o, ChatSide.customer),
      ],
    ),
  );

  Widget _banner(Color bg, Color line, FaIconData icon, Color ic, String title, String sub, Color tc) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12), border: Border.all(color: line)),
    child: Row(
      children: [
        fa(icon, size: 16, color: ic),
        const SizedBox(width: 10),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: ts(12, w: w8, color: tc)),
            Text(sub, style: ts(13, color: tc)),
          ],
        ),
      ],
    ),
  );

  Widget _parcelCard(Order o) {
    final p = o.parcel!;
    return Box(
      border: null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Parcel', style: ts(14, w: w8)),
          const SizedBox(height: 10),
          KV('Size', '${p.size.label} · ${p.size.hint.split(' · ').last}'),
          KV('Item', p.item),
          KV('Recipient', '${p.recipient} · ${p.phone}'),
          if (p.note.isNotEmpty) KV('Note', p.note),
          KV('Pickup', p.pickup.label),
          KV('Delivery fee (${o.route.km.toStringAsFixed(1)} km, ${p.size.label.toLowerCase()})', peso(o.fee)),
          const Divider(height: 16, color: BColors.s100),
          Row(
            children: [
              Expanded(child: Text(p.recipientPays ? 'Total · Cash from recipient' : 'Total · Cash at pickup', style: ts(14, w: w9))),
              Text(peso(o.total), style: ts(14, w: w9, color: BColors.green)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _step(List<(OrderStatus, String, FaIconData)> steps, int i, int idx, {bool last = false}) {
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
                  color: done ? BColors.green : (active ? BColors.green.withValues(alpha: 0.13) : BColors.s100),
                  border: active ? Border.all(color: BColors.orange, width: 2) : null,
                ),
                child: fa(steps[i].$3, size: 12, color: done ? Colors.white : (active ? BColors.green : BColors.s400)),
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
            child: Text(steps[i].$2, style: ts(13, w: done || active ? w7 : w5, color: done || active ? BColors.s900 : BColors.s400)),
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
                HexLayerData(planned, BColors.green.withValues(alpha: 0.14), BColors.green.withValues(alpha: 0.5)),
                HexLayerData(visited, BColors.orange.withValues(alpha: 0.22), BColors.orange.withValues(alpha: 0.6)),
              ],
              pins: [
                MapPin(o.restaurant.location, o.isParcel ? Icons.inventory_2 : Icons.storefront, BColors.orangeDeep),
                MapPin(o.dropoff.pin, o.isParcel ? Icons.location_on : Icons.home, BColors.green),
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
                if (!done && showRider) Text('ETA ${(o.route.minutes * (1 - t)).ceil()} min', style: ts(11, w: w8, color: BColors.green)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
