import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';
import '../data/mock.dart';
import '../widgets/common.dart';
import '../widgets/map_view.dart';
import 'web_shell.dart';

final _shop = restaurants[0];

class MerchantPortal extends StatefulWidget {
  final VoidCallback onLogout;
  const MerchantPortal({super.key, required this.onLogout});
  @override
  State<MerchantPortal> createState() => _MerchantPortalState();
}

class _MerchantPortalState extends State<MerchantPortal> {
  bool soundOn = false;
  Order? incoming;
  Timer? t;

  List<Order> get mine => liveOrders.where((o) => o.restaurant == _shop).toList();

  @override
  void initState() {
    super.initState();
    t = Timer(const Duration(seconds: 4), () {
      if (!mounted) return;
      final o = makeOrder('BYH-24083', 'Rhea G.', _shop, addresses[1], [CartLine(_shop.menu[1], 2), CartLine(_shop.menu[4], 1)], 0, OrderStatus.pending);
      liveOrders.insert(0, o);
      setState(() => incoming = o);
      if (soundOn) SystemSound.play(SystemSoundType.alert);
    });
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  void _act(Order o, OrderStatus s) => setState(() {
    o.status = s;
    if (incoming == o) incoming = null;
  });

  @override
  Widget build(BuildContext context) {
    final newCount = mine.where((o) => o.status == OrderStatus.pending).length;
    return Stack(
      children: [
        WebShell(
          roleLabel: 'Merchant · ${_shop.name}',
          userName: 'Nena R.',
          onLogout: widget.onLogout,
          topBanner: soundOn
              ? null
              : Material(
                  color: BColors.cream,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                    child: Row(
                      children: [
                        const Icon(Icons.volume_off, color: BColors.orangeText),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'Turn on sound so you never miss a new order. The browser needs one click first.',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        FilledButton(
                          onPressed: () => setState(() => soundOn = true),
                          style: FilledButton.styleFrom(backgroundColor: BColors.orange, minimumSize: const Size(120, 42)),
                          child: const Text('Turn on sound'),
                        ),
                      ],
                    ),
                  ),
                ),
          items: [
            NavItem(
              'Orders',
              Icons.receipt_long,
              () => _OrdersBoard(orders: mine, onAct: _act),
              badge: newCount,
            ),
            NavItem('Menu', Icons.restaurant_menu, () => const _MenuPage()),
            NavItem('Restaurant', Icons.storefront, () => const _RestaurantPage()),
            NavItem('Dashboard', Icons.insights, () => _Dashboard(orders: mine)),
          ],
        ),
        if (incoming != null)
          Positioned.fill(
            child: Container(
              color: Colors.black45,
              alignment: Alignment.center,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Card(
                  margin: const EdgeInsets.all(20),
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.notifications_active, color: BColors.orange, size: 36),
                            const SizedBox(width: 10),
                            const Expanded(
                              child: Text('New order!', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
                            ),
                            Pill(
                              soundOn ? 'Sound playing' : 'Sound off',
                              icon: soundOn ? Icons.volume_up : Icons.volume_off,
                              bg: BColors.cream,
                              fg: BColors.orangeText,
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text('${incoming!.code} · ${incoming!.customer}', style: const TextStyle(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 6),
                        for (final l in incoming!.lines) Text('${l.qty}× ${l.item.name}'),
                        const Divider(height: 24),
                        InfoRow('Food total (cash)', peso(incoming!.subtotal), bold: true),
                        const SizedBox(height: 6),
                        const Text(
                          'The sound repeats until you accept or reject. Admin is alerted after 3 minutes.',
                          style: TextStyle(fontSize: 12, color: BColors.muted),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(onPressed: () => _act(incoming!, OrderStatus.cancelled), child: const Text('Reject')),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              flex: 2,
                              child: FilledButton(onPressed: () => _act(incoming!, OrderStatus.preparing), child: const Text('Accept and prepare')),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _OrdersBoard extends StatelessWidget {
  final List<Order> orders;
  final void Function(Order, OrderStatus) onAct;
  const _OrdersBoard({required this.orders, required this.onAct});

  @override
  Widget build(BuildContext context) {
    final cols = [
      ('New', OrderStatus.pending, BColors.orange),
      ('Preparing', OrderStatus.preparing, BColors.greenLight),
      ('Ready for rider', OrderStatus.ready, BColors.green),
    ];
    return ListView(
      children: [
        const PageHeader('Orders', sub: 'Today · cash on delivery only'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: LayoutBuilder(
            builder: (c, k) {
              final narrow = k.maxWidth < 760;
              final children = [
                for (final col in cols)
                  _Column(
                    title: col.$1,
                    color: col.$3,
                    orders: orders.where((o) => o.status == col.$2 || (col.$2 == OrderStatus.preparing && o.status == OrderStatus.accepted)).toList(),
                    onAct: onAct,
                  ),
              ];
              return narrow
                  ? Column(
                      children: [for (final w in children) Padding(padding: const EdgeInsets.only(bottom: 14), child: w)],
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final w in children)
                          Expanded(
                            child: Padding(padding: const EdgeInsets.only(right: 14), child: w),
                          ),
                      ],
                    );
            },
          ),
        ),
      ],
    );
  }
}

class _Column extends StatelessWidget {
  final String title;
  final Color color;
  final List<Order> orders;
  final void Function(Order, OrderStatus) onAct;
  const _Column({required this.title, required this.color, required this.orders, required this.onAct});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: const Color(0xFFF3F6F5), borderRadius: BorderRadius.circular(18)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Text('$title (${orders.length})', style: const TextStyle(fontWeight: FontWeight.w800)),
          ],
        ),
        const SizedBox(height: 10),
        if (orders.isEmpty)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Nothing here',
              textAlign: TextAlign.center,
              style: TextStyle(color: BColors.muted),
            ),
          ),
        for (final o in orders)
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(o.code, style: const TextStyle(fontWeight: FontWeight.w800)),
                      ),
                      Text(
                        '${o.ageMin} min',
                        style: TextStyle(color: o.ageMin > 15 ? BColors.danger : BColors.muted, fontWeight: FontWeight.w700, fontSize: 12),
                      ),
                    ],
                  ),
                  Text(o.customer, style: const TextStyle(color: BColors.muted, fontSize: 13)),
                  const SizedBox(height: 6),
                  Text(o.itemsText, style: const TextStyle(fontSize: 13)),
                  const SizedBox(height: 6),
                  Text(
                    peso(o.subtotal),
                    style: const TextStyle(fontWeight: FontWeight.w800, color: BColors.orangeText),
                  ),
                  const SizedBox(height: 10),
                  if (o.status == OrderStatus.pending)
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => onAct(o, OrderStatus.cancelled),
                            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 42)),
                            child: const Text('Reject'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton(
                            onPressed: () => onAct(o, OrderStatus.preparing),
                            style: FilledButton.styleFrom(minimumSize: const Size(0, 42)),
                            child: const Text('Accept'),
                          ),
                        ),
                      ],
                    )
                  else if (o.status == OrderStatus.preparing || o.status == OrderStatus.accepted)
                    FilledButton(
                      onPressed: () => onAct(o, OrderStatus.ready),
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(42)),
                      child: const Text('Mark ready'),
                    )
                  else
                    const Pill('Waiting for rider', icon: Icons.two_wheeler),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}

