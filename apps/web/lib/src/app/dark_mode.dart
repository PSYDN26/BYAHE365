import 'package:byahe_core/byahe_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Saved dark mode choice of this browser (B365-061).
class DarkModeChoice extends AsyncNotifier<bool> {
  static const _key = 'byahe.dark_mode';

  @override
  Future<bool> build() async =>
      (await SharedPreferences.getInstance()).getBool(_key) ?? false;

  Future<void> set({required bool on}) async {
    state = AsyncData(on);
    await (await SharedPreferences.getInstance()).setBool(_key, on);
  }
}

final darkModeChoiceProvider = AsyncNotifierProvider<DarkModeChoice, bool>(
  DarkModeChoice.new,
);

/// Only super admins get the switch. Everyone else, and the sign-in pages,
/// stay light even when the browser has a saved choice.
final canUseDarkModeProvider = Provider<bool>((ref) {
  if (ref.watch(backendStatusProvider) != BackendStatus.ready) return false;
  return ref.watch(authSessionProvider).value?.role == AppRole.superAdmin;
});

final darkModeOnProvider = Provider<bool>(
  (ref) =>
      ref.watch(canUseDarkModeProvider) &&
      (ref.watch(darkModeChoiceProvider).value ?? false),
);
