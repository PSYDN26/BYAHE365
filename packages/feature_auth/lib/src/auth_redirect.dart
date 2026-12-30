import 'package:byahe_core/byahe_core.dart';
import 'package:feature_auth/src/auth_config.dart';

/// Route paths of the account screens.
abstract final class AuthPaths {
  static const start = '/';
  static const signIn = '/sign-in';
  static const signUp = '/sign-up';
  static const otp = '/otp';
  static const forgot = '/forgot-password';
  static const newPassword = '/new-password';
  static const wrongApp = '/wrong-app';
  static const pending = '/pending';
  static const home = '/home';
  static const staffSetup = '/staff-setup';

  /// Public account-deletion page (Google Play wants a web link).
  static const deleteAccount = '/delete-account';

  /// Terms and policies, inside the app. Open to everybody, signed in or not.
  static const legal = '/legal';

  /// Partner documents page; pending partners may open it.
  static const documents = '/profile/documents';

  /// Pages a signed-out user may open.
  static const Set<String> public = {
    start,
    signIn,
    signUp,
    otp,
    forgot,
    staffSetup,
    deleteAccount,
  };
}

/// Decides where a user may go. Pure, so it is easy to test.
///
/// Returns a path to redirect to, or null to stay. When the build has no
/// backend (offline preview), nothing is guarded.
String? authRedirect({
  required String location,
  required AuthSession? session,
  required AuthConfig config,
  required bool backendReady,
}) {
  if (!backendReady) return null;
  // The token's own role is the account's first role. Look at the account
  // from this app (one number, several roles), as authSessionProvider does.
  final s = session?.forApp(config.app);
  return _redirect(location, s, config);
}

String? _redirect(String location, AuthSession? session, AuthConfig config) {
  final path = Uri.parse(location).path;
  final isPublic = AuthPaths.public.contains(path);

  // Everybody may read the terms and policies, whatever the account state.
  if (path == AuthPaths.legal || path.startsWith('${AuthPaths.legal}/')) {
    return null;
  }

  if (session == null) {
    return isPublic ? null : AuthPaths.signIn;
  }

  // Any signed-in account may open the deletion page, whatever its state.
  if (path == AuthPaths.deleteAccount) return null;
  // Logged in from the deletion page: back there (only that page, so the
  // query cannot send anyone elsewhere).
  if (path == AuthPaths.signIn &&
      Uri.parse(location).queryParameters['next'] == AuthPaths.deleteAccount) {
    return AuthPaths.deleteAccount;
  }

  // Staff email account on its first password: change it before anything.
  if (session.mustChangePassword) {
    return path == AuthPaths.newPassword ? null : AuthPaths.newPassword;
  }

  final role = session.role;
  // One number, several roles: no role for this app yet -> the wrong-app
  // page, which offers to add it.
  if (session.missingRoleFor(config.app) ||
      (role != null && !config.app.roles.contains(role))) {
    return path == AuthPaths.wrongApp ? null : AuthPaths.wrongApp;
  }
  if (role == null || !session.isActive) {
    final canSendDocuments =
        session.status == AccountStatus.pendingReview &&
        path == AuthPaths.documents;
    return path == AuthPaths.pending || canSendDocuments
        ? null
        : AuthPaths.pending;
  }
  // Signed in and allowed. Password reset ends on the new-password page.
  if (path == AuthPaths.newPassword) return null;
  if (isPublic || path == AuthPaths.wrongApp || path == AuthPaths.pending) {
    return AuthPaths.home;
  }
  return null;
}
