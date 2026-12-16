import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';
import '../customer/auth.dart';
import '../customer/profile.dart';
import '../data/mock.dart';
import '../widgets/common.dart';
import '../widgets/map_view.dart';
import 'delivery.dart';

/// Byahe365 Partner app — delivery riders. Android first, iOS-ready.
class RiderApp extends StatefulWidget {
  const RiderApp({super.key});
  @override
  State<RiderApp> createState() => _RiderAppState();
}

class _RiderAppState extends State<RiderApp> {
  int step = 0; // 0 login, 1 location notice, 2 app
  @override
  Widget build(BuildContext context) {
    if (step == 0) {
      return LoginScreen(appName: 'Byahe365 Partner', partner: true, roleNote: 'For approved delivery riders.', onLogin: () => setState(() => step = 1));
    }
    if (step == 1) return LocationNoticeScreen(onDone: () => setState(() => step = 2));
    return RiderShell(onLogout: () => setState(() => step = 0));
  }
}

/// Google Play needs a clear notice BEFORE the location permission prompt.
class LocationNoticeScreen extends StatelessWidget {
  final VoidCallback onDone;
  const LocationNoticeScreen({super.key, required this.onDone});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Spacer(),
              Container(
                width: 84,
                height: 84,
                decoration: const BoxDecoration(color: BColors.mint, shape: BoxShape.circle),
                child: const Icon(Icons.my_location, size: 42, color: BColors.green),
              ),
              const SizedBox(height: 20),
              Text('Byahe365 Partner uses your location', style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 14),
              const Text(
                'We collect your location to show you nearby orders, to check your delivery route on the hex map, and to show customers where their food is. '
                'During an active delivery, we also collect location when the app is closed or not in use. A notification shows while this happens. '
                'Tracking stops when the delivery ends or when you go offline.',
                style: TextStyle(fontSize: 15, height: 1.5),
              ),
              const Spacer(),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                onPressed: onDone,
                child: const Text('Continue'),
              ),
              const SizedBox(height: 8),
              Center(
                child: TextButton(onPressed: onDone, child: const Text('Not now')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class RiderState extends ChangeNotifier {
  bool online = false;
  int deliveries = 3;
  double cash = 1245;
  double km = 14.6;
  Order? active;
  final history = <DeliveryRecord>[
    DeliveryRecord('BYH-24051', 'Kusina ni Aling Nena', 2.8, 2.9, 96, 435, 'Today 11:40'),
    DeliveryRecord('BYH-24044', 'Calapan Pares Hub', 1.9, 1.9, 100, 290, 'Today 10:15'),
    DeliveryRecord('BYH-24032', 'Mindoro Grill House', 3.6, 4.4, 81, 520, 'Today 08:55'),
  ];

  void set(VoidCallback f) {
    f();
    notifyListeners();
  }
}

class DeliveryRecord {
  final String code, restaurant, when;
  final double plannedKm, actualKm, cash;
  final int matchPct;
  DeliveryRecord(this.code, this.restaurant, this.plannedKm, this.actualKm, this.matchPct, this.cash, this.when);
}

final rider = RiderState();

class RiderShell extends StatefulWidget {
  final VoidCallback onLogout;
  const RiderShell({super.key, required this.onLogout});
  @override
  State<RiderShell> createState() => _RiderShellState();
}

class _RiderShellState extends State<RiderShell> {
  int tab = 0;
  Timer? alertTimer;

  @override
  void dispose() {
    alertTimer?.cancel();
    super.dispose();
  }

  void setOnline(bool v) {
    rider.set(() => rider.online = v);
    alertTimer?.cancel();
    if (v && rider.active == null) {
      alertTimer = Timer(const Duration(seconds: 3), () {
        if (mounted && rider.online && rider.active == null) _newOrderAlert(liveOrders.firstWhere((o) => o.status == OrderStatus.ready));
      });
    }
  }

  Future<void> _newOrderAlert(Order o) async {
    SystemSound.play(SystemSoundType.alert);
    HapticFeedback.heavyImpact();
    final grab = await showGeneralDialog<bool>(
      context: context,
      barrierDismissible: false,
      pageBuilder: (c, _, _) => NewOrderAlert(order: o),
    );
    if (grab == true && mounted) _open(o);
  }

  void _open(Order o) {
    rider.set(() => rider.active = o);
    Navigator.push(context, MaterialPageRoute(builder: (_) => DeliveryScreen(order: o))).then((_) => setState(() {}));
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      RiderHome(onOnline: setOnline, onOpen: _open),
      PoolTab(onGrab: _open),
      const RiderHistory(),
      ProfileTab(onLogout: widget.onLogout, rider: true),
    ];
    return Scaffold(
      body: pages[tab],
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.inventory_2_outlined), selectedIcon: Icon(Icons.inventory_2), label: 'Pool'),
          NavigationDestination(icon: Icon(Icons.history), label: 'History'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Profile'),
        ],
      ),
    );
  }
}

