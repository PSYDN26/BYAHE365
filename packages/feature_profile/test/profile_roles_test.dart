import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_profile/feature_profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Profiles implements ProfileRepository {
  _Profiles(this.roles);
  final Map<AppRole, AccountStatus> roles;

  // The number was first used as a rider.
  @override
  Future<Profile> myProfile() async => const Profile(
    publicId: 'BYAHE-TEST01',
    role: AppRole.deliveryRider,
    status: AccountStatus.active,
    displayName: 'Test Person',
  );

  @override
  Future<Map<AppRole, AccountStatus>> myRoles() async => roles;

  @override
  Future<void> updateName(String name) async {}
}

Future<void> _open(
  WidgetTester tester,
  ByaheApp app,
  Map<AppRole, AccountStatus> roles, {
  Map<AppRole, AccountStatus>? token,
}) async {
  tester.view.physicalSize = const Size(1080, 3200);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        profileRepositoryProvider.overrideWithValue(_Profiles(roles)),
        myAddressesProvider.overrideWith((_) async => const []),
        myCodEligibleProvider.overrideWith((_) async => false),
        authSessionProvider.overrideWithValue(
          AsyncData(
            AuthSession(
              userId: 'u',
              role: AppRole.deliveryRider,
              status: AccountStatus.active,
              roles: token ?? roles,
            ).forApp(app),
          ),
        ),
      ],
      child: MaterialApp(
        theme: buildByaheTheme(),
        home: const Scaffold(body: ProfileView()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

String _role(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('profile-role'))).data!;

void main() {
  const active = AccountStatus.active;

  testWidgets('customer app shows Customer for a number that is also a rider', (
    tester,
  ) async {
    await _open(tester, ByaheApp.customer, const {
      AppRole.deliveryRider: active,
      AppRole.customer: active,
      AppRole.merchant: AccountStatus.pendingReview,
    });
    expect(_role(tester), 'Customer');
    final others = find.byKey(const Key('profile-other-roles'));
    Finder inOthers(String t) =>
        find.descendant(of: others, matching: find.text(t));
    expect(inOthers('Delivery rider'), findsOneWidget);
    expect(inOthers('Active'), findsOneWidget);
    expect(inOthers('Merchant'), findsOneWidget);
    expect(inOthers('Not approved yet'), findsOneWidget);
    expect(inOthers('Customer'), findsNothing);
    // The customer's own ID check, not the rider's documents.
    expect(find.text('Verify Your Identity'), findsOneWidget);
    expect(find.text('Not verified'), findsOneWidget);
  });

  testWidgets('rider app shows Delivery rider and lists Customer', (
    tester,
  ) async {
    await _open(tester, ByaheApp.partner, const {
      AppRole.deliveryRider: active,
      AppRole.customer: active,
    });
    expect(_role(tester), 'Delivery rider');
    expect(find.text('Customer'), findsOneWidget);
  });

  testWidgets('a ban newer than the token shows', (tester) async {
    await _open(
      tester,
      ByaheApp.customer,
      const {
        AppRole.customer: active,
        AppRole.deliveryRider: AccountStatus.suspended,
      },
      token: const {AppRole.customer: active, AppRole.deliveryRider: active},
    );
    expect(find.text('Banned'), findsOneWidget);
  });

  testWidgets('one role only: no other-accounts card', (tester) async {
    await _open(tester, ByaheApp.customer, const {AppRole.customer: active});
    expect(_role(tester), 'Customer');
    expect(find.byKey(const Key('profile-other-roles')), findsNothing);
  });
}
