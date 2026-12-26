import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_auth/feature_auth.dart';
import 'package:feature_auth/testing.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<FakeAuthRepository> _pump(WidgetTester tester, AuthSession? s) async {
  tester.view.physicalSize = const Size(1080, 3000);
  addTearDown(tester.view.reset);
  final auth = FakeAuthRepository(initial: s);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [authRepositoryProvider.overrideWithValue(auth)],
      child: MaterialApp(
        theme: buildByaheTheme(),
        home: const DeleteAccountScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return auth;
}

void main() {
  testWidgets('signed out: explains and asks to log in first', (tester) async {
    await _pump(tester, null);
    expect(find.text('What is removed'), findsOneWidget);
    expect(find.text('What is kept'), findsOneWidget);
    expect(find.byKey(const Key('delete-login')), findsOneWidget);
    expect(find.byKey(const Key('delete-confirm')), findsNothing);
  });

  testWidgets('signed in: confirm, delete, then says it is done', (
    tester,
  ) async {
    final auth = await _pump(
      tester,
      const AuthSession(
        userId: 'u',
        role: AppRole.customer,
        status: AccountStatus.active,
      ),
    );
    // The button shows a spinner while the dialog is open, so pump by time.
    await tester.tap(find.byKey(const Key('delete-confirm')));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.widgetWithText(TextButton, 'Delete account'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(auth.calls, contains('deleteAccount'));
    expect(find.byKey(const Key('delete-done')), findsOneWidget);
  });
}
