import 'dart:convert';
import 'dart:typed_data';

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
  Future<void> review({
    required String userId,
    required List<String> documents,
    required Map<String, String> sendBack,
    required bool documentChecked,
    required bool faceChecked,
    required bool liveChecked,
  }) async => saved.add((
    docs: documents,
    back: sendBack,
    face: faceChecked,
    live: liveChecked,
  ));
}

Map<String, dynamic> _item(
  List<String> types, {
  List<String> roles = const ['customer', 'delivery_rider'],
  String? compare,
}) => {
  'user_id': 'u1',
  'public_id': 'BYAHE-R0001',
  'roles': roles,
  'documents': [
    for (final t in types)
      {'id': 'd-$t', 'type': t, 'path': 'u1/$t.webp', 'checks': null},
  ],
  'compare': compare == null
      ? null
      : {'id': 'd-old', 'type': compare, 'path': 'u1/old.webp'},
};

Future<void> _open(WidgetTester tester, _Repo repo) async {
  tester.view.physicalSize = const Size(1280, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [kycReviewRepositoryProvider.overrideWithValue(repo)],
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
  testWidgets('sends back only the bad paper, with its reason', (tester) async {
    final repo = _Repo(_item(['government_id', 'selfie', 'nbi_clearance']));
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
    await tester.enterText(
      find.byKey(const Key('reason-nbi_clearance')),
      'Blurry',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
    expect(repo.saved.single.back, {'d-nbi_clearance': 'Blurry'});
    expect(repo.saved.single.docs, hasLength(3));
    expect(repo.saved.single.face, isTrue);
  });

  testWidgets('a new selfie is shown with the ID approved before', (
    tester,
  ) async {
    final repo = _Repo(
      _item(['selfie'], roles: ['merchant'], compare: 'government_id'),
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
}
