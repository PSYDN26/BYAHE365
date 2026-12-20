import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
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

  static const List<(IconData, String, String)> _items = [
    (
      Icons.receipt_long_rounded,
      'Orders',
      'Live orders show here. Comes in Phase 2.',
    ),
    (
      Icons.restaurant_menu_rounded,
      'Menu',
      'Categories and items. Comes in Phase 2.',
    ),
    (Icons.storefront_rounded, 'Store', 'Opening hours and store details.'),
    (
      Icons.admin_panel_settings_rounded,
      'Admin',
      'Homepage manager, users and reports.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final (icon, title, message) = _items[_index];
    final ready = ref.watch(backendStatusProvider) == BackendStatus.ready;
    final role = ready ? ref.watch(authSessionProvider).value?.role : null;
    final canReview =
        role == AppRole.adminManager || role == AppRole.superAdmin;
    final body = EmptyView(icon: icon, title: title, message: message);
    return Scaffold(
      appBar: AppBar(
        title: const BrandLockup(size: 30),
        actions: [
          if (ready) ...[
            if (canReview)
              IconButton(
                tooltip: 'Identity reviews',
                icon: const Icon(Icons.badge_rounded),
                onPressed: () => unawaited(
                  Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (_) => const KycReviewScreen(),
                    ),
                  ),
                ),
              ),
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
                  selectedIndex: _index,
                  onDestinationSelected: (i) => setState(() => _index = i),
                  destinations: [
                    for (final (i, l, _) in _items)
                      NavigationRailDestination(icon: Icon(i), label: Text(l)),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(child: body),
              ],
            )
          : body,
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: _index,
              onDestinationSelected: (i) => setState(() => _index = i),
              destinations: [
                for (final (i, l, _) in _items)
                  NavigationDestination(icon: Icon(i), label: l),
              ],
            ),
    );
  }
}
