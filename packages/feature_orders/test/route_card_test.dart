import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/feature_orders.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Order _order(String status) => Order.fromRow({
  'id': 'o1',
  'code': 'BY-1',
  'service': 'express',
  'status': status,
  'customer_id': 'c1',
  'rider_id': 'r1',
  'items_total_centavos': 0,
  'delivery_fee_centavos': 4900,
  'rider_pay_centavos': 3920,
  'deposit_centavos': 0,
  'cash_due_centavos': 4900,
  'if_missing': 'remove',
  'pickup_text': 'A',
  'dropoff_text': 'B',
  'placed_at': DateTime.now().toUtc().toIso8601String(),
  'version': 1,
});

class _Routes implements OrderRouteRepository {
  _Routes({this.off});
  bool confirmed = false;
  bool? off;
  int checks = 0;

  @override
  Future<OrderRoute?> route(String orderId) async => OrderRoute(
    polyline6: '',
    distanceM: 2400,
    confirmedAt: confirmed ? DateTime.now() : null,
  );

  @override
  Future<void> confirm(String orderId) async => confirmed = true;

  @override
  Future<RouteCheck> check(String orderId) async {
    checks++;
    return (off: off, meters: off == null ? null : 450);
  }
}

Widget _app(Widget child, _Routes repo) => ProviderScope(
  overrides: [orderRouteRepositoryProvider.overrideWithValue(repo)],
  child: MaterialApp(
    theme: buildByaheTheme(),
    home: Scaffold(body: child),
  ),
);

void main() {
  testWidgets('before pick-up the rider confirms the route', (tester) async {
    final repo = _Routes();
    await tester.pumpWidget(
      _app(RiderRouteCard(order: _order('accepted')), repo),
    );
    await tester.pumpAndSettle();
    expect(find.text('Suggested route · 2.4 km'), findsOneWidget);
    expect(find.textContaining('the fee stays the same'), findsOneWidget);
    await tester.tap(find.byKey(const Key('route-confirm')));
    await tester.pumpAndSettle();
    expect(repo.confirmed, isTrue);
    expect(find.byKey(const Key('route-confirmed')), findsOneWidget);
    expect(find.byKey(const Key('route-confirm')), findsNothing);
  });

  testWidgets('after pick-up: a warning only when off the route', (
    tester,
  ) async {
    final repo = _Routes(off: true);
    await tester.pumpWidget(
      _app(RiderRouteCard(order: _order('picked_up')), repo),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('off-route')), findsOneWidget);
    expect(find.textContaining('about 450 m'), findsOneWidget);
    expect(find.textContaining('fee stays the same'), findsOneWidget);
  });

  testWidgets('the banner clears when back on the route', (tester) async {
    final repo = _Routes(off: true);
    await tester.pumpWidget(
      _app(
        const OffRouteBanner(orderId: 'o1', every: Duration(seconds: 5)),
        repo,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('off-route')), findsOneWidget);
    repo.off = false;
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('off-route')), findsNothing);
    expect(repo.checks, 2);
  });

  testWidgets('no route step after delivery', (tester) async {
    await tester.pumpWidget(
      _app(RiderRouteCard(order: _order('delivered')), _Routes()),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('route-card')), findsNothing);
    expect(find.byKey(const Key('off-route')), findsNothing);
  });

  test('OrderRoute reads the server row', () {
    final r = OrderRoute.fromRow(const {
      'polyline6': 'abc',
      'distance_m': 1500,
      'confirmed_at': null,
      'off_route_since': null,
    });
    expect(r.confirmed, isFalse);
    expect(r.distanceM, 1500);
    expect(const NetworkFailure(), isA<AppFailure>());
  });
}
