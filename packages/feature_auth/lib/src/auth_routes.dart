import 'package:byahe_core/byahe_core.dart';
import 'package:feature_auth/src/auth_redirect.dart';
import 'package:feature_auth/src/delete_account_screen.dart';
import 'package:feature_auth/src/legal/legal_docs.dart';
import 'package:feature_auth/src/legal/legal_screens.dart';
import 'package:feature_auth/src/screens.dart';
import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';

/// Account routes to add to an app's GoRouter.
List<RouteBase> authRoutes() => [
  GoRoute(
    path: AuthPaths.signIn,
    builder: (context, state) => const SignInScreen(),
  ),
  GoRoute(
    path: AuthPaths.signUp,
    builder: (context, state) => const SignUpScreen(),
  ),
  GoRoute(
    path: AuthPaths.otp,
    redirect: (context, state) =>
        PhoneNumber.tryParse(state.uri.queryParameters['phone'] ?? '') == null
        ? AuthPaths.signIn
        : null,
    builder: (context, state) => OtpScreen(
      phone: PhoneNumber.tryParse(state.uri.queryParameters['phone']!)!,
      purpose: state.uri.queryParameters['purpose'] == 'passwordReset'
          ? OtpPurpose.passwordReset
          : OtpPurpose.signUp,
    ),
  ),
  GoRoute(
    path: AuthPaths.staffSetup,
    builder: (context, state) => const StaffSetupScreen(),
  ),
  GoRoute(
    path: AuthPaths.forgot,
    builder: (context, state) => const ForgotPasswordScreen(),
  ),
  GoRoute(
    path: AuthPaths.newPassword,
    builder: (context, state) => const NewPasswordScreen(),
  ),
  GoRoute(
    path: AuthPaths.wrongApp,
    builder: (context, state) => const WrongAppScreen(),
  ),
  GoRoute(
    path: AuthPaths.deleteAccount,
    builder: (context, state) => const DeleteAccountScreen(),
  ),
  GoRoute(
    path: AuthPaths.pending,
    builder: (context, state) => const PendingScreen(),
  ),
  GoRoute(
    path: AuthPaths.legal,
    builder: (context, state) => const LegalListScreen(),
  ),
  GoRoute(
    path: '${AuthPaths.legal}/:doc',
    redirect: (context, state) =>
        LegalDoc.bySlug(state.pathParameters['doc']) == null
        ? AuthPaths.legal
        : null,
    builder: (context, state) {
      final doc = LegalDoc.bySlug(state.pathParameters['doc'])!;
      return LegalDocScreen(key: ValueKey(doc), doc: doc);
    },
  ),
];
