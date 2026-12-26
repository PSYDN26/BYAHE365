import 'package:byahe_core/src/auth/app_role.dart';
import 'package:byahe_core/src/auth/auth_repository.dart';
import 'package:byahe_core/src/backend/backend.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The account actions. Tests override this with a fake.
final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => SupabaseAuthRepository(ref.watch(supabaseClientProvider)),
);

/// Which app is running. Each app overrides this in main(); the session is
/// then seen from that app (one number, several roles).
final currentAppProvider = Provider<ByaheApp?>((ref) => null);

/// Current session for this app; null when signed out.
final authSessionProvider = StreamProvider<AuthSession?>((ref) {
  final app = ref.watch(currentAppProvider);
  final sessions = ref.watch(authRepositoryProvider).sessions();
  return app == null ? sessions : sessions.map((s) => s?.forApp(app));
});
