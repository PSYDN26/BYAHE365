import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:byahe_web/src/app/dark_mode.dart';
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

  /// Merchant work mode on this device (D30); null for staff.
  StoreMode? _mode;

  List<_Item> _itemsFor(AppRole? role) {
    final level = staffLevel(role);
    if (level == 0) {
      return switch (_mode) {
        StoreMode.foh => const [
          _Item(
            FA.solidComments,
            'Customers',
            FohOrdersView(),
            subtitle: 'Deposits to check and customer chats',
          ),
          _Item(FA.bell, 'Notifications', NotificationsList()),
        ],
        _ => const [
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
            FA.percent,
            'Promotions',
            MyPromotionsView(),
            subtitle: 'Automatic discounts and voucher codes',
          ),
          _Item(
            FA.store,
            'Store',
            MyStoreView(),
            subtitle: 'Store details, address, open hours and deposit rule',
          ),
        ],
      };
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
        FA.store,
        'Store fees',
        StoreFeesAdmin(),
        subtitle: 'Pick-up fees stores collected and owe Byahe365',
      ),
      _Item(
        FA.percent,
        'Promotions',
        AdminPromotionsView(canPause: level >= 2),
        subtitle: 'Store discounts and vouchers; pause one if needed',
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
          FA.ban,
          'Bans',
          BansAdmin(),
          subtitle: 'Ban a number as rider, as store owner or fully',
        ),
        _Item(
          FA.store,
          'Stores',
          StoresReview(),
          subtitle: 'New, live and paused stores, and move requests',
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
          subtitle: 'Base fee, per km, booking and convenience fee',
        ),
      if (level >= 4)
        const _Item(
          FA.usersGear,
          'User management',
          UserManagement(),
          subtitle: 'Find anyone, staff roles, set-up codes, bans, activity',
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final ready = ref.watch(backendStatusProvider) == BackendStatus.ready;
    final role = ready ? ref.watch(authSessionProvider).value?.role : null;
    if (role != AppRole.merchant) return _shell(context, ready, role);
    // Modes start once the store is live; before that the merchant sets up
    // the store and menu on any device.
    final storeId = ref.watch(myLiveStoreIdProvider);
    if (storeId == null) {
      _mode = null;
      return _shell(context, ready, role);
    }
    // Opens in POS; Change mode offers front of house and one phone.
    return StoreModeGate(
      onLogOut: () => unawaited(ref.read(authRepositoryProvider).signOut()),
      builder: (context, mode) {
        if (_mode != mode) {
          _mode = mode;
          _index = 0;
        }
        final shell = StorePopupHost(
          storeId: storeId,
          child: _shell(context, ready, role),
        );
        // The front-of-house device does not accept orders, so it is quiet.
        return mode == StoreMode.foh
            ? shell
            : NewOrderRinger(storeId: storeId, child: shell);
      },
    );
  }

  Widget _shell(BuildContext context, bool ready, AppRole? role) {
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
          ? (_mode == null ? 'Merchant' : 'Merchant · ${_mode!.label}')
          : role.label,
      badgeColor: role == AppRole.merchant
          ? context.colors.orangeText
          : context.colors.green,
      darkMode: ref.watch(darkModeOnProvider),
      onDarkMode: ref.watch(canUseDarkModeProvider)
          ? (on) => unawaited(
              ref.read(darkModeChoiceProvider.notifier).set(on: on),
            )
          : null,
      actions: [
        if (ready) ...[
          if (_mode != null)
            SideAction(
              FA.arrowsRotate,
              'Change mode',
              () => unawaited(ref.read(storeModeProvider.notifier).release()),
            ),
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
      child: _mode == StoreMode.onePhone
          ? NewOrdersTopBar(
              onOpen: () => setState(() => _index = 0),
              child: _page(items[index]),
            )
          : _page(items[index]),
    );
  }

  Widget _page(_Item item) {
    return item.subtitle == null
        ? item.body
        : WebPage(
            title: item.label,
            subtitle: item.subtitle,
            child: item.body,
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
