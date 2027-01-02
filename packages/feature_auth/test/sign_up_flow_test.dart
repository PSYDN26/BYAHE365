import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_auth/feature_auth.dart';
import 'package:feature_auth/testing.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('rider sign-up sends signup_as and reaches the code page', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    addTearDown(tester.view.reset);
    final auth = FakeAuthRepository(roleOnSignIn: AppRole.deliveryRider);
    final router = GoRouter(
      initialLocation: AuthPaths.signUp,
      routes: [
        ...authRoutes(),
        GoRoute(path: '/home', builder: (_, _) => const Text('HOME')),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(auth),
          authConfigProvider.overrideWithValue(
            const AuthConfig(
              app: ByaheApp.partner,
              tagline: 't',
              signUpAs: AppRole.deliveryRider,
              signUpTitle: 'Apply as a rider',
            ),
          ),
        ],
        child: MaterialApp.router(
          theme: buildByaheTheme(),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(0), 'Juan Dela Cruz');
    await tester.enterText(find.byType(TextFormField).at(1), '09171234567');
    await tester.enterText(find.byType(TextFormField).at(2), 'goodpass1');

    // Without the consent box: no request.
    await tester.ensureVisible(find.text('Send SMS code'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send SMS code'));
    await tester.pumpAndSettle();
    expect(auth.calls, isEmpty);
    expect(find.textContaining('Please agree'), findsOneWidget);
    // Let the snack bar close so it does not cover the button.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byType(Checkbox));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.ensureVisible(find.text('Send SMS code'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send SMS code'));
    await tester.pumpAndSettle();
    expect(auth.calls.single, 'signUp:+639171234567:delivery_rider');
    expect(find.text('Enter the SMS code'), findsOneWidget);
    expect(find.text('Send a new code in 60 s'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '123456');
    await tester.ensureVisible(find.text('Confirm'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(auth.calls.last, 'verifyOtp:123456');
    expect(auth.current?.role, AppRole.deliveryRider);
  });

  testWidgets('server failure shows its message', (tester) async {
    final auth = FakeAuthRepository()
      ..failNext = const RejectedFailure('Wrong mobile number or password.');
    final router = GoRouter(
      initialLocation: AuthPaths.signIn,
      routes: authRoutes(),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(auth),
          authConfigProvider.overrideWithValue(
            const AuthConfig(app: ByaheApp.customer, tagline: 't'),
          ),
        ],
        child: MaterialApp.router(
          theme: buildByaheTheme(),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), '09171234567');
    await tester.enterText(find.byType(TextFormField).at(1), 'x');
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Log in'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
    await tester.pumpAndSettle();
    expect(find.text('Wrong mobile number or password.'), findsOneWidget);
  });
}
