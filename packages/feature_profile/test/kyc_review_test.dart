import 'dart:convert';
import 'dart:typed_data';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_profile/feature_profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

typedef _Saved = ({
  List<String> docs,
  Map<String, String> back,
  Map<String, SendBackReason> why,
  bool face,
  bool live,
});

class _Repo implements KycReviewRepository {
  _Repo(this.item);

  final Map<String, dynamic> item;
  final List<_Saved> saved = [];

  @override
  Future<List<Map<String, dynamic>>> queue() async =>
      saved.isEmpty ? [item] : [];

  @override
  Future<Uint8List> photo(String path) async => _png;

  @override
  Future<Map<String, dynamic>> checkNumber(String docId, String number) async =>
      {};

  @override
  Future<String> photoUrl(String path) async => 'https://example.test/$path';

  KycAutoSettings auto = const KycAutoSettings(
    enabled: true,
    maxOrder: Money(50000),
    maxOpenOrders: 1,
  );

  @override
  Future<KycAutoSettings> autoSettings() async => auto;

  @override
  Future<void> saveAutoSettings(KycAutoSettings s) async => auto = s;

  @override
  Future<void> review({
    required String userId,
    required List<String> documents,
    required Map<String, String> sendBack,
    required Map<String, SendBackReason> reasons,
    required bool documentChecked,
    required bool faceChecked,
    required bool liveChecked,
  }) async => saved.add((
    docs: documents,
    back: sendBack,
    why: reasons,
    face: faceChecked,
    live: liveChecked,
  ));
}

Map<String, dynamic> _item(
  List<String> types, {
  List<String> roles = const ['customer', 'delivery_rider'],
  String? compare,
  bool rider = false,
  bool doubtful = false,
  bool autoPassed = false,
  Map<String, dynamic>? selfieChecks,
}) => {
  'live': {'rider': rider, 'doubtful': doubtful},
  'auto_passed': autoPassed,
  'user_id': 'u1',
  'public_id': 'BYAHE-R0001',
  'roles': roles,
  'documents': [
    for (final t in types)
      {
        'id': 'd-$t',
        'type': t,
        'path': 'u1/$t.webp',
        'checks': t == 'selfie' ? selfieChecks : null,
      },
  ],
  'compare': compare == null
      ? null
      : {'id': 'd-old', 'type': compare, 'path': 'u1/old.webp'},
};

const _history = <String, dynamic>{
  'made': 2,
  'deleted': 2,
  'kept': 1,
  'events': [
    {'kind': 'made', 'scope': 'account', 'day': '2027-03-02'},
    {'kind': 'erased', 'scope': 'account', 'day': '2027-02-01'},
    {'kind': 'deleted', 'scope': 'delivery_rider', 'day': '2027-01-01'},
  ],
};

Future<void> _open(
  WidgetTester tester,
  _Repo repo, {
  AppRole role = AppRole.adminManager,
}) async {
  tester.view.physicalSize = const Size(1280, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        kycReviewRepositoryProvider.overrideWithValue(repo),
        numberHistoryProvider.overrideWith(
          (ref, key) async => NumberHistory.fromJson(
            key.userId == 'u1' ? _history : const {},
          ),
        ),
        authSessionProvider.overrideWithValue(
          AsyncData(
            AuthSession(
              userId: 'staff',
              role: role,
              status: AccountStatus.active,
            ),
          ),
        ),
      ],
      child: MaterialApp(
        theme: buildByaheTheme(),
        home: const Scaffold(body: KycReviewScreen()),
      ),
    ),
  );
  await tester.pumpAndSettle();
  expect(find.text('BYAHE-R0001'), findsOneWidget);
  await tester.tap(find.text('BYAHE-R0001'));
  await tester.pumpAndSettle();
}

bool _enabled(WidgetTester tester, String label) => tester
    .widget<FilledButton>(find.widgetWithText(FilledButton, label))
    .enabled;

