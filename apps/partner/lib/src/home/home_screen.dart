import 'package:byahe_partner/src/home/profile_panel.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Rider home shell: Jobs, Earnings, Profile.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  static const path = '/home';

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _index = 0;

  static const List<(IconData, String, String)> _empty = [
    (
      Icons.delivery_dining_rounded,
      'You are offline',
      'Go online to get delivery jobs near you. Comes in Phase 3.',
    ),
    (
      Icons.account_balance_wallet_rounded,
      'No earnings yet',
      'Your trips and cash collected show here.',
    ),
    (
      Icons.badge_rounded,
      'Rider profile',
      'Sign-in and documents come in Phase 1.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final (icon, title, message) = _empty[_index];
    return Scaffold(
      appBar: AppBar(title: const BrandLockup(size: 30)),
      body: _index == 2
          ? const ProfilePanel()
          : EmptyView(icon: icon, title: title, message: message),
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
