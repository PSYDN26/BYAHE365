import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:byahe_web/src/app/dark_mode.dart';
import 'package:feature_auth/testing.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

AuthSession _as(AppRole role) => AuthSession(
  userId: 'u1',
  role: role,
  status: AccountStatus.active,
  publicId: 'BYAHE-TEST01',
);

ProviderContainer _open(FakeAuthRepository auth) {
  final c = ProviderContainer(
    overrides: [
      backendStatusProvider.overrideWithValue(BackendStatus.ready),
      authRepositoryProvider.overrideWithValue(auth),
    ],
  );
  addTearDown(c.dispose);
  c.listen(darkModeOnProvider, (_, _) {});
  return c;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('a super admin turns it on and the browser remembers it', () async {
    final first = _open(
      FakeAuthRepository(initial: _as(AppRole.superAdmin)),
    );
    await pumpEventQueue();
    expect(first.read(canUseDarkModeProvider), isTrue);
    expect(first.read(darkModeOnProvider), isFalse);

    await first.read(darkModeChoiceProvider.notifier).set(on: true);
    expect(first.read(darkModeOnProvider), isTrue);

    final reopened = _open(
      FakeAuthRepository(initial: _as(AppRole.superAdmin)),
    );
    await pumpEventQueue();
    expect(reopened.read(darkModeOnProvider), isTrue);
  });

  test('other roles and signed-out pages stay light', () async {
    SharedPreferences.setMockInitialValues({'byahe.dark_mode': true});
    for (final role in [
      AppRole.merchant,
      AppRole.csr,
      AppRole.adminManager,
      AppRole.adminExecutive,
    ]) {
      final c = _open(FakeAuthRepository(initial: _as(role)));
      await pumpEventQueue();
      expect(c.read(canUseDarkModeProvider), isFalse, reason: role.wire);
      expect(c.read(darkModeOnProvider), isFalse, reason: role.wire);
    }

    final auth = FakeAuthRepository(initial: _as(AppRole.superAdmin));
    final c = _open(auth);
    await pumpEventQueue();
    expect(c.read(darkModeOnProvider), isTrue);
    await auth.signOut();
    await pumpEventQueue();
    expect(c.read(darkModeOnProvider), isFalse);
  });

  testWidgets('the side menu shows the switch only when it is allowed', (
    tester,
  ) async {
    bool? picked;
    Widget shell(ValueChanged<bool>? onDark) => MaterialApp(
      theme: buildByaheTheme(),
      home: MediaQuery(
        data: const MediaQueryData(size: Size(1280, 800)),
        child: DesktopShell(
          items: const [SideNavItem(FA.house, 'Dashboard')],
          index: 0,
          onSelect: (_) {},
          name: 'Admin',
          onDarkMode: onDark,
          child: const SizedBox.shrink(),
        ),
      ),
    );
    await tester.pumpWidget(shell(null));
    expect(find.text('Dark mode'), findsNothing);

    await tester.pumpWidget(shell((v) => picked = v));
    await tester.tap(find.text('Dark mode'));
    expect(picked, isTrue);
  });
}
