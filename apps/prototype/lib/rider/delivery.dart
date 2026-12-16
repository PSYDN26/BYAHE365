import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:latlong2/latlong.dart';

import '../core/theme.dart';
import '../data/mock.dart';
import '../geo/geo.dart';
import '../geo/roads.dart';
import '../widgets/common.dart';
import '../widgets/map_view.dart';
import 'rider_app.dart';

enum Phase { confirm, toPickup, onTheWay, arrived, done }

/// Delivery flow: confirm road route → pick up → hex tracking → collect cash.
class DeliveryScreen extends StatefulWidget {
  final Order order;
  const DeliveryScreen({super.key, required this.order});
  @override
  State<DeliveryScreen> createState() => _DeliveryScreenState();
}

class _DeliveryScreenState extends State<DeliveryScreen> {
  Phase phase = Phase.confirm;
  late final List<RouteOption> options;
  int sel = 0;
  double t = 0;
  final actual = <LatLng>[];
  int devTick = -1; // >=0 while a wrong turn is simulated
  int maxOff = 0;
  Timer? timer;

  RouteOption get route => options[sel];
  late List<Hex> planned;
  late Set<Hex> corridor;

  @override
  void initState() {
    super.initState();
    options = RoadNet.I.routes(widget.order.restaurant.location, widget.order.dropoff.pin);
    _setPlan();
  }

