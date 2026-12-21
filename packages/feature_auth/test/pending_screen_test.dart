import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_auth/src/screens.dart';
import 'package:feature_auth/testing.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('pending page refreshes the token without logging out', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    addTearDown(tester.view.reset);
    final auth = FakeAuthRepository(
      initial: const AuthSession(
        userId: 'user-1',
        role: null,
        status: AccountStatus.active,
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authRepositoryProvider.overrideWithValue(auth)],
        child: MaterialApp(
          theme: buildByaheTheme(),
          home: const PendingScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(auth.calls, ['refreshSession']);
    expect(find.text('Setting up your account'), findsOneWidget);
    expect(find.textContaining('log in again'), findsNothing);

    await tester.tap(find.byKey(const Key('pending-check-again')));
    await tester.pumpAndSettle();
    expect(auth.calls, ['refreshSession', 'refreshSession']);
  });
}
