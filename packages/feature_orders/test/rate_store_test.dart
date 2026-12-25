import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/feature_orders.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Order _order(String status, {String? store = 's1'}) => Order.fromRow({
  'id': 'o1',
  'code': 'BY-1',
  'service': 'food',
  'status': status,
  'customer_id': 'c1',
  'store_id': store,
  'items_total_centavos': 20000,
  'delivery_fee_centavos': 4900,
  'rider_pay_centavos': 3920,
  'deposit_centavos': 0,
  'cash_due_centavos': 24900,
  'if_missing': 'remove',
  'pickup_text': 'A',
  'dropoff_text': 'B',
  'placed_at': DateTime.now().toUtc().toIso8601String(),
  'version': 1,
});

class _Ratings implements RatingRepository {
  _Ratings({this.given, this.error});
  int? given;
  AppFailure? error;
  final sent = <(int, String?)>[];

  @override
  Future<int?> myStars(String orderId) async => given;

  @override
  Future<void> rate(String orderId, int stars, {String? note}) async {
    if (error case final e?) throw e;
    sent.add((stars, note));
    given = stars;
  }
}

Widget _app(Order o, _Ratings repo) => ProviderScope(
  overrides: [
    ratingRepositoryProvider.overrideWithValue(repo),
    storeProvider('s1').overrideWith((_) async => throw const NetworkFailure()),
  ],
  child: MaterialApp(
    theme: buildByaheTheme(),
    home: Scaffold(
      body: SingleChildScrollView(child: RateStoreCard(order: o)),
    ),
  ),
);

void main() {
  testWidgets('rate a delivered order once, with a private note', (
    tester,
  ) async {
    final repo = _Ratings();
    await tester.pumpWidget(_app(_order('delivered'), repo));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('rate-send')));
    await tester.pumpAndSettle();
    expect(find.text('Tap the stars first.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('rate-star-4')));
    await tester.enterText(find.byKey(const Key('rate-note')), 'Hot and fast');
    await tester.tap(find.byKey(const Key('rate-send')));
    await tester.pumpAndSettle();
    expect(repo.sent.single, (4, 'Hot and fast'));
    expect(find.byKey(const Key('rate-done')), findsOneWidget);
    expect(find.byKey(const Key('rate-send')), findsNothing);
  });

  testWidgets('already rated: shows the stars, no form', (tester) async {
    await tester.pumpWidget(_app(_order('delivered'), _Ratings(given: 5)));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('rate-done')), findsOneWidget);
    expect(find.byKey(const Key('rate-note')), findsNothing);
  });

  testWidgets('a refusal shows the reason', (tester) async {
    final repo = _Ratings(
      error: const RejectedFailure('Ratings close 7 days after delivery.'),
    );
    await tester.pumpWidget(_app(_order('delivered'), repo));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('rate-star-2')));
    await tester.tap(find.byKey(const Key('rate-send')));
    await tester.pumpAndSettle();
    expect(find.text('Ratings close 7 days after delivery.'), findsOneWidget);
  });

  testWidgets('no card before delivery or for parcels', (tester) async {
    await tester.pumpWidget(_app(_order('preparing'), _Ratings()));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('rate-store')), findsNothing);
    await tester.pumpWidget(_app(_order('delivered', store: null), _Ratings()));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('rate-store')), findsNothing);
  });
}
