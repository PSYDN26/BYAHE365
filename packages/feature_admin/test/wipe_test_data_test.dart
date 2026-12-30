import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_admin/feature_admin.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Repo implements WipeRepository {
  _Repo({this.filesLeft = 0, this.error});
  final int filesLeft;
  final AppFailure? error;
  final List<String> wiped = [];

  WipeCounts _counts(int left) => WipeCounts(
    accounts: 4,
    staff: 1,
    stores: 2,
    orders: 7,
    files: 15,
    filesLeft: left,
  );

  @override
  Future<WipeCounts> preview() async => _counts(0);

  @override
  Future<WipeCounts> wipe(String confirm) async {
    wiped.add(confirm);
    if (error case final e?) throw e;
    return _counts(filesLeft);
  }
}

Future<void> _pump(
  WidgetTester tester,
  _Repo repo, {
  Stage stage = Stage.staging,
  AppRole role = AppRole.superAdmin,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        wipeRepositoryProvider.overrideWithValue(repo),
        appEnvProvider.overrideWithValue(
          AppEnv(stage: stage, supabaseUrl: '', supabasePublishableKey: ''),
        ),
        authSessionProvider.overrideWithValue(
          AsyncData(
            AuthSession(
              userId: 'u',
              role: role,
              status: AccountStatus.active,
            ),
          ),
        ),
      ],
      child: MaterialApp(
        theme: buildByaheTheme(),
        home: const Scaffold(body: WipeTestDataCard()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openAndType(WidgetTester tester, String words) async {
  await tester.tap(find.text('Wipe test data'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const Key('wipe-words')), words);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('hidden on production and for other staff', (tester) async {
    await _pump(tester, _Repo(), stage: Stage.prod);
    expect(find.text('Wipe test data'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await _pump(tester, _Repo(), role: AppRole.adminManager);
    expect(find.text('Wipe test data'), findsNothing);
  });

  testWidgets('needs the exact words, then wipes once', (tester) async {
    final repo = _Repo();
    await _pump(tester, repo);
    await _openAndType(tester, 'wipe');
    expect(find.text('Staff accounts (CSR and managers)'), findsOneWidget);
    expect(find.text('15'), findsOneWidget);
    await tester.tap(find.byKey(const Key('wipe-go')));
    await tester.pumpAndSettle();
    expect(repo.wiped, isEmpty);

    await tester.enterText(
      find.byKey(const Key('wipe-words')),
      'WIPE STAGING',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('wipe-go')));
    await tester.pumpAndSettle();
    expect(repo.wiped, ['WIPE STAGING']);
    expect(find.text('Test data is wiped'), findsOneWidget);
  });

  testWidgets('says when files are left', (tester) async {
    await _pump(tester, _Repo(filesLeft: 3));
    await _openAndType(tester, 'WIPE STAGING');
    await tester.tap(find.byKey(const Key('wipe-go')));
    await tester.pumpAndSettle();
    expect(find.textContaining('3 uploaded files'), findsOneWidget);
  });

  testWidgets('shows the refusal and does not claim a wipe', (tester) async {
    await _pump(
      tester,
      _Repo(
        error: const RejectedFailure(
          'This works on staging only.',
          code: 'not_staging',
        ),
      ),
    );
    await _openAndType(tester, 'WIPE STAGING');
    await tester.tap(find.byKey(const Key('wipe-go')));
    await tester.pumpAndSettle();
    expect(find.text('This works on staging only.'), findsOneWidget);
    expect(find.text('Test data is wiped'), findsNothing);
  });
}
