import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_customer/src/home/profile_panel.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/feature_orders.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Customer home shell. Tabs match the prototype: Activity, Food, Home,
/// Express, Profile.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  static const path = '/home';

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  int _index = 2;

  static const _offline = EmptyView(
    icon: Icons.cloud_off_rounded,
    title: 'Offline preview',
    message: 'This works when the app is connected to the server.',
  );

  @override
  Widget build(BuildContext context) {
    final online = ref.watch(backendStatusProvider) == BackendStatus.ready;
    final body = switch (_index) {
      0 => online ? const ActivityList() : _offline,
      1 => online ? const StoreList(kind: StoreKind.restaurant) : _offline,
      3 => _ExpressIntro(online: online),
      4 => const ProfilePanel(),
      _ => _Welcome(onOpen: (i) => setState(() => _index = i)),
    };
    return Scaffold(
      appBar: AppBar(title: const BrandLockup(size: 30)),
      body: body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.receipt_long_rounded),
            label: 'Activity',
          ),
          NavigationDestination(
            icon: Icon(Icons.restaurant_rounded),
            label: 'Food',
          ),
          NavigationDestination(icon: Icon(Icons.home_rounded), label: 'Home'),
          NavigationDestination(
            icon: Icon(Icons.local_shipping_rounded),
            label: 'Express',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_rounded),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}

class _Welcome extends ConsumerWidget {
  const _Welcome({required this.onOpen});

  final ValueChanged<int> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final online = ref.watch(backendStatusProvider) == BackendStatus.ready;
    final home = online ? ref.watch(homeContentProvider).value : null;
    return ListView(
      padding: const EdgeInsets.all(BSpace.lg),
      children: [
        if (home != null && home.banners.isNotEmpty) ...[
          SizedBox(
            height: 160,
            child: PageView(
              controller: PageController(viewportFraction: 0.92),
              children: [
                for (final b in home.banners)
                  Padding(
                    padding: const EdgeInsets.only(right: BSpace.sm),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(BRadius.card),
                      onTap: b.storeId != null
                          ? () => unawaited(
                              context.push(OrderPaths.store(b.storeId!)),
                            )
                          : b.service == ServiceKind.express
                          ? () => onOpen(3)
                          : null,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(BRadius.card),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Image.network(b.photoUrl, fit: BoxFit.cover),
                            const DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Color(0x00000000),
                                    Color(0x99000000),
                                  ],
                                ),
                              ),
                            ),
                            Positioned(
                              left: BSpace.lg,
                              right: BSpace.lg,
                              bottom: BSpace.md,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    b.title,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 18,
                                    ),
                                  ),
                                  if (b.subtitle != null)
                                    Text(
                                      b.subtitle!,
                                      style: const TextStyle(
                                        color: Colors.white,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: BSpace.lg),
        ],
        Text(
          'What do you need today?',
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: BSpace.lg),
        _ServiceCard(
          icon: Icons.restaurant_rounded,
          title: 'Food',
          text: 'Order from local restaurants.',
          onTap: () => onOpen(1),
        ),
        _ServiceCard(
          icon: Icons.local_shipping_rounded,
          title: 'Express',
          text: 'Send a parcel across town.',
          onTap: () => onOpen(3),
        ),
        _ServiceCard(
          icon: Icons.card_giftcard_rounded,
          title: 'Pasalubong',
          text: 'Local treats and souvenirs.',
          onTap: () => unawaited(context.push(OrderPaths.pasalubong)),
        ),
        if (home != null && home.featured.isNotEmpty) ...[
          const SizedBox(height: BSpace.lg),
          const Text(
            'Featured',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
          ),
          const SizedBox(height: BSpace.sm),
          SizedBox(
            height: 150,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: home.featured.length,
              separatorBuilder: (_, _) => const SizedBox(width: BSpace.md),
              itemBuilder: (context, i) {
                final st = home.featured[i];
                return SizedBox(
                  width: 140,
                  child: InkWell(
                    onTap: () =>
                        unawaited(context.push(OrderPaths.store(st.id))),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Photo(st.logoUrl ?? st.coverUrl, size: 100),
                        const SizedBox(height: BSpace.xs),
                        Text(
                          st.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

class _ServiceCard extends StatelessWidget {
  const _ServiceCard({
    required this.icon,
    required this.title,
    required this.text,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      contentPadding: const EdgeInsets.all(BSpace.md),
      leading: CircleAvatar(
        radius: 26,
        backgroundColor: BColors.mint,
        child: Icon(icon, color: BColors.green),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
      subtitle: Text(text),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: onTap,
    ),
  );
}

class _ExpressIntro extends StatelessWidget {
  const _ExpressIntro({required this.online});

  final bool online;

  @override
  Widget build(BuildContext context) => EmptyView(
    icon: Icons.local_shipping_rounded,
    title: 'Send a parcel',
    message: online
        ? 'Book a rider. The fee uses the cheapest road route. Cash only.'
        : 'Booking works when the app is connected to the server.',
    actionLabel: online ? 'Book a rider' : null,
    onAction: online ? () async => context.push(OrderPaths.express) : null,
  );
}
