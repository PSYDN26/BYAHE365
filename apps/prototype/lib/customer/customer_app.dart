import 'package:material_ui/material_ui.dart';

import '../data/mock.dart';
import '../widgets/shell.dart';
import '../widgets/ui.dart';
import 'account.dart';
import 'auth.dart';
import 'express.dart';
import 'food.dart';
import 'home.dart';

final customerNavKey = GlobalKey<NavigatorState>();

/// Customer app (mobile). Starts at the splash screen like the React app.
class CustomerApp extends StatelessWidget {
  const CustomerApp({super.key});
  @override
  Widget build(BuildContext context) => const SplashPage();
}

/// Customer bottom nav. React had Feed and QR Scan; they are not in the MVP (D20),
/// so Food and Express take their places.
final customerNav = <NavDef>[
  NavDef(FA.clockRotateLeft, 'Activity', () => const ActivityPage()),
  NavDef(FA.utensils, 'Food', () => const FoodPage()),
  NavDef(FA.solidHouse, 'Home', () => const HomePage(), center: true),
  NavDef(FA.boxOpen, 'Express', () => const ExpressPage()),
  NavDef(FA.solidUser, 'Profile', () => const ProfilePage()),
];

/// Wraps a customer page in the shared shell.
Widget cShell(
  BuildContext context, {
  required int active,
  required Widget child,
  bool hideNav = false,
}) => ListenableBuilder(
  listenable: inbox,
  builder: (context, _) => AppShell(
    nav: customerNav,
    active: active,
    hideNav: hideNav,
    unread: inbox.unread,
    onBell: () =>
        Navigator.of(context).push(instant(const NotificationsPage())),
    onAvatar: () =>
        Navigator.of(context)
            .pushAndRemoveUntil(instant(const ProfilePage()), (r) => false),
    child: child,
  ),
);
