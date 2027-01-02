import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_auth/feature_auth.dart';
import 'package:feature_auth/src/screens.dart';
import 'package:feature_auth/testing.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<FakeAuthRepository> _pump(
  WidgetTester tester, {
  required ByaheApp app,
  required Map<AppRole, AccountStatus> roles,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  addTearDown(tester.view.reset);
  final auth = FakeAuthRepository(
    initial: AuthSession(
      userId: 'user-1',
      role: null,
      status: AccountStatus.active,
      roles: roles,
    ),
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        currentAppProvider.overrideWithValue(app),
        authConfigProvider.overrideWithValue(
          AuthConfig(app: app, tagline: 't'),
        ),
      ],
      child: MaterialApp(
        theme: buildByaheTheme(),
        home: const WrongAppScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return auth;
}

void main() {
  testWidgets('a customer number applies as rider without a code', (
    tester,
  ) async {
    final auth = await _pump(
      tester,
      app: ByaheApp.partner,
      roles: {AppRole.customer: AccountStatus.active},
    );
    expect(find.text('Apply as a rider?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('add-role')));
    await tester.pumpAndSettle();
    expect(auth.calls, ['addRole:delivery_rider']);
    expect(
      auth.current!.roles[AppRole.deliveryRider],
      AccountStatus.pendingReview,
    );
  });

  testWidgets('a rider number adds the customer role in the customer app', (
    tester,
  ) async {
    final auth = await _pump(
      tester,
      app: ByaheApp.customer,
      roles: {AppRole.deliveryRider: AccountStatus.active},
    );
    await tester.tap(find.byKey(const Key('add-role')));
    await tester.pumpAndSettle();
    expect(auth.calls, ['addRole:customer']);
  });

  testWidgets('staff numbers get no add button', (tester) async {
    await _pump(
      tester,
      app: ByaheApp.customer,
      roles: {AppRole.csr: AccountStatus.active},
    );
    expect(find.byKey(const Key('add-role')), findsNothing);
    expect(find.textContaining('Staff numbers'), findsOneWidget);
  });

  testWidgets('a refused add shows the reason', (tester) async {
    final auth =
        await _pump(
            tester,
            app: ByaheApp.web,
            roles: {AppRole.customer: AccountStatus.active},
          )
          ..failNext = addRoleFailure('account_inactive');
    await tester.tap(find.byKey(const Key('add-role')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('wrong-app-error')), findsOneWidget);
    expect(auth.calls, ['addRole:merchant']);
  });

  testWidgets('web sign-in has a staff email option', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    addTearDown(tester.view.reset);
    final auth = FakeAuthRepository(roleOnSignIn: AppRole.superAdmin);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(auth),
          authConfigProvider.overrideWithValue(
            const AuthConfig(app: ByaheApp.web, tagline: 't'),
          ),
        ],
        child: MaterialApp(
          theme: buildByaheTheme(),
          home: const SignInScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('staff-email-toggle')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('staff-email')), 'bad');
    await tester.enterText(find.byType(TextFormField).at(1), 'secret123');
    await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
    await tester.pumpAndSettle();
    expect(find.text('Enter your staff email.'), findsOneWidget);
    expect(auth.calls, isEmpty);
    await tester.enterText(
      find.byKey(const Key('staff-email')),
      'admin@example.test',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
    await tester.pumpAndSettle();
    expect(auth.calls, ['signInWithEmail:admin@example.test']);
  });

  testWidgets('staff set-up checks the code and matching passwords', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2600);
    addTearDown(tester.view.reset);
    final auth = FakeAuthRepository(roleOnSignIn: AppRole.superAdmin);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authRepositoryProvider.overrideWithValue(auth)],
        child: MaterialApp(
          theme: buildByaheTheme(),
          home: const StaffSetupScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('setup-email')),
      'admin@example.test',
    );
    await tester.enterText(find.byKey(const Key('setup-code')), 'ABC');
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('setup-password')),
        matching: find.byType(TextFormField),
      ),
      'newpass123',
    );
    await tester.enterText(find.byKey(const Key('setup-again')), 'other123');
    await tester.ensureVisible(find.byKey(const Key('setup-submit')));
    await tester.tap(find.byKey(const Key('setup-submit')));
    await tester.pumpAndSettle();
    expect(find.text('The code has 10 letters and numbers.'), findsOneWidget);
    expect(find.text('The passwords do not match.'), findsOneWidget);
    expect(auth.calls, isEmpty);

    await tester.enterText(find.byKey(const Key('setup-code')), 'abcde-fgh23');
    await tester.enterText(find.byKey(const Key('setup-again')), 'newpass123');
    await tester.tap(find.byKey(const Key('setup-submit')));
    await tester.pumpAndSettle();
    expect(auth.calls, ['setUpStaff:admin@example.test:abcde-fgh23']);
  });

  test('staff set-up errors show the server message', () {
    final f = staffSetupFailure({
      'error': {'code': 'wrong_code', 'message': 'That code is not right.'},
    });
    expect(f.message, 'That code is not right.');
    expect(staffSetupFailure(null), isA<UnexpectedFailure>());
  });
}
