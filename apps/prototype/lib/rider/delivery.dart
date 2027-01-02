import 'dart:async';
import 'dart:math' as math;

import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../widgets/chat.dart';
import '../data/mock.dart';
import '../geo/geo.dart';
import '../geo/roads.dart';
import '../widgets/map_view.dart';
import '../widgets/shell.dart';
import '../widgets/ui.dart';
import 'rider_app.dart';

enum Phase { confirm, toPickup, onTheWay, arrived, done }

/// One delivery run. Kept outside the page so it survives tab switches.
class DeliverySession extends ChangeNotifier {
  final Order order;
  Phase phase = Phase.confirm;
  late final List<RouteOption> options;
  int sel = 0;
  double t = 0;
  final actual = <LatLng>[];
  int devTick = -1; // >= 0 while a wrong turn is simulated
  int maxOff = 0;
  Timer? timer;
  late List<Hex> planned;
  late Set<Hex> corridor;

  DeliverySession(this.order) {
    order.rider ??= 'Ramon C.';
    options = RoadNet.I.routes(order.restaurant.location, order.dropoff.pin);
    _setPlan();
  }

  RouteOption get route => options[sel];

  void _setPlan() {
    planned = hexGrid.cellsAlong(route.points);
    corridor = hexGrid.corridor(planned, 1);
  }

  void choose(int i) {
    sel = i;
    _setPlan();
    notifyListeners();
  }

  void go(Phase p) {
    phase = p;
    if (p == Phase.onTheWay) _drive();
    notifyListeners();
  }

  LatLng position() {
    final base = pointAlong(route.points, t);
    if (devTick < 0) return base;
    final a = Proj.toXY(base);
    final off =
        math.sin(devTick / 40 * math.pi) *
        800; // wrong turn: up to ~4 hexes south
    return Proj.toLatLng(a.x, a.y - off);
  }

  void wrongTurn() {
    devTick = 0;
    notifyListeners();
  }

  void _drive() {
    actual
      ..clear()
      ..add(route.points.first);
    timer = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (devTick >= 0) {
        devTick++;
        t += 0.003;
        if (devTick > 40) devTick = -1;
      } else {
        t += 0.011;
      }
      final p = position();
      actual.add(p);
      maxOff = math.max(maxOff, hexGrid.offRouteBy(p, planned));
      if (t >= 1) {
        t = 1;
        timer?.cancel();
        phase = Phase.arrived;
      }
      notifyListeners();
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }
}

DeliverySession? _session;

DeliverySession? sessionFor(Order? o) {
  if (o == null) return null;
  if (_session?.order != o) {
    _session?.dispose();
    _session = DeliverySession(o);
  }
  return _session;
}

const _titles = {
  Phase.confirm: 'Confirm the Road Route',
  Phase.toPickup: 'Head to Restaurant',
  Phase.onTheWay: 'Deliver to Customer',
  Phase.arrived: 'Collect Cash',
  Phase.done: 'Delivered',
};

/// React RiderDeliveryPage, plus the agreed route confirmation and hex tracking.
class RiderDeliveryPage extends StatelessWidget {
  const RiderDeliveryPage({super.key});

  @override
  Widget build(BuildContext context) {
    return rShell(
      context,
      active: 2,
      child: ListenableBuilder(
        listenable: rider,
        builder: (context, _) {
          final s = sessionFor(rider.active);
          if (s == null) return _empty(context);
          return ListenableBuilder(
            listenable: s,
            builder: (context, _) => _body(context, s),
          );
        },
      ),
    );
  }