  void _setPlan() {
    planned = hexGrid.cellsAlong(route.points);
    corridor = hexGrid.corridor(planned, 1);
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  LatLng _position() {
    final base = pointAlong(route.points, t);
    if (devTick < 0) return base;
    // Wrong turn: the rider drifts south of the route, then comes back.
    final a = Proj.toXY(base);
    final off = math.sin(devTick / 40 * math.pi) * 800; // up to ~4 hexes away
    return Proj.toLatLng(a.x, a.y - off);
  }

  void _drive() {
    actual
      ..clear()
      ..add(route.points.first);
    timer = Timer.periodic(const Duration(milliseconds: 200), (_) {
      setState(() {
        if (devTick >= 0) {
          devTick++;
          t += 0.003;
          if (devTick > 40) devTick = -1;
        } else {
          t += 0.011;
        }
        final p = _position();
        actual.add(p);
        maxOff = math.max(maxOff, hexGrid.offRouteBy(p, planned));
        if (t >= 1) {
          t = 1;
          timer?.cancel();
          phase = Phase.arrived;
        }
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    final pos = phase == Phase.onTheWay || phase == Phase.arrived || phase == Phase.done ? _position() : o.restaurant.location;
    final off = phase == Phase.onTheWay ? hexGrid.offRouteBy(pos, planned) : 0;
    final visited = actual.length > 1 ? hexGrid.cellsAlong(actual) : <Hex>[];
    final inCorr = visited.where(corridor.contains).length;
    final match = visited.isEmpty ? 100 : (inCorr * 100 / visited.length).round();
    final offCells = visited.where((h) => !corridor.contains(h)).toList();

    return PopScope(
      canPop: phase == Phase.confirm || phase == Phase.done,
      child: Scaffold(
        appBar: AppBar(title: Text('${o.code} · ${_title()}')),
        body: Column(
          children: [
            Expanded(
              flex: 5,
              child: Stack(
                children: [
                  ByaheMap(
                    key: ValueKey('map-$sel-${phase == Phase.confirm}'),
                    fit: [for (final r in options) ...r.points],
                    routes: phase == Phase.confirm ? options : [route],
                    selectedRoute: phase == Phase.confirm ? sel : 0,
                    straightLine: phase == Phase.confirm ? [o.restaurant.location, o.dropoff.pin] : null,
                    traveled: actual.length > 1 ? actual : null,
                    hexes: [
                      HexLayerData(planned, BColors.green.withValues(alpha: 0.14), BColors.green.withValues(alpha: 0.5)),
                      if (visited.isNotEmpty)
                        HexLayerData(visited.where(corridor.contains), BColors.orange.withValues(alpha: 0.25), BColors.orange.withValues(alpha: 0.7)),
                      if (offCells.isNotEmpty) HexLayerData(offCells, BColors.danger.withValues(alpha: 0.30), BColors.danger),
                    ],
                    pins: [
                      MapPin(o.restaurant.location, Icons.storefront, BColors.orangeDeep),
                      MapPin(o.dropoff.pin, Icons.home, BColors.green),
                      if (phase != Phase.confirm && phase != Phase.toPickup) MapPin(pos, Icons.two_wheeler, BColors.ink),
                    ],
                  ),
                  if (off >= 2)
                    Positioned(
                      top: 10,
                      left: 10,
                      right: 10,
                      child: Material(
                        color: BColors.danger,
                        borderRadius: BorderRadius.circular(14),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              const Icon(Icons.wrong_location, color: Colors.white),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Off route by $off hexes. Go back to the confirmed route. Admin can see this.',
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    right: 10,
                    bottom: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 6)],
                      ),
                      child: Text('Hex ${FareConfig.hexSize}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(flex: 5, child: _panel(o, visited, match, off)),
          ],
        ),
      ),
    );
  }

  String _title() => const {
    Phase.confirm: 'Confirm route',
    Phase.toPickup: 'Go to restaurant',
    Phase.onTheWay: 'On the way',
    Phase.arrived: 'Arrived',
    Phase.done: 'Done',
  }[phase]!;

  Widget _panel(Order o, List<Hex> visited, int match, int off) {
    switch (phase) {
      case Phase.confirm:
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text('Choose and confirm the road route', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(
              'Straight line is ${(straightMeters(o.restaurant.location, o.dropoff.pin) / 1000).toStringAsFixed(2)} km, but the fee uses the road route you confirm.',
              style: const TextStyle(color: BColors.muted, fontSize: 13),
            ),
            const SizedBox(height: 12),
            for (var i = 0; i < options.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: InkWell(
                  onTap: () => setState(() {
                    sel = i;
                    _setPlan();
                  }),
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: sel == i ? BColors.mint : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: sel == i ? BColors.green : BColors.line, width: sel == i ? 2 : 1),
                    ),
                    child: Row(
                      children: [
                        Icon(sel == i ? Icons.radio_button_checked : Icons.radio_button_off, color: BColors.green),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(options[i].label, style: const TextStyle(fontWeight: FontWeight.w800)),
                              Text(
                                '${options[i].km.toStringAsFixed(2)} km · ${options[i].minutes} min · ${hexGrid.cellsAlong(options[i].points).length} hexes',
                                style: const TextStyle(fontSize: 13, color: BColors.muted),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          peso(FareConfig.deliveryFee(options[i].km)),
                          style: const TextStyle(fontWeight: FontWeight.w800, color: BColors.orangeText),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 6),
            FilledButton.icon(onPressed: () => setState(() => phase = Phase.toPickup), icon: const Icon(Icons.check), label: const Text('Confirm route')),
          ],
        );
      case Phase.toPickup:
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(o.restaurant.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text('Order: ${o.itemsText}', style: const TextStyle(color: BColors.muted)),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: BColors.mint, borderRadius: BorderRadius.circular(14)),
              child: Text(
                'Route confirmed: ${route.label}, ${route.km.toStringAsFixed(2)} km, ${planned.length} hexes. Fee ${peso(FareConfig.deliveryFee(route.km))}.',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () {
                setState(() => phase = Phase.onTheWay);
                _drive();
              },
              icon: const Icon(Icons.inventory_2),
              label: const Text('Picked up the order'),
            ),
          ],
        );
      case Phase.onTheWay:
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                _Mini('Done', '${(pathMeters(actual) / 1000).toStringAsFixed(2)} km'),
                _Mini('Hexes passed', '${visited.length}/${planned.length}'),
                _Mini('Route match', '$match%', warn: match < 90),
              ],
            ),
            const SizedBox(height: 12),
            LinearProgressIndicator(value: t, minHeight: 8, borderRadius: BorderRadius.circular(8), color: BColors.orange, backgroundColor: BColors.cream),
            const SizedBox(height: 12),
            Text('Drop-off: ${o.dropoff.line}', style: const TextStyle(fontWeight: FontWeight.w700)),
            Text(
              'Collect ${peso(o.total)} cash',
              style: const TextStyle(color: BColors.orangeText, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: devTick >= 0 ? null : () => setState(() => devTick = 0),
              icon: const Icon(Icons.alt_route),
              label: const Text('Prototype: simulate a wrong turn'),
            ),
            const SizedBox(height: 6),
            const Text(
              'GPS every 5 s during delivery → saved as hex cells. Red hexes are outside the allowed corridor (1 hex each side).',
              style: TextStyle(fontSize: 12, color: BColors.muted),
            ),
          ],
        );
      case Phase.arrived:
      case Phase.done:
        final fee = FareConfig.deliveryFee(route.km);
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              phase == Phase.done ? 'Delivered. Salamat!' : 'Collect cash from the customer',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            InfoRow('Confirmed route', '${route.km.toStringAsFixed(2)} km · ${planned.length} hexes'),
            InfoRow('Actual GPS trail', '${(pathMeters(actual) / 1000).toStringAsFixed(2)} km · ${visited.length} hexes'),
            InfoRow('Route match', '$match%${maxOff >= 2 ? ' · max $maxOff hexes off' : ''}', color: match < 90 ? BColors.orangeText : BColors.green),
            InfoRow('Delivery fee (confirmed route)', peso(fee)),
            const Divider(height: 20),
            InfoRow('Cash to collect', peso(o.total), bold: true, color: BColors.orangeText),
            const SizedBox(height: 12),
            if (phase == Phase.arrived)
              OrangeButton(
                'Cash collected · Delivered',
                icon: Icons.payments,
                onPressed: () {
                  rider.set(() {
                    rider.deliveries++;
                    rider.cash += o.total;
                    rider.km += pathMeters(actual) / 1000;
                    rider.history.insert(
                      0,
                      DeliveryRecord(
                        o.code,
                        o.restaurant.name,
                        double.parse(route.km.toStringAsFixed(1)),
                        double.parse((pathMeters(actual) / 1000).toStringAsFixed(1)),
                        match,
                        o.total,
                        'Just now',
                      ),
                    );
                    rider.active = null;
                  });
                  o.status = OrderStatus.delivered;
                  setState(() => phase = Phase.done);
                },
              )
            else
              FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Back to home')),
          ],
        );
    }
  }
}

class _Mini extends StatelessWidget {
  final String label, value;
  final bool warn;
  const _Mini(this.label, this.value, {this.warn = false});
  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      children: [
        Text(
          value,
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: warn ? BColors.danger : BColors.ink),
        ),
        Text(label, style: const TextStyle(fontSize: 12, color: BColors.muted)),
      ],
    ),
  );
}
