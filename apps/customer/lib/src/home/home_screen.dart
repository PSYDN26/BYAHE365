import 'package:byahe_customer/src/home/profile_panel.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Customer home shell. Tabs match the prototype: Activity, Food, Home,
/// Express, Profile. Each tab is an empty state until its phase lands.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  static const path = '/home';

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _Tab {
  const _Tab(this.label, this.icon, this.title, this.message);
  final String label;
  final IconData icon;
  final String title;
  final String message;
}

const _tabs = [
  _Tab(
    'Activity',
    Icons.receipt_long_rounded,
    'No orders yet',
    'Your food, parcel and pasalubong orders show here.',
  ),
  _Tab(
    'Food',
    Icons.restaurant_rounded,
    'Food is coming in Phase 2',
    'Restaurants near you will show here.',
  ),
  _Tab(
    'Home',
    Icons.home_rounded,
    'Welcome to Byahe365',
    'Food, Express parcels and Pasalubong in one app.',
  ),
  _Tab(
    'Express',
    Icons.local_shipping_rounded,
    'Send a parcel',
    'Book a rider. The fee uses the cheapest road route.',
  ),
  _Tab(
    'Profile',
    Icons.person_rounded,
    'Sign in to see your profile',
    'Phone sign-in comes in Phase 1.',
  ),
];

class _HomeScreenState extends State<HomeScreen> {
  int _index = 2;

  @override
  Widget build(BuildContext context) {
    final tab = _tabs[_index];
    return Scaffold(
      appBar: AppBar(title: const BrandLockup(size: 30)),
      body: _index == 4
          ? const ProfilePanel()
          : EmptyView(icon: tab.icon, title: tab.title, message: tab.message),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [
          for (final t in _tabs)
            NavigationDestination(icon: Icon(t.icon), label: t.label),
        ],
      ),
    );
  }
}