  Widget _empty(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const IconTile(FA.truckFast, size: 72, iconSize: 28, radius: 20),
          const SizedBox(height: 16),
          Text('No active delivery', style: ts(16, w: w8)),
          const SizedBox(height: 6),
          Text(
            'Grab an order from the pool to start.',
            style: ts(13, color: BColors.s500),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: 200,
            child: GreenButton(
              'View Offers',
              height: 46,
              onTap: () => Navigator.of(context).pushAndRemoveUntil(
                instant(const RiderPoolPage()),
                (r) => false,
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _body(BuildContext context, DeliverySession s) {
    final o = s.order;
    final moving =
        s.phase == Phase.onTheWay ||
        s.phase == Phase.arrived ||
        s.phase == Phase.done;
    final pos = moving ? s.position() : o.restaurant.location;
    final off = s.phase == Phase.onTheWay
        ? hexGrid.offRouteBy(pos, s.planned)
        : 0;
    final visited = s.actual.length > 1
        ? hexGrid.cellsAlong(s.actual)
        : <Hex>[];
    final inCorr = visited.where(s.corridor.contains).length;
    final match = visited.isEmpty
        ? 100
        : (inCorr * 100 / visited.length).round();
    final offCells = visited.where((h) => !s.corridor.contains(h)).toList();
    final step = Phase.values.indexOf(s.phase).clamp(0, 3);

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(16, 22, 16, 18),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [BColors.green, BColors.sidebarEnd],
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'ACTIVE DELIVERY · ${o.code}',
                style: ts(11, w: w7, color: const Color(0x99FFFFFF), ls: 0.6),
              ),
              const SizedBox(height: 4),
              Text(
                _titles[s.phase]!,
                style: ts(18, w: w9, color: Colors.white),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  for (var i = 0; i < 4; i++) ...[
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i <= step
                            ? BColors.orange
                            : const Color(0x4DFFFFFF),
                      ),
                    ),
                    if (i < 3)
                      Container(
                        width: 28,
                        height: 2,
                        margin: const EdgeInsets.symmetric(horizontal: 6),
                        color: i < step
                            ? BColors.orange
                            : const Color(0x33FFFFFF),
                      ),
                  ],
                ],
              ),
            ],
          ),
        ),
        SizedBox(
          height: 270,
          child: Stack(
            children: [
              ByaheMap(
                key: ValueKey('map-${s.sel}-${s.phase == Phase.confirm}'),
                fit: [for (final r in s.options) ...r.points],
                routes: s.phase == Phase.confirm ? s.options : [s.route],
                selectedRoute: s.phase == Phase.confirm ? s.sel : 0,
                straightLine: s.phase == Phase.confirm
                    ? [o.restaurant.location, o.dropoff.pin]
                    : null,
                traveled: s.actual.length > 1 ? s.actual : null,
                hexes: [
                  HexLayerData(
                    s.planned,
                    BColors.green.withValues(alpha: 0.14),
                    BColors.green.withValues(alpha: 0.5),
                  ),
                  if (visited.isNotEmpty)
                    HexLayerData(
                      visited.where(s.corridor.contains),
                      BColors.orange.withValues(alpha: 0.25),
                      BColors.orange.withValues(alpha: 0.7),
                    ),
                  if (offCells.isNotEmpty)
                    HexLayerData(
                      offCells,
                      BColors.danger.withValues(alpha: 0.30),
                      BColors.danger,
                    ),
                ],
                pins: [
                  MapPin(
                    o.restaurant.location,
                    o.isParcel ? Icons.inventory_2 : Icons.storefront,
                    BColors.orangeDeep,
                  ),
                  MapPin(o.dropoff.pin, Icons.home, BColors.green),
                  if (moving) MapPin(pos, Icons.two_wheeler, BColors.s900),
                ],
              ),
              if (off >= 2)
                Positioned(
                  top: 10,
                  left: 10,
                  right: 10,
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFDC2626),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        fa(
                          FA.triangleExclamation,
                          size: 15,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Off route by $off hexes. Go back to the confirmed route. Admin can see this.',
                            style: ts(12, w: w7, color: Colors.white),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              Positioned(
                right: 10,
                bottom: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Hex = ${FareConfig.hexSize}',
                    style: ts(10, w: w7, color: BColors.s600),
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (s.phase == Phase.confirm) ..._confirm(s),
              if (s.phase != Phase.confirm) ...[
                _stopCard(
                  o.isParcel ? FA.boxOpen : FA.store,
                  BColors.green,
                  o.isParcel ? 'Parcel pickup' : 'Pickup',
                  o.pickupName,
                  o.pickupLine,
                  done: moving,
                ),
                const SizedBox(height: 12),
                _stopCard(
                  FA.locationDot,
                  BColors.orangeText,
                  'Dropoff',
                  o.customer == 'You' ? 'Juan D.' : o.customer,
                  o.dropoff.line,
                  chat: o,
                ),
                const SizedBox(height: 12),
                _orderCard(s, visited, match),
                const SizedBox(height: 14),
              ],
              ..._action(context, s, visited, match),
            ],
          ),
        ),
        navGap,
      ],
    );
  }

  List<Widget> _confirm(DeliverySession s) {
    final o = s.order;
    return [
      Box(
        color: const Color(0xFFFFF7ED),
        border: const Color(0xFFFED7AA),
        shadow: const [],
        radius: 12,
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            fa(FA.route, size: 14, color: BColors.orangeText),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Straight line is ${(straightMeters(o.restaurant.location, o.dropoff.pin) / 1000).toStringAsFixed(2)} km. '
                'The fee always uses the CHEAPEST road route (${peso(o.fee - (o.parcel?.sizeFee ?? 0))}). '
                'Confirm the road you will drive; the hex check follows it.',
                style: ts(12, color: const Color(0xFF9A3412), h: 1.5),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      for (var i = 0; i < s.options.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Box(
            onTap: () => s.choose(i),
            color: s.sel == i
                ? BColors.green.withValues(alpha: 0.05)
                : Colors.white,
            border: s.sel == i ? BColors.green : BColors.s200,
            shadow: const [],
            radius: 14,
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                fa(
                  s.sel == i ? FA.solidCircleDot : FA.circle,
                  size: 16,
                  color: s.sel == i ? BColors.green : BColors.s300,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.options[i].label, style: ts(14, w: w8)),
                      const SizedBox(height: 2),
                      Text(
                        '${s.options[i].km.toStringAsFixed(2)} km · ${s.options[i].minutes} min · ${hexGrid.cellsAlong(s.options[i].points).length} hexes',
                        style: ts(12, color: BColors.s500),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (i == 0) ...[
                      Text(
                        peso(FareConfig.deliveryFee(s.options[0].km)),
                        style: ts(15, w: w9, color: BColors.orangeText),
                      ),
                      Text('fee basis', style: ts(10, color: BColors.s400)),
                    ] else ...[
                      Text(
                        '+${(s.options[i].km - s.options[0].km).toStringAsFixed(2)} km',
                        style: ts(13, w: w8, color: BColors.s500),
                      ),
                      Text('same fee', style: ts(10, color: BColors.s400)),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      const SizedBox(height: 4),
    ];
  }

  Widget _stopCard(
    FaIconData icon,
    Color c,
    String label,
    String title,
    String sub, {
    Order? chat,
    bool done = false,
  }) => Box(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            IconTile(icon, color: c, size: 30, iconSize: 12, radius: 8),
            const SizedBox(width: 10),
            Text(
              label.toUpperCase(),
              style: ts(12, w: w7, color: BColors.s500, ls: 0.6),
            ),
            const Spacer(),
            if (done)
              const Chip2(
                'DONE',
                bg: Color(0xFFF0FDF4),
                fg: Color(0xFF16A34A),
                size: 9,
              ),
          ],
        ),
        const SizedBox(height: 12),
        Text(title, style: ts(15, w: w8)),
        const SizedBox(height: 3),
        Text(sub, style: ts(13, color: BColors.s500)),
        if (chat != null) ...[
          const SizedBox(height: 12),
          ChatCallButtons(chat, ChatSide.rider),
        ],
      ],
    ),
  );

  Widget _orderCard(DeliverySession s, List<Hex> visited, int match) => Box(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          s.order.isParcel ? 'PARCEL' : 'ORDER',
          style: ts(12, w: w7, color: BColors.s500, ls: 0.6),
        ),
        const SizedBox(height: 10),
        Text(s.order.itemsText, style: ts(14, color: BColors.s700)),
        const SizedBox(height: 12),
        Row(
          children: [
            fa(FA.route, size: 12, color: BColors.blue),
            const SizedBox(width: 5),
            Text(
              '${s.route.km.toStringAsFixed(1)} km',
              style: ts(13, w: w8, color: BColors.blue),
            ),
            const SizedBox(width: 14),
            fa(FA.solidClock, size: 12, color: BColors.orangeText),
            const SizedBox(width: 5),
            Text(
              '~${s.route.minutes}m',
              style: ts(13, w: w8, color: BColors.orangeText),
            ),
            const Spacer(),
            Text(
              '${peso(FareConfig.deliveryFee(s.options.first.km))}.00',
              style: ts(15, w: w9, color: BColors.orangeText),
            ),
          ],
        ),
        if (s.phase != Phase.toPickup) ...[
          const Divider(height: 24, color: BColors.s100),
          Row(
            children: [
              _mini('Hexes passed', '${visited.length}/${s.planned.length}'),
              _mini('Route match', '$match%', warn: match < 90),
              _mini('Cash to collect', peso(s.order.total)),
            ],
          ),
        ],
      ],
    ),
  );

  Widget _mini(String l, String v, {bool warn = false}) => Expanded(
    child: Column(
      children: [
        Text(
          v,
          style: ts(
            15,
            w: w9,
            color: warn ? const Color(0xFFDC2626) : BColors.s900,
          ),
        ),
        Text(l, style: ts(10, color: BColors.s400)),
      ],
    ),
  );

  List<Widget> _action(
    BuildContext context,
    DeliverySession s,
    List<Hex> visited,
    int match,
  ) {
    final o = s.order;
    switch (s.phase) {
      case Phase.confirm:
        return [
          GreenButton(
            'Confirm Route',
            icon: FA.solidCircleCheck,
            height: 56,
            onTap: () => s.go(Phase.toPickup),
          ),
        ];
      case Phase.toPickup:
        return [
          GreenButton(
            'Picked Up — On My Way',
            icon: FA.bagShopping,
            height: 56,
            onTap: () => s.go(Phase.onTheWay),
          ),
        ];
      case Phase.onTheWay:
        return [
          OutlinedButton.icon(
            onPressed: s.devTick >= 0 ? null : s.wrongTurn,
            icon: fa(FA.shuffle, size: 13, color: BColors.s600),
            label: Text(
              'Prototype: simulate a wrong turn',
              style: ts(13, w: w7, color: BColors.s600),
            ),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(46),
              side: const BorderSide(color: BColors.s200, width: 1.5),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'GPS every 5 s during delivery, saved as hex cells. Red hexes are outside the allowed corridor (1 hex each side).',
            style: ts(11, color: BColors.s400, h: 1.5),
          ),
        ];
      case Phase.arrived:
        return [
          GreenButton(
            'Cash Collected · ${peso(o.total)}',
            icon: FA.moneyBillWave,
            height: 56,
            gradient: orangeGrad,
            onTap: () {
              rider.set(() {
                rider.total++;
                rider.history.insert(
                  0,
                  DeliveryRecord(
                    o.code,
                    o.title,
                    o.dropoff.line.replaceAll(', Oriental Mindoro', ''),
                    double.parse(s.route.km.toStringAsFixed(1)),
                    double.parse(
                      (pathMeters(s.actual) / 1000).toStringAsFixed(1),
                    ),
                    match,
                    FareConfig.deliveryFee(s.options.first.km),
                    'Just now',
                  ),
                );
              });
              o.status = OrderStatus.delivered;
              s.go(Phase.done);
            },
          ),
        ];
      case Phase.done:
        return [
          Box(
            color: const Color(0xFFF0FDF4),
            border: const Color(0xFFBBF7D0),
            shadow: const [],
            child: Row(
              children: [
                fa(
                  FA.solidCircleCheck,
                  size: 18,
                  color: const Color(0xFF16A34A),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Delivered. Route match $match%${s.maxOff >= 2 ? ', max ${s.maxOff} hexes off' : ''}.',
                    style: ts(13, w: w7, color: const Color(0xFF166534)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          GreenButton(
            'Back to Dashboard',
            onTap: () {
              rider.set(() => rider.active = null);
              Navigator.of(context).pushAndRemoveUntil(
                instant(const RiderHomePage()),
                (r) => false,
              );
            },
          ),
        ];
    }
  }
}
