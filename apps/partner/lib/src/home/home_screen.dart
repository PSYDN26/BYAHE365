import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_notify/byahe_notify.dart';
import 'package:byahe_partner/src/home/profile_panel.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/feature_orders.dart';
import 'package:feature_profile/feature_profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// The open tab: 0 Earnings, 1 Jobs, 2 Profile.
class HomeTab extends Notifier<int> {
  static const jobs = 1;

  @override
  int build() {
    // A job opened from an alert is on the Jobs tab.
    ref.listen(wantedJobProvider, (_, id) {
      if (id != null) state = jobs;
    });
    return jobs;
  }

  // Notifier state is the public surface the shell and alerts write.
  // ignore: use_setters_to_change_properties
  void show(int tab) => state = tab;
}

final homeTabProvider = NotifierProvider<HomeTab, int>(HomeTab.new);

/// Rider home shell: Jobs, Earnings, Profile.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  static const path = '/home';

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
  Widget build(BuildContext context, WidgetRef ref) {
    final index = ref.watch(homeTabProvider);
    final tabs = ref.read(homeTabProvider.notifier);
    final online = ref.watch(backendStatusProvider) == BackendStatus.ready;
    final name = online
        ? ref.watch(myProfileProvider).value?.displayName
        : null;
    return MobileShell(
      items: _items,
      index: index,
      onSelect: tabs.show,
      badge: 'RIDER',
      actions: [
        AvatarButton(
          name: name ?? 'Rider',
          onTap: () => tabs.show(2),
        ),
      ],
      child: Column(
        children: [
          if (online) const CallAlertsCard(),
          Expanded(
            child: switch (index) {
              0 => online ? const EarningsView() : _offline,
              1 => online ? const JobsView() : _offline,
              _ => const ProfilePanel(),
            },
          ),
        ],
      ),
    );
  }
}
