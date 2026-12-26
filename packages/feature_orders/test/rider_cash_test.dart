import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/feature_orders.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Repo implements RiderCashRepository {
  _Repo(this.cash, {this.fail = false});
  final RiderCash cash;
  final bool fail;

  @override
  Future<RiderCash> mine() async {
    if (fail) throw const NetworkFailure();
    return cash;
  }
}

Widget _app(_Repo repo) => ProviderScope(
  overrides: [riderCashRepositoryProvider.overrideWithValue(repo)],
  child: MaterialApp(
    theme: buildByaheTheme(),
    home: const Scaffold(body: RiderCashCard()),
  ),
);

void main() {
  test('RiderCash reads the server and knows the limit', () {
    final c = RiderCash.fromJson(const {
      'owed_centavos': 600000,
      'limit_centavos': 500000,
      'last_remit_at': null,
    });
    expect(c.overLimit, isTrue);
    expect(c.used, 1);
    expect(
      const RiderCash(owed: Money(125000), limit: Money(500000)).used,
      0.25,
    );
  });

  testWidgets('under the limit: amount and a calm note', (tester) async {
    await tester.pumpWidget(
      _app(_Repo(const RiderCash(owed: Money(125000), limit: Money(500000)))),
    );
    await tester.pumpAndSettle();
    expect(find.text('₱1,250 of ₱5,000'), findsOneWidget);
    expect(find.textContaining('before it reaches the limit'), findsOneWidget);
  });

  testWidgets('over the limit: tells the rider to hand in cash', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(_Repo(const RiderCash(owed: Money(520000), limit: Money(500000)))),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('reached the cash limit'), findsOneWidget);
  });

  testWidgets('an error hides the card instead of blocking jobs', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        _Repo(
          const RiderCash(owed: Money.zero, limit: Money(500000)),
          fail: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('rider-cash')), findsNothing);
  });
}
