import 'package:byahe_core/src/auth/auth_repository.dart';
import 'package:byahe_core/src/backend/backend.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The account actions. Tests override this with a fake.
final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => SupabaseAuthRepository(ref.watch(supabaseClientProvider)),
);

/// Current session; null when signed out.
final authSessionProvider = StreamProvider<AuthSession?>(
  (ref) => ref.watch(authRepositoryProvider).sessions(),
);
