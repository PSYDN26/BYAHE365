import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_auth/feature_auth.dart';
import 'package:feature_auth/src/screens.dart';
import 'package:feature_auth/testing.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _riderBan = AccountBan(
  id: 7,
  scope: BanScope.rider,
  reason: BanReason.cash,
  cashOwedCentavos: 90000,
);

Future<FakeAuthRepository> _pump(
  WidgetTester tester, {
  required Map<AppRole, AccountStatus> roles,
  required List<AccountBan> bans,
}) async {
  tester.view.physicalSize = const Size(1080, 3000);
  addTearDown(tester.view.reset);
  final auth = FakeAuthRepository(
    initial: AuthSession(
      userId: 'user-1',
      role: AppRole.customer,
      status: AccountStatus.active,
      roles: roles,
    ),
  )..banned = bans;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        currentAppProvider.overrideWithValue(ByaheApp.partner),
      ],
      child: MaterialApp(
        theme: buildByaheTheme(),
        home: const PendingScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return auth;
}

void main() {
  test('a banned role opens the ban page, also when never applied for', () {
    // The server adds the banned role to the roles of the number, so the
    // Rider app does not offer "Apply as a rider".
    const s = AuthSession(
      userId: 'u',
      role: AppRole.customer,
      status: AccountStatus.active,
      roles: {
        AppRole.customer: AccountStatus.active,
        AppRole.deliveryRider: AccountStatus.suspended,
      },
    );
    String? go(ByaheApp app) => authRedirect(
      location: '/home',
      session: s,
      config: AuthConfig(app: app, tagline: ''),
      backendReady: true,
    );
    expect(go(ByaheApp.partner), AuthPaths.pending);
    expect(go(ByaheApp.customer), isNull);
  });

  testWidgets('rider ban: reason, cash, one request for a review', (
    tester,
  ) async {
    final auth = await _pump(
      tester,
      roles: const {
        AppRole.customer: AccountStatus.active,
        AppRole.deliveryRider: AccountStatus.suspended,
      },
      bans: const [_riderBan],
    );
    expect(find.text('You are banned as a rider'), findsOneWidget);
    expect(find.textContaining('other Byahe365 accounts'), findsOneWidget);
    expect(find.text('Reason: Cash not handed in'), findsOneWidget);
    expect(find.text('The ban has no end date.'), findsOneWidget);
    expect(find.textContaining('900.00'), findsOneWidget);

    await tester.tap(find.byKey(const Key('ban-appeal')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('ban-appeal-text')),
      'I gave it to the office.',
    );
    await tester.tap(find.byKey(const Key('ban-appeal-send')));
    await tester.pumpAndSettle();
    expect(auth.calls, contains('appealBan:7:I gave it to the office.'));
    expect(find.byKey(const Key('ban-appealed')), findsOneWidget);
    expect(find.byKey(const Key('ban-appeal')), findsNothing);
  });

  testWidgets('total ban with an end date', (tester) async {
    await _pump(
      tester,
      roles: const {
        AppRole.customer: AccountStatus.suspended,
        AppRole.deliveryRider: AccountStatus.suspended,
      },
      bans: [
        AccountBan(
          id: 8,
          scope: BanScope.account,
          reason: BanReason.repeated,
          endsAt: DateTime.utc(2027, 1, 5, 4, 30),
        ),
      ],
    );
    expect(find.text('Your account is banned'), findsOneWidget);
    expect(
      find.text('The ban ends on Jan 5, 2027, 12:30 PM.'),
      findsOneWidget,
    );
  });
}
