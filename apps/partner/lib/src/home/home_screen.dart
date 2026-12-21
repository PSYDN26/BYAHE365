import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_partner/src/home/profile_panel.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/feature_orders.dart';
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
  int _index = 0;

  static const _offline = EmptyView(
    icon: Icons.delivery_dining_rounded,
    title: 'Offline preview',
    message: 'Jobs show when the app is connected to the server.',
  );

  @override
  Widget build(BuildContext context) {
    final online = ref.watch(backendStatusProvider) == BackendStatus.ready;
    return Scaffold(
      appBar: AppBar(title: const BrandLockup(size: 30)),
      body: switch (_index) {
        0 => online ? const JobsView() : _offline,
        1 => online ? const EarningsView() : _offline,
        _ => const ProfilePanel(),
      },
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.delivery_dining_rounded),
            label: 'Jobs',
          ),
          NavigationDestination(
            icon: Icon(Icons.account_balance_wallet_rounded),
            label: 'Earnings',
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
