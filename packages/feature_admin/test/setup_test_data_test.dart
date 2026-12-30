import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_admin/feature_admin.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Repo implements QaAccountsRepository {
  _Repo(this._saved, {this.error});
  final QaSaved _saved;
  final AppFailure? error;
  final List<List<String>> calls = [];

  @override
  Future<QaSaved> saved() async => _saved;

  @override
  Future<QaResult> setUp({
    required String merchant,
    required String rider,
    required String password,
  }) async {
    calls.add([merchant, rider, password]);
    if (error case final e?) throw e;
    return const QaResult(
      store: 'QA Kusina',
      items: 6,
      merchant: 'Maria',
      rider: 'Juan',
    );
  }

  @override
  Future<QaRiderCash> nearCashLimit() async {
    if (error case final e?) throw e;
    return const QaRiderCash(
      rider: 'Juan',
      orders: 45,
      owed: Money(499900),
      limit: Money(500000),
    );
  }
}

Future<void> _open(
  WidgetTester tester,
  _Repo repo, {
  String button = 'Set up test accounts',
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        qaAccountsRepositoryProvider.overrideWithValue(repo),
        appEnvProvider.overrideWithValue(
          const AppEnv(
            stage: Stage.staging,
            supabaseUrl: '',
            supabasePublishableKey: '',
          ),
        ),
        authSessionProvider.overrideWithValue(
          const AsyncData(
            AuthSession(
              userId: 'u',
              role: AppRole.superAdmin,
              status: AccountStatus.active,
            ),
          ),
        ),
      ],
      child: MaterialApp(
        theme: buildByaheTheme(),
        home: const Scaffold(body: TestToolsCard()),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text(button));
  await tester.pumpAndSettle();
}

Future<void> _go(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('qa-go')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('first time: asks for both numbers and a password', (
    tester,
  ) async {
    final repo = _Repo(const QaSaved());
    await _open(tester, repo);
    await _go(tester);
    expect(find.byKey(const Key('qa-error')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('qa-merchant')), '09170000001');
    await tester.enterText(find.byKey(const Key('qa-rider')), '09170000001');
    await tester.enterText(find.byKey(const Key('qa-password')), 'abc12!');
    await _go(tester);
    expect(find.text('Use two different numbers.'), findsOneWidget);
    expect(repo.calls, isEmpty);
    await tester.enterText(find.byKey(const Key('qa-rider')), '09170000002');
    await _go(tester);
    expect(repo.calls, [
      ['09170000001', '09170000002', 'abc12!'],
    ]);
    expect(find.text('Test accounts are ready'), findsOneWidget);
  });

  testWidgets('next time: one tap with what was saved', (tester) async {
    final repo = _Repo(
      const QaSaved(
        merchant: '+639170000001',
        rider: '+639170000002',
        hasPassword: true,
      ),
    );
    await _open(tester, repo);
    await _go(tester);
    expect(repo.calls, [
      ['09170000001', '09170000002', ''],
    ]);
  });

  testWidgets('shows the refusal', (tester) async {
    final repo = _Repo(
      const QaSaved(
        merchant: '+639170000001',
        rider: '+639170000002',
        hasPassword: true,
      ),
      error: const RejectedFailure('Lift the ban first.', code: 'blocked'),
    );
    await _open(tester, repo);
    await _go(tester);
    expect(find.text('Lift the ban first.'), findsOneWidget);
    expect(find.text('Test accounts are ready'), findsNothing);
  });

  testWidgets('adds completed orders near the cash limit', (tester) async {
    const button = 'Add completed orders for the rider';
    await _open(tester, _Repo(const QaSaved()), button: button);
    await tester.tap(find.byKey(const Key('rider-cash-go')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Added 45 completed orders'), findsOneWidget);
    expect(find.textContaining('₱4,999 of ₱5,000'), findsOneWidget);
  });

  testWidgets('says when there is no test rider yet', (tester) async {
    await _open(
      tester,
      _Repo(
        const QaSaved(),
        error: const RejectedFailure('Set up first.', code: 'no_test_rider'),
      ),
      button: 'Add completed orders for the rider',
    );
    await tester.tap(find.byKey(const Key('rider-cash-go')));
    await tester.pumpAndSettle();
    expect(find.text('Set up first.'), findsOneWidget);
    expect(find.byKey(const Key('rider-cash-done')), findsNothing);
  });
}
