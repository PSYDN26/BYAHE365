import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_admin/feature_admin.dart';
import 'package:feature_profile/feature_profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class FakeBans implements BanRepository {
  final calls = <String>[];
  BanTarget target = BanTarget.fromJson(const {
    'user_id': 'u1',
    'public_id': 'BYAHE-AAAA22',
    'name': 'Rina Rider',
    'phone': '+639170000001',
    'staff': false,
    'roles': {'customer': 'active', 'delivery_rider': 'active'},
    'banned': <String>['merchant'],
    'past_bans': 2,
    'cash_owed_centavos': 90000,
    'work': {
      'delivery_rider': {'to_release': 0, 'to_finish': 1},
      'account': {'to_finish': 1, 'own_cancel': 2},
    },
  });
  BanResult result = const BanResult(finishing: true);

  @override
  Future<BanTarget> lookup({String? userId, PhoneNumber? phone}) async {
    calls.add('lookup:${userId ?? phone?.e164}');
    return target;
  }

  @override
  Future<BanResult> ban(
    BanTarget target,
    BanScope scope,
    BanReason reason, {
    int? days,
    String? note,
  }) async {
    calls.add('ban:${target.phone}:${scope.wire}:${reason.wire}:$days:$note');
    return result;
  }

  @override
  Future<void> lift(int id, String note) async => calls.add('lift:$id:$note');

  @override
  Future<List<BanRow>> list({
    String? query,
    bool ended = false,
    String? userId,
  }) async => ended
      ? []
      : [
          BanRow.fromRow(const {
            'id': 5,
            'scope': 'delivery_rider',
            'reason': 'fraud',
            'created_at': '2026-12-29T04:00:00Z',
            'phone_last4': '0088',
            'appeal': 'It was my brother.',
          }),
        ];
}

Future<FakeBans> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1600, 2400);
  addTearDown(tester.view.reset);
  final fake = FakeBans();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        banRepositoryProvider.overrideWithValue(fake),
        numberHistoryProvider.overrideWith(
          (ref, key) async => NumberHistory(
            made: 3,
            deleted: 2,
            lines: ['asked for ${key.phone}'],
          ),
        ),
      ],
      child: MaterialApp(
        theme: buildByaheTheme(),
        home: const Scaffold(body: BansAdmin()),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return fake;
}

Future<void> _pick(WidgetTester tester, String key, String text) async {
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

Future<void> _find(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('ban-number')));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const Key('ban-phone')), '0917 000 0001');
  await tester.tap(find.byKey(const Key('ban-find')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('ban a number as rider for 30 days', (tester) async {
    final fake = await _pump(tester);
    await _find(tester);
    expect(fake.calls, contains('lookup:+639170000001'));
    expect(find.byKey(const Key('ban-past')), findsOneWidget);
    expect(
      find.text('Account made 3 times, deleted 2 times.'),
      findsOneWidget,
    );
    expect(find.text('Store owner (banned)'), findsOneWidget);

    // Nothing is chosen yet: no ban by accident.
    await tester.tap(find.byKey(const Key('ban-save')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ban-error')), findsOneWidget);

    await tester.tap(find.byKey(const Key('ban-scope-delivery_rider')));
    await tester.pumpAndSettle();
    expect(find.textContaining('the rider finishes it first'), findsOneWidget);
    expect(find.textContaining('₱900'), findsOneWidget);
    await _pick(tester, 'ban-reason', 'Cash not handed in');
    await _pick(tester, 'ban-days', '30 days');
    await tester.tap(find.byKey(const Key('ban-save')));
    await tester.pumpAndSettle();
    expect(
      fake.calls,
      contains('ban:+639170000001:delivery_rider:cash_not_returned:30:null'),
    );
    expect(find.textContaining('finishes one delivery first'), findsOneWidget);
  });

  testWidgets('deposits to give back are shown', (tester) async {
    final fake = await _pump(tester);
    fake.result = const BanResult(deposits: ['BY-000123']);
    await _find(tester);
    await tester.tap(find.byKey(const Key('ban-scope-account')));
    await _pick(tester, 'ban-reason', 'Fraud or a scam');
    await tester.tap(find.byKey(const Key('ban-save')));
    await tester.pumpAndSettle();
    expect(find.textContaining('BY-000123'), findsOneWidget);
  });

  testWidgets('a staff number cannot be banned here', (tester) async {
    final fake = await _pump(tester);
    fake.target = const BanTarget(phone: '+639170000002', staff: true);
    await _find(tester);
    expect(find.byKey(const Key('ban-staff')), findsOneWidget);
    expect(find.byKey(const Key('ban-save')), findsNothing);
  });

  testWidgets('the list shows the request and lifts with a note', (
    tester,
  ) async {
    final fake = await _pump(tester);
    expect(find.text('Number ending in 0088'), findsOneWidget);
    expect(find.textContaining('It was my brother.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('ban-lift-5')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('ban-lift-note')), 'Proof ok');
    await tester.tap(find.byKey(const Key('ban-lift-save')));
    await tester.pumpAndSettle();
    expect(fake.calls, contains('lift:5:Proof ok'));
  });
}