void main() {
  testWidgets('shows how often the number was used, days on a tap', (
    tester,
  ) async {
    await _open(tester, _Repo(_item(['government_id', 'selfie'])));
    expect(find.text('This number was used before'), findsOneWidget);
    expect(
      find.text('Account made 2 times, deleted 2 times (kept again 1 time).'),
      findsOneWidget,
    );
    await tester.tap(find.text('This number was used before'));
    await tester.pumpAndSettle();
    expect(find.text('Mar 2, 2027: account made'), findsOneWidget);
    expect(
      find.text('Jan 1, 2027: rider role deleted by the person'),
      findsOneWidget,
    );
  });

  testWidgets('sends back only the bad paper, with its reason', (tester) async {
    final repo = _Repo(
      _item(['government_id', 'selfie', 'nbi_clearance'], rider: true),
    );
    await _open(tester, repo);
    await tester.tap(find.byKey(const Key('send-back-nbi_clearance')));
    await tester.pumpAndSettle();
    for (final t in [
      'I checked the required documents',
      'I manually compared ID and selfie',
      'I independently confirmed the live applicant',
    ]) {
      await tester.tap(find.text(t));
    }
    await tester.pumpAndSettle();
    const label = 'Approve 2, send back 1';
    expect(_enabled(tester, label), isFalse, reason: 'needs a reason');
    await tester.tap(find.byKey(const Key('why-suspicious-nbi_clearance')));
    await tester.pumpAndSettle();
    expect(find.textContaining('We could not accept this'), findsOneWidget);
    // Another reason brings its own words.
    await tester.tap(find.byKey(const Key('why-photo-nbi_clearance')));
    await tester.pumpAndSettle();
    expect(find.textContaining('We could not accept this'), findsNothing);
    await tester.enterText(
      find.byKey(const Key('reason-nbi_clearance')),
      'Blurry',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
    expect(repo.saved.single.back, {'d-nbi_clearance': 'Blurry'});
    expect(repo.saved.single.why, {'d-nbi_clearance': SendBackReason.photo});
    expect(repo.saved.single.docs, hasLength(3));
    expect(repo.saved.single.face, isTrue);
  });

  testWidgets('says who checks the next ID, and keeps typed feedback', (
    tester,
  ) async {
    await _open(tester, _Repo(_item(['government_id', 'selfie'])));
    await tester.tap(find.byKey(const Key('send-back-government_id')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('reason-government_id')),
      'Top is cut off',
    );
    await tester.tap(find.byKey(const Key('why-photo-government_id')));
    await tester.pumpAndSettle();
    expect(find.text('Top is cut off'), findsOneWidget);
    expect(find.textContaining('The system checks the next one'), findsOne);
    await tester.tap(find.byKey(const Key('why-suspicious-government_id')));
    await tester.pumpAndSettle();
    expect(find.textContaining('always comes to staff'), findsOne);
  });

  testWidgets('a new selfie is shown with the ID approved before', (
    tester,
  ) async {
    final repo = _Repo(
      _item(
        ['selfie'],
        roles: ['merchant'],
        compare: 'government_id',
        doubtful: true,
      ),
    );
    await _open(tester, repo);
    expect(find.text('Approved before'), findsOneWidget);
    await tester.tap(find.text('I checked the required documents'));
    await tester.pumpAndSettle();
    expect(_enabled(tester, 'Approve'), isFalse, reason: 'face not compared');
    await tester.tap(find.text('I manually compared ID and selfie'));
    await tester.tap(find.text('I independently confirmed the live applicant'));
    await tester.pumpAndSettle();
    expect(_enabled(tester, 'Approve'), isTrue);
  });

  testWidgets('role papers alone need no face check', (tester) async {
    await _open(tester, _Repo(_item(['drivers_license'])));
    expect(find.text('I manually compared ID and selfie'), findsNothing);
  });

  testWidgets('a complete live selfie needs no video call', (tester) async {
    final repo = _Repo(
      _item(
        ['government_id', 'selfie'],
        roles: ['customer'],
        autoPassed: true,
        selfieChecks: {
          'live': {'oval': true, 'closer': true, 'turn': true, 'colors': false},
        },
      ),
    );
    await _open(tester, repo);
    expect(find.textContaining('already on with a limit'), findsOneWidget);
    expect(find.text('Turned head'), findsOneWidget);
    expect(find.text('No color pictures'), findsOneWidget);
    expect(find.byKey(const Key('live-checked')), findsNothing);
    await tester.tap(find.text('I checked the required documents'));
    await tester.tap(find.text('I manually compared ID and selfie'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Approve'));
    await tester.pumpAndSettle();
    expect(repo.saved.single.live, isFalse);
  });

  testWidgets('the reviewer sees the score and why it waits', (tester) async {
    final repo = _Repo({
      ..._item(['government_id', 'selfie'], roles: ['customer']),
      'face': {
        'result': 'staff',
        'reasons': ['score', 'id_unread'],
        'score': 0.41,
        'table': [
          {'k': 'score', 'v': 0.41, 'need': 0.5, 'r': 'staff'},
          {
            'k': 'score_more',
            'v': [0.4, 0.38],
            'r': 'info',
          },
          {'k': 'color_eyes', 'v': null, 'need': 0.05, 'r': 'info'},
          {'k': 'sharp', 'v': true, 'r': 'pass'},
          {'k': 'adult', 'v': false, 'r': 'fail'},
          {'k': 'id_number', 'v': 'unread', 'r': 'staff'},
          {'k': 'from_a_newer_server', 'v': 1, 'r': 'pass'},
        ],
      },
    });
    await _open(tester, repo);
    // In the list behind and in the case.
    expect(find.text('Face score 0.41'), findsNWidgets(2));
    expect(find.textContaining('not high enough to pass'), findsOneWidget);
    expect(
      find.textContaining('ID number could not be read from the photo'),
      findsOneWidget,
    );
    final table = find.byKey(const Key('check-table'));
    Finder cell(String text) =>
        find.descendant(of: table, matching: find.text(text));
    expect(cell('0.41'), findsOneWidget);
    expect(cell('0.50 or more'), findsOneWidget);
    expect(cell('0.40 and 0.38'), findsOneWidget);
    expect(cell('Not seen'), findsOneWidget);
    expect(cell('Under 18'), findsOneWidget);
    expect(cell('Staff'), findsNWidgets(2));
    expect(cell('Pass'), findsOneWidget);
    expect(cell('Fail'), findsOneWidget);
    expect(cell('Info'), findsNWidgets(2));
  });

  testWidgets('a super admin changes the automatic check', (tester) async {
    final repo = _Repo(_item(['drivers_license']));
    await _open(tester, repo, role: AppRole.superAdmin);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('kyc-auto-edit')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('kyc-auto-pesos')), '50');
    await tester.tap(find.byKey(const Key('kyc-auto-save')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Use ₱100 to'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('kyc-auto-pesos')), '800');
    await tester.enterText(find.byKey(const Key('kyc-face-pass')), '0.2');
    await tester.tap(find.byKey(const Key('kyc-auto-save')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Use 0.36 to 0.90'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('kyc-face-pass')), '0.55');
    await tester.enterText(find.byKey(const Key('kyc-face-reject')), '0.3');
    await tester.enterText(find.byKey(const Key('kyc-auto-open')), '2');
    await tester.tap(find.byKey(const Key('kyc-auto-save')));
    await tester.pumpAndSettle();
    expect(repo.auto.maxOrder, const Money(80000));
    expect(repo.auto.maxOpenOrders, 2);
    expect(repo.auto.facePass, 0.55);
    expect(repo.auto.faceReject, 0.3);
    expect(repo.auto.maxFaceTries, 3);
    expect(repo.auto.needEyes, isFalse);
    expect(find.textContaining('2 open at a time'), findsOneWidget);
  });

  testWidgets('a manager sees the automatic check but cannot change it', (
    tester,
  ) async {
    await _open(tester, _Repo(_item(['drivers_license'])));
    expect(find.byKey(const Key('kyc-auto')), findsOneWidget);
    expect(find.byKey(const Key('kyc-auto-edit')), findsNothing);
  });

  test('the phone check in plain words', () {
    String? result(Map<String, dynamic> row) =>
        checkRowText({'k': 'phone', ...row})?.result;
    expect(result({'v': 'ok', 'app': 'store'}), 'Yes');
    expect(result({'v': 'ok', 'app': 'test'}), 'Yes (test build)');
    expect(result({'v': 'not_real'}), 'Not a normal phone');
    expect(result({'v': 'no_answer', 'why': 'slow'}), 'No answer (slow)');
    expect(result({'v': 'no_answer'}), 'No answer');
  });
}
