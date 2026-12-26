import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_partner/src/home/profile_panel.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/feature_orders.dart';
import 'package:feature_profile/feature_profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Rider home shell: Jobs, Earnings, Profile.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  static const path = '/home';

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  int _index = 1;

  static const _offline = EmptyView(
    icon: Icons.delivery_dining_rounded,
    title: 'Offline preview',
    message: 'Jobs show when the app is connected to the server.',
  );

  static const _items = [
    PillNavItem(FA.wallet, 'Earnings'),
    PillNavItem(FA.motorcycle, 'Jobs', center: true),
    PillNavItem(FA.user, 'Profile'),
  ];

  @override
  Widget build(BuildContext context) {
    final online = ref.watch(backendStatusProvider) == BackendStatus.ready;
    final name = online
        ? ref.watch(myProfileProvider).value?.displayName
        : null;
    return MobileShell(
      items: _items,
      index: _index,
      onSelect: (i) => setState(() => _index = i),
      badge: 'RIDER',
      actions: [
        AvatarButton(
          name: name ?? 'Rider',
          onTap: () => setState(() => _index = 2),
        ),
      ],
      child: switch (_index) {
        0 => online ? const EarningsView() : _offline,
        1 => online ? const JobsView() : _offline,
        _ => const ProfilePanel(),
      },
    );
  }
}
