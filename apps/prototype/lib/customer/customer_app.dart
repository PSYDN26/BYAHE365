import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../data/mock.dart';
import '../widgets/common.dart';
import 'auth.dart';
import 'food.dart';
import 'profile.dart';
import 'tracking.dart';

/// Byahe365 customer app (Android + iOS).
class CustomerApp extends StatefulWidget {
  const CustomerApp({super.key});
  @override
  State<CustomerApp> createState() => _CustomerAppState();
}

class _CustomerAppState extends State<CustomerApp> {
  bool loggedIn = false;
  @override
  Widget build(BuildContext context) {
    if (!loggedIn) {
      return LoginScreen(appName: 'Byahe365', roleNote: 'Order food in Calapan. Pay cash on delivery.', onLogin: () => setState(() => loggedIn = true));
    }
    return CustomerShell(onLogout: () => setState(() => loggedIn = false));
  }
}

class CustomerShell extends StatefulWidget {
  final VoidCallback onLogout;
  const CustomerShell({super.key, required this.onLogout});
  @override
  State<CustomerShell> createState() => CustomerShellState();
}

class CustomerShellState extends State<CustomerShell> {
  int tab = 0;
  void go(int i) => setState(() => tab = i);

  @override
  Widget build(BuildContext context) {
    final unread = customerInbox.where((n) => !n.read).length;
    final pages = [HomeTab(onTab: go), const FoodListScreen(), const OrdersTab(), const InboxTab(), ProfileTab(onLogout: widget.onLogout)];
    return Scaffold(
      body: pages[tab],
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: go,
        destinations: [
          const NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
          const NavigationDestination(icon: Icon(Icons.restaurant_outlined), selectedIcon: Icon(Icons.restaurant), label: 'Food'),
          const NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'Orders'),
          NavigationDestination(
            icon: Badge(isLabelVisible: unread > 0, label: Text('$unread'), child: const Icon(Icons.notifications_outlined)),
            selectedIcon: const Icon(Icons.notifications),
            label: 'Inbox',
          ),
          const NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Profile'),
        ],
      ),
    );
  }
}

class HomeTab extends StatelessWidget {
  final void Function(int) onTab;
  const HomeTab({super.key, required this.onTab});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: activeOrder,
      builder: (context, _) => CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Container(
              color: BColors.green,
              padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 16, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Logo(size: 34, white: true),
                      const Spacer(),
                      IconButton(
                        onPressed: () => onTab(3),
                        icon: const Icon(Icons.notifications_none, color: Colors.white),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Magandang araw, Juan!',
                    style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Ano ang gusto mong kainin?',
                    style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800, height: 1.15),
                  ),
                  const SizedBox(height: 16),
                  GestureDetector(
                    onTap: () => onTab(1),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
                      child: Row(
                        children: [
                          const Icon(Icons.search, color: BColors.muted),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Text('Search food or restaurant', style: TextStyle(color: BColors.muted)),
                          ),
                          FilledButton(
                            onPressed: () => onTab(1),
                            style: FilledButton.styleFrom(backgroundColor: BColors.orange, minimumSize: const Size(90, 44)),
                            child: const Text('Search', style: TextStyle(fontWeight: FontWeight.w800)),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Icon(Icons.location_on, color: Colors.white70, size: 16),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          'Deliver to ${cart.address.label} · ${cart.address.line}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white70, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            sliver: SliverList.list(
              children: [
                if (activeOrder.order != null) ...[const SizedBox(height: 16), _ActiveOrderBanner(order: activeOrder.order!)],
                const SectionTitle('Services'),
                Row(
                  children: [
                    _Service('Food', Icons.restaurant, true, () => onTab(1)),
                    _Service('Rides', Icons.two_wheeler, false, null),
                    _Service('Tickets', Icons.confirmation_number, false, null),
                    _Service('Tours', Icons.landscape, false, null),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: BColors.cream, borderRadius: BorderRadius.circular(18)),
                  child: const Row(
                    children: [
                      Icon(Icons.payments_outlined, color: BColors.orangeText, size: 34),
                      SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Cash on delivery', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                            Text(
                              'Pay the rider when your food arrives. The fee uses the real road distance.',
                              style: TextStyle(color: BColors.muted, fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                SectionTitle(
                  'Near you',
                  trailing: TextButton(onPressed: () => onTab(1), child: const Text('See all')),
                ),
                for (final r in restaurants.take(3)) ...[RestaurantCard(r), const SizedBox(height: 12)],
                const SizedBox(height: 20),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Service extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool live;
  final VoidCallback? onTap;
  const _Service(this.label, this.icon, this.live, this.onTap);
  @override
  Widget build(BuildContext context) => Expanded(
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap ?? () => toast(context, '$label comes after the MVP.', icon: Icons.schedule),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(color: live ? BColors.mint : const Color(0xFFF1F3F2), borderRadius: BorderRadius.circular(18)),
              child: Icon(icon, color: live ? BColors.green : const Color(0xFFA9B4B2), size: 28),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: live ? BColors.ink : BColors.muted),
            ),
            if (!live) const Text('Soon', style: TextStyle(fontSize: 11, color: BColors.muted)),
          ],
        ),
      ),
    ),
  );
}

class _ActiveOrderBanner extends StatelessWidget {
  final Order order;
  const _ActiveOrderBanner({required this.order});
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TrackingScreen(order: order))),
    borderRadius: BorderRadius.circular(18),
    child: Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: BColors.greenDark, borderRadius: BorderRadius.circular(18)),
      child: Row(
        children: [
          const Icon(Icons.delivery_dining, color: Colors.white, size: 30),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  order.status.label,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                ),
                Text('${order.code} · ${order.restaurant.name}', style: const TextStyle(color: Colors.white70, fontSize: 13)),
              ],
            ),
          ),
          const Text(
            'Track',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
          ),
          const Icon(Icons.chevron_right, color: Colors.white),
        ],
      ),
    ),
  );
}