class RiderHome extends StatelessWidget {
  final void Function(bool) onOnline;
  final void Function(Order) onOpen;
  const RiderHome({super.key, required this.onOnline, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: rider,
      builder: (context, _) {
        final demand = <dynamic>[];
        for (final o in liveOrders.where((o) => o.status == OrderStatus.ready || o.status == OrderStatus.preparing)) {
          demand.add(hexGrid.cellOf(o.restaurant.location));
        }
        final busy = hexGrid.corridor(demand.cast(), 1);
        return ListView(
          padding: EdgeInsets.zero,
          children: [
            Container(
              color: rider.online ? BColors.green : BColors.ink,
              padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 16, 20, 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Logo(size: 30, white: true),
                      const SizedBox(width: 8),
                      const Pill('Partner', bg: Color(0x33FFFFFF), fg: Colors.white),
                      const Spacer(),
                      Text(
                        rider.online ? 'ONLINE' : 'OFFLINE',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, letterSpacing: 1),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Text(
                    rider.online ? 'You are online' : 'You are offline',
                    style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    rider.online ? 'Waiting for orders near you. Keep the app open.' : 'Go online to get orders in Calapan.',
                    style: const TextStyle(color: Colors.white70),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () => onOnline(!rider.online),
                      style: FilledButton.styleFrom(
                        backgroundColor: rider.online ? Colors.white : BColors.orange,
                        foregroundColor: rider.online ? BColors.green : Colors.white,
                        minimumSize: const Size.fromHeight(56),
                      ),
                      icon: Icon(rider.online ? Icons.pause_circle : Icons.power_settings_new),
                      label: Text(rider.online ? 'Go offline' : 'Go online', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (rider.active != null) ...[
                    Card(
                      color: BColors.cream,
                      child: ListTile(
                        contentPadding: const EdgeInsets.all(14),
                        leading: const Icon(Icons.delivery_dining, color: BColors.orangeText, size: 32),
                        title: Text('Active: ${rider.active!.code}', style: const TextStyle(fontWeight: FontWeight.w800)),
                        subtitle: Text('${rider.active!.restaurant.name} → ${rider.active!.dropoff.line}'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => onOpen(rider.active!),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  Row(
                    children: [
                      _Stat('Deliveries', '${rider.deliveries}', Icons.check_circle_outline),
                      const SizedBox(width: 10),
                      _Stat('Cash collected', peso(rider.cash), Icons.payments_outlined),
                      const SizedBox(width: 10),
                      _Stat('Road km', rider.km.toStringAsFixed(1), Icons.route),
                    ],
                  ),
                  const SectionTitle('Busy areas now'),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: SizedBox(
                      height: 220,
                      child: ByaheMap(
                        fit: [for (final r in restaurants) r.location],
                        hexes: [HexLayerData(busy, BColors.orange.withValues(alpha: 0.25), BColors.orange.withValues(alpha: 0.7))],
                        pins: [for (final r in restaurants) MapPin(r.location, Icons.storefront, BColors.green)],
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text('Orange hexes have orders that are ready or almost ready.', style: TextStyle(fontSize: 12, color: BColors.muted)),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Stat extends StatelessWidget {
  final String label, value;
  final IconData icon;
  const _Stat(this.label, this.value, this.icon);
  @override
  Widget build(BuildContext context) => Expanded(
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: BColors.greenLight, size: 20),
            const SizedBox(height: 8),
            FittedBox(
              child: Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            ),
            Text(label, style: const TextStyle(fontSize: 12, color: BColors.muted)),
          ],
        ),
      ),
    ),
  );
}

class NewOrderAlert extends StatelessWidget {
  final Order order;
  const NewOrderAlert({super.key, required this.order});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BColors.orangeText,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              const Icon(Icons.notifications_active, size: 80, color: Colors.white),
              const SizedBox(height: 14),
              const Text(
                'New order!',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white, fontSize: 36, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              const Text(
                'Loud sound plays, even on silent (Android high-priority channel)',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white, fontSize: 13),
              ),
              const SizedBox(height: 24),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(order.restaurant.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                      Text('to ${order.dropoff.line}', style: const TextStyle(color: BColors.muted)),
                      const Divider(height: 24),
                      InfoRow('Road route', '${order.route.km.toStringAsFixed(1)} km'),
                      InfoRow('Delivery fee', peso(order.fee)),
                      InfoRow('Collect cash', peso(order.total), bold: true, color: BColors.orangeText),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: BColors.orangeText, minimumSize: const Size.fromHeight(60)),
                child: const Text('Grab order', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text(
                  'Skip',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class PoolTab extends StatelessWidget {
  final void Function(Order) onGrab;
  const PoolTab({super.key, required this.onGrab});
  @override
  Widget build(BuildContext context) {
    final pool = liveOrders.where((o) => o.status == OrderStatus.ready || o.status == OrderStatus.preparing).toList();
    return ListenableBuilder(
      listenable: rider,
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: const Text('Order pool · Calapan')),
        body: !rider.online
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(40),
                  child: Text(
                    'Go online on Home to see the pool.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: BColors.muted),
                  ),
                ),
              )
            : ListView.separated(
                padding: const EdgeInsets.all(20),
                itemCount: pool.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (c, i) {
                  final o = pool[i];
                  final ready = o.status == OrderStatus.ready;
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(o.restaurant.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                              ),
                              ready ? const Pill('Ready', icon: Icons.check) : const Pill('Preparing', bg: BColors.cream, fg: BColors.orangeText),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text('to ${o.dropoff.line}', style: const TextStyle(color: BColors.muted, fontSize: 13)),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              Pill('${o.route.km.toStringAsFixed(1)} km road', icon: Icons.route),
                              Pill('Fee ${peso(o.fee)}', bg: BColors.cream, fg: BColors.orangeText),
                              Pill('Cash ${peso(o.total)}', icon: Icons.payments_outlined),
                            ],
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            child: OrangeButton('Grab', onPressed: ready && rider.active == null ? () => onGrab(o) : null),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class RiderHistory extends StatelessWidget {
  const RiderHistory({super.key});
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: rider,
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: const Text('History and earnings')),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(color: BColors.greenDark, borderRadius: BorderRadius.circular(18)),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Cash collected today', style: TextStyle(color: Colors.white70)),
                        Text(
                          peso(rider.cash),
                          style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '${rider.deliveries} trips',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                      ),
                      Text('${rider.km.toStringAsFixed(1)} road km', style: const TextStyle(color: Colors.white70)),
                    ],
                  ),
                ],
              ),
            ),
            const SectionTitle('Deliveries'),
            for (final d in rider.history)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  title: Text('${d.code} · ${d.restaurant}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        Text(d.when, style: const TextStyle(fontSize: 12)),
                        Pill(
                          'Route match ${d.matchPct}%',
                          bg: d.matchPct >= 90 ? BColors.mint : BColors.cream,
                          fg: d.matchPct >= 90 ? BColors.green : BColors.orangeText,
                          icon: Icons.hexagon_outlined,
                        ),
                        Pill('${d.plannedKm} → ${d.actualKm} km', icon: Icons.route),
                      ],
                    ),
                  ),
                  trailing: Text(
                    peso(d.cash),
                    style: const TextStyle(fontWeight: FontWeight.w800, color: BColors.orangeText),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
