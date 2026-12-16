import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../data/mock.dart';
import '../geo/geo.dart';
import '../widgets/common.dart';
import '../widgets/map_view.dart';

final customerNavKey = GlobalKey<NavigatorState>();

/// Simulates one live order so the prototype can show each status and push.
class ActiveOrder extends ChangeNotifier {
  Order? order;
  double riderT = 0; // 0..1 along the route
  Timer? _timer;
  int _tick = 0;

  static const _plan = [
    (OrderStatus.accepted, 10, 'Order accepted', '{r} accepted your order.'),
    (OrderStatus.preparing, 18, 'Preparing your food', '{r} started cooking.'),
    (OrderStatus.ready, 34, 'Rider assigned', 'Ramon C. confirmed the road route and is going to the restaurant.'),
    (OrderStatus.pickedUp, 44, 'Rider picked up your order', 'Your food is on the way.'),
  ];

  void start(Order o) {
    order = o;
    riderT = 0;
    _tick = 0;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 250), (_) => _step());
    notifyListeners();
  }

  void _step() {
    final o = order;
    if (o == null) return;
    _tick++;
    for (final p in _plan) {
      if (_tick == p.$2) {
        o.status = p.$1;
        if (p.$1 == OrderStatus.ready) o.rider = 'Ramon C.';
        _push(p.$3, p.$4.replaceAll('{r}', o.restaurant.name));
      }
    }
    if (o.status == OrderStatus.pickedUp) {
      riderT = ((_tick - 44) / 90).clamp(0, 1);
      if (riderT >= 1) {
        o.status = OrderStatus.delivered;
        _push('Delivered!', 'Please pay ${peso(o.total)} cash to the rider. Salamat!');
        pastOrders.insert(0, o);
        order = null;
        _timer?.cancel();
      }
    }
    notifyListeners();
  }

  void _push(String title, String body) {
    customerInbox.insert(0, Notice(title, body, 'Just now', Icons.delivery_dining));
    final ov = customerNavKey.currentState?.overlay;
    if (ov != null) showPushBannerOn(ov, title, body);
  }
}

final activeOrder = ActiveOrder();

class TrackingScreen extends StatelessWidget {
  final Order order;
  const TrackingScreen({super.key, required this.order});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: activeOrder,
      builder: (context, _) {
        final o = order;
        final live = activeOrder.order == o;
        final done = o.status == OrderStatus.delivered;
        final t = done ? 1.0 : (live && o.status == OrderStatus.pickedUp ? activeOrder.riderT : 0.0);
        final planned = hexGrid.cellsAlong(o.route.points);
        final traveled = pathUntil(o.route.points, t);
        final visited = t > 0 ? hexGrid.cellsAlong(traveled) : <Hex>[];
        final riderAt = pointAlong(o.route.points, t);
        final steps = [OrderStatus.pending, OrderStatus.accepted, OrderStatus.preparing, OrderStatus.ready, OrderStatus.pickedUp, OrderStatus.delivered];
        final idx = steps.indexOf(o.status);
        return Scaffold(
          appBar: AppBar(title: Text(o.code)),
          body: Column(
            children: [
              SizedBox(
                height: 300,
                child: ByaheMap(
                  fit: o.route.points,
                  routes: [o.route],
                  traveled: traveled,
                  hexes: [
                    HexLayerData(planned, BColors.green.withValues(alpha: 0.14), BColors.green.withValues(alpha: 0.5)),
                    HexLayerData(visited, BColors.orange.withValues(alpha: 0.22), BColors.orange.withValues(alpha: 0.6)),
                  ],
                  pins: [
                    MapPin(o.restaurant.location, Icons.storefront, BColors.orangeDeep),
                    MapPin(o.dropoff.pin, Icons.home, BColors.green),
                    if (o.status == OrderStatus.pickedUp || done) MapPin(riderAt, Icons.two_wheeler, BColors.ink),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(o.status.label, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                        ),
                        if (!done) Pill('ETA ${(o.route.minutes * (1 - t)).ceil()} min', icon: Icons.schedule),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${o.route.km.toStringAsFixed(2)} km road route · ${planned.length} hexes · ${visited.length} passed',
                      style: const TextStyle(color: BColors.muted, fontSize: 13),
                    ),
                    const SizedBox(height: 16),
                    for (var i = 0; i < steps.length; i++) _Step(steps[i].label, i <= idx, i == idx, last: i == steps.length - 1),
                    if (o.rider != null) ...[
                      const SizedBox(height: 12),
                      Card(
                        child: ListTile(
                          leading: const CircleAvatar(
                            backgroundColor: BColors.mint,
                            child: Icon(Icons.person, color: BColors.green),
                          ),
                          title: Text(o.rider!, style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: const Text('Motorcycle · MC 4512'),
                          trailing: IconButton.filledTonal(onPressed: () => toast(context, 'Calls the rider (masked number)'), icon: const Icon(Icons.call)),
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(color: BColors.cream, borderRadius: BorderRadius.circular(16)),
                      child: Row(
                        children: [
                          const Icon(Icons.payments_outlined, color: BColors.orangeText),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(done ? 'Paid in cash' : 'Prepare cash', style: const TextStyle(fontWeight: FontWeight.w700)),
                          ),
                          Text(
                            peso(o.total),
                            style: const TextStyle(fontWeight: FontWeight.w800, color: BColors.orangeText, fontSize: 16),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(o.itemsText, style: const TextStyle(color: BColors.muted)),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () => toast(context, 'Opens help chat (later)'),
                      icon: const Icon(Icons.support_agent),
                      label: const Text('Report a problem'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Step extends StatelessWidget {
  final String label;
  final bool done, current, last;
  const _Step(this.label, this.done, this.current, {this.last = false});
  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Column(
          children: [
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: done ? BColors.green : Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: done ? BColors.green : BColors.line, width: 2),
              ),
              child: done ? const Icon(Icons.check, size: 14, color: Colors.white) : null,
            ),
            if (!last) Expanded(child: Container(width: 2, color: done ? BColors.green : BColors.line)),
          ],
        ),
        const SizedBox(width: 12),
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Text(
            label,
            style: TextStyle(fontWeight: current ? FontWeight.w800 : FontWeight.w500, color: done ? BColors.ink : BColors.muted),
          ),
        ),
      ],
    ),
  );
}
