import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_auth/feature_auth.dart';
import 'package:feature_auth/testing.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

AuthSession _login(String id) => AuthSession(
  userId: 'u1',
  role: AppRole.customer,
  status: AccountStatus.active,
  loginId: id,
);

void main() {
  late FakeAuthRepository auth;
  late StreamController<void> refused;

  Future<void> pump(WidgetTester tester) async {
    refused = StreamController<void>.broadcast();
    addTearDown(refused.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backendStatusProvider.overrideWithValue(BackendStatus.ready),
          currentAppProvider.overrideWithValue(ByaheApp.customer),
          authRepositoryProvider.overrideWithValue(auth),
          loginRefusedProvider.overrideWithValue(refused.stream),
        ],
        child: MaterialApp(
          theme: buildByaheTheme(),
          builder: (_, child) => AccountWatch(child: child!),
          home: const Scaffold(body: Text('page')),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('claims once per sign-in, not per new token', (tester) async {
    auth = FakeAuthRepository(initial: _login('a'));
    await pump(tester);
    expect(auth.calls, ['claimLogin:customer']);
    auth.emit(
      const AuthSession(
        userId: 'u1',
        role: AppRole.customer,
        status: AccountStatus.suspended,
        loginId: 'a',
      ),
    );
    await tester.pumpAndSettle();
    expect(auth.calls, ['claimLogin:customer']);
    auth
      ..nextClaim = LoginClaim.moved
      ..emit(_login('b'));
    await tester.pumpAndSettle();
    expect(auth.calls, hasLength(2));
    expect(find.byKey(const Key('login-moved')), findsOneWidget);
  });

  testWidgets('a refused request logs out and says why', (tester) async {
    auth = FakeAuthRepository(initial: _login('a'));
    await pump(tester);
    auth.replaced['a'] = DateTime.utc(2026, 12, 30, 8);
    refused
      ..add(null)
      ..add(null);
    await tester.pumpAndSettle();
    expect(auth.calls.where((c) => c == 'signOut'), hasLength(1));
    expect(find.byKey(const Key('login-replaced')), findsOneWidget);
    await tester.tap(find.byKey(const Key('login-replaced-ok')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('login-replaced')), findsNothing);
  });

  testWidgets('an older sign-in is logged out by the claim', (tester) async {
    auth = FakeAuthRepository()
      ..nextClaim = LoginClaim.ended
      ..replaced['a'] = DateTime.utc(2026, 12, 30, 8);
    await pump(tester);
    auth.emit(_login('a'));
    await tester.pumpAndSettle();
    expect(auth.current, isNull);
    expect(find.byKey(const Key('login-replaced')), findsOneWidget);
  });

  testWidgets('a normal log-out has no message', (tester) async {
    auth = FakeAuthRepository(initial: _login('a'));
    await pump(tester);
    await auth.signOut();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('login-replaced')), findsNothing);
  });

  testWidgets('no connection: tries again, nobody is logged out', (
    tester,
  ) async {
    auth = FakeAuthRepository(initial: _login('a'))
      ..failNext = const NetworkFailure();
    await pump(tester);
    expect(auth.current, isNotNull);
    await tester.pump(AccountWatch.claimAgain);
    expect(auth.calls, ['claimLogin:customer', 'claimLogin:customer']);
  });
}
