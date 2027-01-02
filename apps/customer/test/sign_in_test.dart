import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_customer/src/app/app.dart';
import 'package:feature_auth/feature_auth.dart';
import 'package:feature_auth/testing.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _app(FakeAuthRepository auth) => ProviderScope(
  overrides: [
    appEnvProvider.overrideWithValue(
      const AppEnv(
        stage: Stage.staging,
        supabaseUrl: 'https://x.supabase.co',
        supabasePublishableKey: 'k',
      ),
    ),
    backendStatusProvider.overrideWithValue(BackendStatus.ready),
    authConfigProvider.overrideWithValue(
      const AuthConfig(app: ByaheApp.customer, tagline: 'Test'),
    ),
    authRepositoryProvider.overrideWithValue(auth),
  ],
  child: const CustomerApp(),
);

void main() {
  testWidgets('customer logs in and lands on home', (tester) async {
    final auth = FakeAuthRepository();
    await tester.pumpWidget(_app(auth));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('welcome-log-in')));
    await tester.pumpAndSettle();
    expect(find.text('Forgot password?'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).at(0), '0917 123 4567');
    await tester.enterText(find.byType(TextFormField).at(1), 'secret123');
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Log in'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
    await tester.pumpAndSettle();

    expect(auth.calls, contains('signIn:+639171234567'));
    expect(find.text('Search food and pasalubong…'), findsOneWidget);
  });

  testWidgets('bad number is caught before any request', (tester) async {
    final auth = FakeAuthRepository();
    await tester.pumpWidget(_app(auth));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('welcome-log-in')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(0), '12345');
    await tester.enterText(find.byType(TextFormField).at(1), 'secret123');
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Log in'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
    await tester.pumpAndSettle();

    expect(auth.calls, isEmpty);
    expect(find.textContaining('PH mobile number'), findsOneWidget);
  });

  testWidgets('rider account sees the wrong-app page', (tester) async {
    final auth = FakeAuthRepository(roleOnSignIn: AppRole.deliveryRider);
    await tester.pumpWidget(_app(auth));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('welcome-log-in')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), '09171234567');
    await tester.enterText(find.byType(TextFormField).at(1), 'secret123');
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Log in'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
    await tester.pumpAndSettle();

    // One number, several roles: offer to add the customer role.
    expect(find.text('Use this number as a customer?'), findsOneWidget);
    expect(find.byKey(const Key('add-role')), findsOneWidget);
  });
}
