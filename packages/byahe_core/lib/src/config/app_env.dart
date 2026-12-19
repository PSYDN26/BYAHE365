import 'package:meta/meta.dart';

/// Deploy stage of a build.
enum Stage { dev, staging, prod }

/// Build settings, read from `--dart-define-from-file=env/<stage>.json`.
///
/// These values are public (they ship inside the app). Real secrets, such as
/// the Supabase service key or the Semaphore API key, never go here.
@immutable
class AppEnv {
  const AppEnv({
    required this.stage,
    required this.supabaseUrl,
    required this.supabasePublishableKey,
  });

  /// Reads the compile-time values.
  factory AppEnv.fromDefines() => AppEnv(
    stage: Stage.values.firstWhere(
      (s) => s.name == const String.fromEnvironment('STAGE'),
      orElse: () => Stage.dev,
    ),
    supabaseUrl: const String.fromEnvironment('SUPABASE_URL'),
    supabasePublishableKey: const String.fromEnvironment(
      'SUPABASE_PUBLISHABLE_KEY',
    ),
  );

  final Stage stage;
  final String supabaseUrl;

  /// Supabase publishable key (sb_publishable_...). Public by design; RLS protects data.
  final String supabasePublishableKey;

  /// True when the build has what it needs to reach the backend.
  bool get hasBackend =>
      supabaseUrl.startsWith('https://') && supabasePublishableKey.isNotEmpty;

  bool get isProd => stage == Stage.prod;
}