class _MenuPage extends StatefulWidget {
  const _MenuPage();
  @override
  State<_MenuPage> createState() => _MenuPageState();
}

class _MenuPageState extends State<_MenuPage> {
  @override
  Widget build(BuildContext context) {
    final cats = _shop.menu.map((m) => m.category).toSet();
    return ListView(
      children: [
        PageHeader(
          'Menu',
          sub: '${_shop.menu.length} items',
          actions: [FilledButton.icon(onPressed: () => toast(context, 'Opens the add item form'), icon: const Icon(Icons.add), label: const Text('Add item'))],
        ),
        for (final c in cats)
          Padding(
            padding: const EdgeInsets.fromLTRB(28, 0, 28, 18),
            child: Card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(c, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  ),
                  const Divider(),
                  for (final m in _shop.menu.where((m) => m.category == c))
                    ListTile(
                      leading: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(color: _shop.tint, borderRadius: BorderRadius.circular(10)),
                        child: Icon(_shop.icon, color: BColors.greenDark),
                      ),
                      title: Text(m.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text(m.desc),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            peso(m.price),
                            style: const TextStyle(fontWeight: FontWeight.w800, color: BColors.orangeText),
                          ),
                          const SizedBox(width: 14),
                          Switch(value: m.available, onChanged: (v) => setState(() => m.available = v)),
                          IconButton(onPressed: () => toast(context, 'Opens the edit form'), icon: const Icon(Icons.edit_outlined)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _RestaurantPage extends StatefulWidget {
  const _RestaurantPage();
  @override
  State<_RestaurantPage> createState() => _RestaurantPageState();
}

class _RestaurantPageState extends State<_RestaurantPage> {
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.only(bottom: 30),
    children: [
      const PageHeader('Restaurant', sub: 'What customers see in the app'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _shop.open,
                  onChanged: (v) => setState(() => _shop.open = v),
                  title: Text(_shop.open ? 'Open now' : 'Closed', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                  subtitle: const Text('Customers can order only when open'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  initialValue: _shop.name,
                  decoration: const InputDecoration(labelText: 'Name'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  initialValue: _shop.cuisine,
                  decoration: const InputDecoration(labelText: 'Cuisine'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  initialValue: 'J.P. Rizal St., Brgy. San Vicente, Calapan City',
                  decoration: const InputDecoration(labelText: 'Address'),
                ),
                const SizedBox(height: 12),
                const Text('Pickup pin (riders go here)', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: SizedBox(
                    height: 220,
                    child: ByaheMap(
                      fit: [_shop.location],
                      padding: const EdgeInsets.all(160),
                      pins: [MapPin(_shop.location, Icons.storefront, BColors.orangeDeep)],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(onPressed: () => toast(context, 'Saved'), child: const Text('Save changes')),
                ),
              ],
            ),
          ),
        ),
      ),
    ],
  );
}

class _Dashboard extends StatelessWidget {
  final List<Order> orders;
  const _Dashboard({required this.orders});
  @override
  Widget build(BuildContext context) {
    const hours = [2, 5, 7, 11, 6, 3, 4, 8];
    return ListView(
      children: [
        const PageHeader('Dashboard', sub: 'Today'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              tileGrid([
                const StatTile('Orders today', '47', Icons.receipt_long),
                const StatTile('Cash sales', '₱8,940', Icons.payments_outlined, color: BColors.orangeText),
                StatTile(
                  'Open orders',
                  '${orders.where((o) => o.status != OrderStatus.delivered && o.status != OrderStatus.cancelled).length}',
                  Icons.pending_actions,
                  color: BColors.greenLight,
                ),
                const StatTile('Avg prep time', '14 min', Icons.timer_outlined),
              ]),
              const SizedBox(height: 18),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Lunch rush peaks at 12 PM', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                      const Text('Orders per hour, sample data', style: TextStyle(color: BColors.muted, fontSize: 12)),
                      const SizedBox(height: 16),
                      SizedBox(
                        height: 160,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            for (var i = 0; i < hours.length; i++)
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 6),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
                                      Text('${hours[i]}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                                      const SizedBox(height: 4),
                                      Container(
                                        height: hours[i] * 10.0,
                                        decoration: BoxDecoration(
                                          color: hours[i] == 11 ? BColors.orange : BColors.green,
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${(i + 9) > 12 ? i + 9 - 12 : i + 9}${i + 9 >= 12 ? 'p' : 'a'}',
                                        style: const TextStyle(fontSize: 11, color: BColors.muted),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
