import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_admin/feature_admin.dart';
import 'package:feature_auth/feature_auth.dart';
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
        _Item(FA.receipt, 'Orders', LiveOrdersView()),
        _Item(FA.bell, 'Notifications', NotificationsList()),
        _Item(
          FA.chartLine,
          'History',
          StoreHistoryView(),
          subtitle: 'Past orders and earnings',
        ),
        _Item(
          FA.bookOpen,
          'Menu',
          MyMenuView(),
          subtitle: 'Categories, items, prices and photos',
        ),
        _Item(
          FA.store,
          'Store',
          MyStoreView(),
          subtitle: 'Store details, open hours and deposit rule',
        ),
      ];
    }
    return [
      const _Item(
        FA.chartLine,
        'Dashboard',
        AdminDashboard(),
        subtitle: 'Alerts and what needs a review',
      ),
      const _Item(
        FA.receipt,
        'Orders',
        OrdersSupport(),
        subtitle: 'Find an order and help the customer',
      ),
      const _Item(FA.bell, 'Notifications', NotificationsList()),
      const _Item(
        FA.headset,
        'Support',
        SupportQueue(),
        subtitle: 'Customer help tickets: answer and close',
      ),
      _Item(
        FA.wallet,
        'Rider cash',
        RiderCashAdmin(canEditLimit: level >= 3),
        subtitle: 'Cash riders hold, record what they hand in',
      ),
      const _Item(
        FA.flag,
        'Reports',
        ReportsReview(),
        subtitle: 'Chat reports from customers and riders',
      ),
      if (level >= 2)
        const _Item(
          FA.bullhorn,
          'Ads & infomercials',
          PromoAdmin(),
          subtitle: 'Shown to riders and merchants waiting for approval',
        ),
      const _Item(
        FA.mapPin,
        'Place suggestions',
        PlaceReview(),
        subtitle: 'New places people want in search, and place reports',
      ),
      if (role == AppRole.adminManager || role == AppRole.superAdmin)
        const _Item(
          FA.userShield,
          'Identity reviews',
          // Second sign-in step (aal2) first; the screen has its own app bar.
          MfaGate(child: KycReviewScreen()),
        ),
      if (level >= 2) ...const [
        _Item(
          FA.idCard,
          'Partners',
          PartnersReview(),
          subtitle: 'Riders and merchants waiting for approval',
        ),
        _Item(
          FA.store,
          'Stores',
          StoresReview(),
          subtitle: 'New, live and paused stores',
        ),
        _Item(
          FA.qrcode,
          'Deposit QR',
          DepositQrReview(),
          subtitle: 'Check store payment QRs before customers see them',
        ),
        _Item(
          FA.tags,
          'Store categories',
          StoreCategoriesAdmin(),
          subtitle: 'The list merchants pick from (up to 3 each)',
        ),
        _Item(
          FA.mapLocationDot,
          'Service areas',
          ServiceAreasAdmin(),
          subtitle: 'Where we pick up and deliver',
        ),
        _Item(
          FA.house,
          'Homepage',
          HomeManager(),
          subtitle: 'Banners and featured food on the customer app',
        ),
      ],
      if (level >= 2)
        _Item(
          FA.pesoSign,
          'Delivery fares',
          FaresAdmin(canEdit: level >= 3),
          subtitle: 'Base fee, per km and rider share per service',
        ),
      if (level >= 4)
        const _Item(
          FA.usersGear,
          'User management',
          UserManagement(),
          subtitle: 'Find anyone, staff roles, set-up codes, holds, activity',
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final ready = ref.watch(backendStatusProvider) == BackendStatus.ready;
    final session = ready ? ref.watch(authSessionProvider).value : null;
    final role = session?.role;
    final items = ready
        ? _itemsFor(role)
        : const [
            _Item(
              FA.cloud,
              'Offline preview',
              EmptyView(
                icon: Icons.cloud_off_rounded,
                title: 'Offline preview',
                message: 'Orders, menu and admin work when connected.',
              ),
            ),
          ];
    final index = _index.clamp(0, items.length - 1);
    final profile = ready ? ref.watch(myProfileProvider).value : null;
    return DesktopShell(
      items: [for (final it in items) SideNavItem(it.icon, it.label)],
      index: index,
      onSelect: (i) => setState(() => _index = i),
      name: profile?.displayName ?? role?.label ?? 'Byahe365',
      subtitle: profile?.publicId,
      badge: role == null
          ? null
          : role == AppRole.merchant
          ? 'Merchant'
          : role.label,
      badgeColor: role == AppRole.merchant ? BColors.orangeText : BColors.green,
      actions: [
        if (ready) ...[
          SideAction(
            FA.circleUser,
            'My account',
            () => unawaited(context.push('/account')),
          ),
          SideAction(
            FA.rightFromBracket,
            'Log out',
            () => unawaited(ref.read(authRepositoryProvider).signOut()),
          ),
        ],
      ],
      child: items[index].subtitle == null
          ? items[index].body
          : WebPage(
              title: items[index].label,
              subtitle: items[index].subtitle,
              child: items[index].body,
            ),
    );
  }
}

class _Item {
  const _Item(this.icon, this.label, this.body, {this.subtitle});
  final FaIconData icon;
  final String label;
  final Widget body;

  /// Shown under the page title. Pages without one fill the whole area
  /// (the live orders board).
  final String? subtitle;
}
