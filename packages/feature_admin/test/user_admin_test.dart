import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_admin/feature_admin.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'bans_admin_test.dart' show FakeBans;

class _FakeUsers implements UserAdminRepository {
  final calls = <String>[];

  @override
  Future<List<UserRow>> users({String? query, String? filter}) async {
    calls.add('users:${query ?? ''}:${filter ?? ''}');
    return [
      UserRow.fromRow(const {
        'id': 'u1',
        'public_id': 'BYAHE-AAAA22',
        'display_name': 'Rina Rider',
        'phone': '+639170000001',
        'role': 'customer',
        'status': 'active',
        'roles': {'customer': 'active', 'delivery_rider': 'pending_review'},
        'created_at': '2026-12-20T00:00:00Z',
      }),
      UserRow.fromRow(const {
        'id': 'u2',
        'public_id': 'BYAHE-BBBB33',
        'display_name': 'Carla CSR',
        'email': 'csr001@example.test',
        'role': 'csr',
        'status': 'active',
        'roles': {'csr': 'active'},
        'created_at': '2026-12-21T00:00:00Z',
        'last_sign_in_at': '2026-12-22T01:00:00Z',
      }),
    ];
  }

  @override
  Future<List<AuditRow>> audit(String userId) async => [
    AuditRow(at: DateTime.utc(2026, 12, 22), action: 'staff.setup'),
  ];

  @override
  Future<void> setAccountStatus(
    String userId,
    AccountStatus status, {
    String? note,
  }) async => calls.add('status:$userId:${status.wire}');

  @override
  Future<void> setRole(String userId, AppRole role) async =>
      calls.add('role:$userId:${role.wire}');

  @override
  Future<String> setupCode(String email, AppRole role) async {
    calls.add('code:$email:${role.wire}');
    return 'ABCDE-FGH23';
  }

  @override
  Future<void> signOutEverywhere(String userId) async =>
      calls.add('signout:$userId');
}

Future<_FakeUsers> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1600, 2400);
  addTearDown(tester.view.reset);
  final fake = _FakeUsers();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        userAdminRepositoryProvider.overrideWithValue(fake),
        banRepositoryProvider.overrideWithValue(FakeBans()),
      ],
      child: MaterialApp(
        theme: buildByaheTheme(),
        home: const Scaffold(body: UserManagement()),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return fake;
}

void main() {
  testWidgets('lists people with every role and filters', (tester) async {
    final fake = await _pump(tester);
    expect(find.text('Rina Rider'), findsOneWidget);
    expect(find.text('Delivery rider (waiting)'), findsOneWidget);
    expect(find.text('Customer support'), findsOneWidget);
    await tester.tap(find.byKey(const Key('user-filter-staff')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('user-search')), 'carla');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(fake.calls, ['users::', 'users::staff', 'users:carla:staff']);
  });

  testWidgets('add staff shows the one-time code', (tester) async {
    final fake = await _pump(tester);
    await tester.tap(find.byKey(const Key('staff-add')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('staff-new-email')),
      'new.csr@example.test',
    );
    await tester.tap(find.byKey(const Key('staff-new-save')));
    await tester.pumpAndSettle();
    expect(fake.calls.last, 'code:new.csr@example.test:csr');
    expect(find.byKey(const Key('setup-code-value')), findsOneWidget);
    expect(find.text('ABCDE-FGH23'), findsOneWidget);
  });

  testWidgets('staff detail: reset code, sign out everywhere, activity', (
    tester,
  ) async {
    final fake = await _pump(tester);
    await tester.tap(find.byKey(const Key('user-row-u2')));
    await tester.pumpAndSettle();
    expect(find.textContaining('staff.setup'), findsOneWidget);
    await tester.tap(find.byKey(const Key('user-sign-out')));
    await tester.pumpAndSettle();
    expect(fake.calls, contains('signout:u2'));
    await tester.tap(find.byKey(const Key('user-new-code')));
    await tester.pumpAndSettle();
    expect(fake.calls, contains('code:csr001@example.test:csr'));
  });

  testWidgets('customers get no reset-code button and are banned, not held', (
    tester,
  ) async {
    await _pump(tester);
    await tester.tap(find.byKey(const Key('user-row-u1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('user-new-code')), findsNothing);
    expect(find.byKey(const Key('user-hold')), findsNothing);
    expect(find.byKey(const Key('person-ban')), findsOneWidget);
  });
}