class OrdersTab extends StatelessWidget {
  const OrdersTab({super.key});
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: activeOrder,
      builder: (context, _) {
        final all = [if (activeOrder.order != null) activeOrder.order!, ...pastOrders];
        return Scaffold(
          appBar: AppBar(title: const Text('My orders')),
          body: all.isEmpty
              ? const Center(child: Text('No orders yet'))
              : ListView.separated(
                  padding: const EdgeInsets.all(20),
                  itemCount: all.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (c, i) {
                    final o = all[i];
                    return Card(
                      child: ListTile(
                        contentPadding: const EdgeInsets.all(14),
                        leading: CircleAvatar(
                          backgroundColor: o.restaurant.tint,
                          child: Icon(o.restaurant.icon, color: BColors.greenDark),
                        ),
                        title: Text(o.restaurant.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${o.code} · ${o.itemsText}', maxLines: 1, overflow: TextOverflow.ellipsis),
                              const SizedBox(height: 6),
                              statusPill(o.status),
                            ],
                          ),
                        ),
                        trailing: Text(
                          peso(o.total),
                          style: const TextStyle(fontWeight: FontWeight.w800, color: BColors.orangeText),
                        ),
                        onTap: () => Navigator.push(c, MaterialPageRoute(builder: (_) => TrackingScreen(order: o))),
                      ),
                    );
                  },
                ),
        );
      },
    );
  }
}

class InboxTab extends StatefulWidget {
  const InboxTab({super.key});
  @override
  State<InboxTab> createState() => _InboxTabState();
}

class _InboxTabState extends State<InboxTab> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Inbox'),
        actions: [
          TextButton(
            onPressed: () => setState(() {
              for (final n in customerInbox) {
                n.read = true;
              }
            }),
            child: const Text('Mark all read'),
          ),
        ],
      ),
      body: ListView.separated(
        itemCount: customerInbox.length,
        separatorBuilder: (_, _) => const Divider(),
        itemBuilder: (c, i) {
          final n = customerInbox[i];
          return ListTile(
            tileColor: n.read ? null : BColors.mint.withValues(alpha: 0.6),
            contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            leading: CircleAvatar(
              backgroundColor: BColors.mint,
              child: Icon(n.icon, color: BColors.green),
            ),
            title: Text(n.title, style: TextStyle(fontWeight: n.read ? FontWeight.w600 : FontWeight.w800)),
            subtitle: Text(n.body),
            trailing: Text(n.when, style: const TextStyle(fontSize: 11, color: BColors.muted)),
            onTap: () => setState(() => n.read = true),
          );
        },
      ),
    );
  }
}
