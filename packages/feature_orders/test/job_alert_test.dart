import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_maps/byahe_maps.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/feature_orders.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class _Repo implements OrderRepository {
  List<PoolJob> pool = const [];
  bool online = true;
  Object orderError = const RejectedFailure(
    'You cannot see this order.',
    code: orderHiddenCode,
  );

  @override
  Stream<Order> watch(String orderId) => Stream.error(orderError);

  @override
  Stream<List<Order>> watchMine() => Stream.value(const []);

  @override
  Future<List<PoolJob>> riderPool() async => pool;

  @override
  Future<bool> riderIsOnline() async => online;

  @override
  Future<void> riderHeartbeat({
    required double lat,
    required double lng,
  }) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Source implements LocationSource {
  @override
  Future<LocationResult> current() async =>
      const LocationFix(LatLng(13.4120, 121.1810), accuracyM: 8);

  @override
  Future<bool> openSettings(LocationProblemKind kind) async => true;
}

PoolJob _job(String id) => PoolJob.fromRow({
  'order_id': id,
  'code': 'BY-$id',
  'service': 'food',
  'status': 'accepted',
  'pickup_text': 'Kusina $id',
  'pickup_lat': 13.41,
  'pickup_lng': 121.18,
  'dropoff_lat': 13.42,
  'dropoff_lng': 121.19,
  'distance_m': 2000,
  'rider_pay_centavos': 3900,
  'cash_due_centavos': 14900,
  'store_cash_centavos': 0,
  'placed_at': '2026-12-29T07:30:00Z',
});

/// The rider app as it runs: same retry rule, opened on the order page.
Widget _app(_Repo repo) => ProviderScope(
  retry: retryUnlessRefused,
  overrides: [
    orderRepositoryProvider.overrideWithValue(repo),
    riderLocationSourceProvider.overrideWithValue(_Source()),
    riderCashProvider.overrideWith(
      (ref) => throw const RejectedFailure('No cash card here.'),
    ),
    authSessionProvider.overrideWithValue(
      const AsyncData(
        AuthSession(
          userId: 'r1',
          role: AppRole.deliveryRider,
          status: AccountStatus.active,
        ),
      ),
    ),
  ],
  child: MaterialApp.router(
    routerConfig: GoRouter(
      initialLocation: '/orders/o1',
      routes: [
        GoRoute(
          path: '/home',
          builder: (_, _) => const Scaffold(body: JobsView()),
        ),
        ...riderOrderRoutes(),
      ],
    ),
  ),
);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  test('a refused load is not tried again, a lost connection is', () {
    expect(retryUnlessRefused(0, const RejectedFailure('No.')), isNull);
    expect(retryUnlessRefused(0, const NetworkFailure()), isNotNull);
  });

  testWidgets('a job that is not yours says so and leads to the job', (
    tester,
  ) async {
    final repo = _Repo()..pool = [_job('o2'), _job('o1')];
    await tester.pumpWidget(_app(repo));
    await _settle(tester);
    expect(find.byType(LoadingView), findsNothing);
    expect(find.text('This job is not yours'), findsOneWidget);
    await tester.tap(find.text('See available jobs'));
    await _settle(tester);
    expect(find.text('Job from your alert'), findsOneWidget);
    expect(find.byKey(const Key('grab-o1')), findsOneWidget);
    expect(find.byKey(const Key('wanted-job-gone')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a job that is gone gets a message the rider can close', (
    tester,
  ) async {
    await tester.pumpWidget(_app(_Repo()));
    await _settle(tester);
    await tester.tap(find.text('See available jobs'));
    await _settle(tester);
    expect(find.text('This job is not available'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await _settle(tester);
    expect(find.byKey(const Key('wanted-job-gone')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('an offline rider is told to go online', (tester) async {
    await tester.pumpWidget(_app(_Repo()..online = false));
    await _settle(tester);
    await tester.tap(find.text('See available jobs'));
    await _settle(tester);
    expect(find.text('You are offline'), findsWidgets);
    expect(find.text('This job is not available'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('no connection: the order page shows the error, not a spinner', (
    tester,
  ) async {
    final repo = _Repo()..orderError = const NetworkFailure();
    await tester.pumpWidget(_app(repo));
    await _settle(tester);
    expect(find.byType(LoadingView), findsNothing);
    expect(find.text('Try again'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
