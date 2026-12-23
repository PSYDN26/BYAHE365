import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_auth/feature_auth.dart';
import 'package:feature_auth/src/screens.dart';
import 'package:feature_auth/testing.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Waiting implements WaitingRepository {
  _Waiting(this.docs);
  final List<Map<String, String>> docs;

  @override
  Future<Application> application(AppRole role) async => Application.fromJson({
    'role': role.wire,
    'status': 'pending_review',
    'required': const ['government_id', 'business_permit'],
    'documents': docs,
  });

  @override
  Future<List<Promo>> promos(AppRole role) async => const [];
}

Future<void> _pumpMerchant(WidgetTester tester, WaitingRepository w) async {
  tester.view.physicalSize = const Size(1080, 3000);
  addTearDown(tester.view.reset);
  const pending = AuthSession(
    userId: 'user-1',
    role: AppRole.merchant,
    status: AccountStatus.pendingReview,
    roles: {AppRole.merchant: AccountStatus.pendingReview},
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(
          FakeAuthRepository(initial: pending),
        ),
        waitingRepositoryProvider.overrideWithValue(w),
      ],
      child: MaterialApp(
        theme: buildByaheTheme(),
        home: const PendingScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('all documents sent: offers to view them, not send again', (
    tester,
  ) async {
    await _pumpMerchant(
      tester,
      _Waiting(const [
        {'type': 'government_id', 'status': 'submitted'},
        {'type': 'business_permit', 'status': 'submitted'},
      ]),
    );
    expect(find.byKey(const Key('pending-view-docs')), findsOneWidget);
    expect(find.byKey(const Key('pending-send-docs')), findsNothing);
  });

  testWidgets('a missing or sent-back document still asks to send', (
    tester,
  ) async {
    await _pumpMerchant(
      tester,
      _Waiting(const [
        {'type': 'government_id', 'status': 'submitted'},
        {'type': 'business_permit', 'status': 'rejected'},
      ]),
    );
    expect(find.byKey(const Key('pending-send-docs')), findsOneWidget);
    expect(find.byKey(const Key('pending-view-docs')), findsNothing);
  });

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

  testWidgets('approval shows a welcome note without signing in again', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    addTearDown(tester.view.reset);
    const pending = AuthSession(
      userId: 'user-1',
      role: AppRole.deliveryRider,
      status: AccountStatus.pendingReview,
      roles: {AppRole.deliveryRider: AccountStatus.pendingReview},
    );
    final auth = FakeAuthRepository(initial: pending);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(auth),
          authConfigProvider.overrideWithValue(
            const AuthConfig(app: ByaheApp.partner, tagline: 't'),
          ),
          currentAppProvider.overrideWithValue(ByaheApp.partner),
        ],
        child: MaterialApp(
          theme: buildByaheTheme(),
          home: const PendingScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('approved-note')), findsNothing);

    // The reviewer approves; the page looks again by itself after 30 s.
    auth.nextRefresh = const AuthSession(
      userId: 'user-1',
      role: AppRole.deliveryRider,
      status: AccountStatus.active,
      roles: {AppRole.deliveryRider: AccountStatus.active},
    );
    await tester.pump(const Duration(seconds: 31));
    await tester.pump();
    expect(find.byKey(const Key('approved-note')), findsOneWidget);
    expect(find.textContaining('You are approved as'), findsOneWidget);
  });
}
