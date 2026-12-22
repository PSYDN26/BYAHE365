/// Which build is running, so a bug report can name it (Sherwin, Dec 22).
///
/// CI passes `--dart-define=APP_VERSION=<pubspec version>` and
/// `--dart-define=APP_BUILD=<run number>-<commit>`; local builds say "dev".
abstract final class BuildInfo {
  static const version = String.fromEnvironment(
    'APP_VERSION',
    defaultValue: 'dev',
  );
  static const build = String.fromEnvironment(
    'APP_BUILD',
    defaultValue: 'local',
  );

  /// "v0.1.0 · build 123 · 608929b". The commit is cut to 7 characters.
  static String label({String v = version, String b = build}) {
    final dash = b.indexOf('-');
    final run = dash < 0 ? b : b.substring(0, dash);
    final sha = dash < 0 ? '' : b.substring(dash + 1);
    final short = sha.length > 7 ? sha.substring(0, 7) : sha;
    return [
      'v$v',
      'build $run',
      if (short.isNotEmpty) short,
    ].join(' · ');
  }
}
