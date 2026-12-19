import 'package:byahe_core/byahe_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Per-app settings for the account screens.
class AuthConfig {
  const AuthConfig({
    required this.app,
    required this.tagline,
    this.signUpAs,
    this.signUpTitle = 'Create your account',
    this.allowSignUp = true,
  });

  /// Which app this is. Roles outside `app.roles` see the wrong-app screen.
  final ByaheApp app;
  final String tagline;

  /// Null for customers. `deliveryRider` (Partner app) or `merchant` (web)
  /// makes a "pending review" account that an admin approves.
  final AppRole? signUpAs;
  final String signUpTitle;

  /// Staff accounts are made by a super admin, so the web app can hide
  /// sign-up for staff-only builds.
  final bool allowSignUp;
}

/// Override in each app's `ProviderScope`.
final authConfigProvider = Provider<AuthConfig>(
  (ref) => throw UnimplementedError('Override authConfigProvider in main()'),
);

/// Public links shown on sign-up. The website serves docs/legal.
abstract final class LegalLinks {
  static final Uri terms = Uri.parse('https://byahe365.com/legal/terms');
  static final Uri privacy = Uri.parse('https://byahe365.com/legal/privacy');
}
