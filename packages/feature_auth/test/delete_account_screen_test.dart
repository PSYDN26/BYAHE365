import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_auth/feature_auth.dart';
import 'package:feature_auth/src/screens.dart';
import 'package:feature_auth/testing.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _customer = AuthSession(
  userId: 'u',
  role: AppRole.customer,
  status: AccountStatus.active,
  roles: {AppRole.customer: AccountStatus.active},
);
const _both = AuthSession(
  userId: 'u',
  role: AppRole.customer,
  status: AccountStatus.active,
  roles: {
    AppRole.customer: AccountStatus.active,
    AppRole.deliveryRider: AccountStatus.active,
  },
);

Future<FakeAuthRepository> _pump(
  WidgetTester tester,
  AuthSession? s, {
  List<AccountClosing> open = const [],
  Widget home = const DeleteAccountScreen(),
}) async {
  tester.view.physicalSize = const Size(1080, 4200);
  addTearDown(tester.view.reset);
  final auth = FakeAuthRepository(initial: s)..open = open;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [authRepositoryProvider.overrideWithValue(auth)],
      child: MaterialApp(theme: buildByaheTheme(), home: home),
    ),
  );
  await tester.pumpAndSettle();
  return auth;
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pump();
  await tester.tap(find.byKey(Key(key)));
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

void main() {
  testWidgets('signed out: explains and asks to log in first', (tester) async {
    await _pump(tester, null);
    expect(find.text('Erased after 30 days'), findsOneWidget);
    expect(find.text('Kept, then erased'), findsOneWidget);
    expect(find.byKey(const Key('delete-login')), findsOneWidget);
    expect(find.byKey(const Key('delete-confirm')), findsNothing);
  });

  testWidgets('customer: password, delete, then says the date', (tester) async {
    final auth = await _pump(tester, _customer);
    expect(find.byKey(const Key('scope-account')), findsNothing);
    await _tap(tester, 'delete-confirm');
    expect(auth.calls, isEmpty, reason: 'no password yet');
    await tester.enterText(find.byType(TextFormField), 'secret123');
    await _tap(tester, 'delete-confirm');
    expect(auth.calls, contains('deleteAccount:account:secret123'));
    expect(find.textContaining('Jan 28, 2027'), findsOneWidget);
    expect(find.byKey(const Key('delete-login')), findsNothing);
  });

  testWidgets('a refusal is shown and nothing changes', (tester) async {
    final auth = await _pump(tester, _customer);
    auth.failNext = const RejectedFailure('Wrong password.', code: 'x');
    await tester.enterText(find.byType(TextFormField), 'nope');
    await _tap(tester, 'delete-confirm');
    expect(find.text('Wrong password.'), findsOneWidget);
    expect(find.byKey(const Key('delete-done')), findsNothing);
  });

  testWidgets('two roles: can stop being a rider only, and keep it', (
    tester,
  ) async {
    final auth = await _pump(tester, _both);
    await _tap(tester, 'scope-delivery_rider');
    expect(find.text('• You get no more jobs'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), 'secret123');
    await _tap(tester, 'delete-confirm');
    expect(auth.calls, contains('deleteAccount:delivery_rider:secret123'));
    expect(find.byKey(const Key('closing-delivery_rider')), findsOneWidget);
    await _tap(tester, 'keep-delivery_rider');
    expect(auth.calls, contains('keepAccount:delivery_rider'));
    expect(find.byKey(const Key('closing-delivery_rider')), findsNothing);
  });

  testWidgets('staff cannot delete themselves here', (tester) async {
    await _pump(
      tester,
      const AuthSession(
        userId: 'u',
        role: AppRole.superAdmin,
        status: AccountStatus.active,
        roles: {AppRole.superAdmin: AccountStatus.active},
      ),
    );
    expect(find.byKey(const Key('delete-staff')), findsOneWidget);
    expect(find.byKey(const Key('delete-confirm')), findsNothing);
  });

  testWidgets('signing in to a closing account offers to keep it', (
    tester,
  ) async {
    final auth = await _pump(
      tester,
      const AuthSession(
        userId: 'u',
        role: AppRole.customer,
        status: AccountStatus.deleted,
        roles: {AppRole.customer: AccountStatus.deleted},
      ),
      open: [
        AccountClosing(
          scope: ClosingScope.account,
          eraseOn: DateTime.utc(2027, 1, 27, 17),
          cashOwedCentavos: 20000,
        ),
      ],
      home: const PendingScreen(),
    );
    expect(find.text('You deleted this account'), findsOneWidget);
    expect(find.textContaining('Jan 28, 2027'), findsOneWidget);
    expect(find.textContaining('You still hold'), findsOneWidget);
    await _tap(tester, 'keep-account');
    expect(auth.calls, contains('keepAccount:account'));
  });
}
