import 'package:feature_auth/feature_auth.dart';
import 'package:material_ui/material_ui.dart';

/// Approved teal welcome page (shared with the other apps).
class StartScreen extends StatelessWidget {
  const StartScreen({super.key});

  static const path = '/';

  @override
  Widget build(BuildContext context) =>
      const WelcomeScreen(tagline: 'Merchant, admin and support portal');
}
