import 'package:byahe_core/src/backend/login_ended_client.dart';
import 'package:byahe_core/src/config/app_env.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Connection state shown on start screens and used by repositories.
enum BackendStatus { notConfigured, ready, failed }

/// Starts the backend client once, before `runApp`.
///
/// Returns [BackendStatus.notConfigured] when the build has no URL or key, so
/// the app still opens (useful for UI work and store review builds).
Future<BackendStatus> initBackend(AppEnv env) async {
  if (!env.hasBackend) return BackendStatus.notConfigured;
  try {
    await Supabase.initialize(
      url: env.supabaseUrl,
      publishableKey: env.supabasePublishableKey,
      httpClient: LoginEndedClient(),
    );
    return BackendStatus.ready;
  } on Object {
    return BackendStatus.failed;
  }
}

/// Build settings. Override in `ProviderScope` from `main`.
final appEnvProvider = Provider<AppEnv>(
  (ref) => throw UnimplementedError('Override appEnvProvider in main()'),
);

/// Result of [initBackend]. Override in `ProviderScope` from `main`.
final backendStatusProvider = Provider<BackendStatus>(
  (ref) => throw UnimplementedError('Override backendStatusProvider in main()'),
);

/// The Supabase client. Only read it when the status is ready.
final supabaseClientProvider = Provider<SupabaseClient>((ref) {
  if (ref.watch(backendStatusProvider) != BackendStatus.ready) {
    throw StateError('Backend is not ready');
  }
  return Supabase.instance.client;
});
