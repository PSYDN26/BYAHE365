import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_admin/feature_admin.dart';
import 'package:feature_orders/feature_orders.dart';
import 'package:feature_profile/feature_profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Partners web shell: white side menu (dark text, mint active item).
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  static const path = '/home';

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  int _index = 0;

  List<_Item> _itemsFor(AppRole? role) {
    final level = staffLevel(role);
    if (level == 0) {
      return const [
        _Item(Icons.receipt_long_rounded, 'Orders', LiveOrdersView()),
        _Item(Icons.restaurant_menu_rounded, 'Menu', MyMenuView()),
        _Item(Icons.storefront_rounded, 'Store', MyStoreView()),
      ];
    }
    return [
      const _Item(Icons.dashboard_rounded, 'Dashboard', AdminDashboard()),
      const _Item(Icons.receipt_long_rounded, 'Orders', OrdersSupport()),
      const _Item(Icons.flag_rounded, 'Reports', ReportsReview()),
      if (role == AppRole.adminManager || role == AppRole.superAdmin)
        const _Item(
          Icons.verified_user_rounded,
          'Identity reviews',
          KycReviewScreen(),
        ),
      if (level >= 2) ...const [
        _Item(Icons.badge_rounded, 'Partners', PartnersReview()),
        _Item(Icons.storefront_rounded, 'Stores', StoresReview()),
        _Item(
          Icons.category_rounded,
          'Store categories',
          StoreCategoriesAdmin(),
        ),
        _Item(Icons.home_rounded, 'Homepage', HomeManager()),
      ],
      if (level >= 4)
        const _Item(Icons.admin_panel_settings_rounded, 'Staff', StaffRoles()),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final ready = ref.watch(backendStatusProvider) == BackendStatus.ready;
    final role = ready ? ref.watch(authSessionProvider).value?.role : null;
    final online = ready;
    final items = online
        ? _itemsFor(role)
        : const [
            _Item(
              Icons.cloud_off_rounded,
              'Offline preview',
              EmptyView(
                icon: Icons.cloud_off_rounded,
                title: 'Offline preview',
                message: 'Orders, menu and admin work when connected.',
              ),
            ),
          ];
    final index = _index.clamp(0, items.length - 1);
    final body = items[index].body;
    return Scaffold(
      appBar: AppBar(
        title: const BrandLockup(size: 30),
        actions: [
          if (ready) ...[
            IconButton(
              tooltip: 'My account',
              icon: const Icon(Icons.account_circle_rounded),
              onPressed: () => unawaited(context.push('/account')),
            ),
            IconButton(
              tooltip: 'Log out',
              icon: const Icon(Icons.logout_rounded),
              onPressed: () =>
                  unawaited(ref.read(authRepositoryProvider).signOut()),
            ),
          ],
        ],
      ),
      body: wide
          ? Row(
              children: [
                NavigationRail(
                  backgroundColor: Colors.white,
                  extended: true,
                  indicatorColor: BColors.mint,
                  selectedIndex: index,
                  onDestinationSelected: (i) => setState(() => _index = i),
                  destinations: [
                    for (final it in items)
                      NavigationRailDestination(
                        icon: Icon(it.icon),
                        label: Text(it.label),
                      ),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(child: body),
              ],
            )
          : body,
      drawer: wide || items.length < 2
          ? null
          : Drawer(
              child: ListView(
                children: [
                  for (var i = 0; i < items.length; i++)
                    ListTile(
                      selected: i == index,
                      leading: Icon(items[i].icon),
                      title: Text(items[i].label),
                      onTap: () {
                        setState(() => _index = i);
                        Navigator.pop(context);
                      },
                    ),
                ],
              ),
            ),
    );
  }
}

class _Item {
  const _Item(this.icon, this.label, this.body);
  final IconData icon;
  final String label;
  final Widget body;
}
