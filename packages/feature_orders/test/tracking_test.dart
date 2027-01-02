import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_maps/byahe_maps.dart';
import 'package:feature_orders/feature_orders.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeRepo implements OrderRepository {
  final pings = <({double lat, double lng})>[];
  AppFailure? failWith;
  Completer<void>? hang;

  @override
  Future<bool> sendRiderPing({
    required String orderId,
    required double lat,
    required double lng,
    double? accuracyM,
    double? heading,
  }) async {
    if (failWith != null) throw failWith!;
    if (hang != null) await hang!.future;
    pings.add((lat: lat, lng: lng));
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSource implements DeliveryLocationSource {
  final controllers = <StreamController<LocationResult>>[];
  final notices = <DeliveryNotice>[];

  StreamController<LocationResult> get last => controllers.last;

  @override
  Stream<LocationResult> watch(DeliveryNotice notice) {
    notices.add(notice);
    final c = StreamController<LocationResult>();
    controllers.add(c);
    return c.stream;
  }

  @override
  Future<bool> openSettings(LocationProblemKind kind) async => true;
}

class _MapRepo implements OrderRepository {
  int reads = 0;
  Exception? failWith;
  ({double lat, double lng}) rider = (lat: 13.415, lng: 121.185);

  @override
  Future<OrderTracking> tracking(String orderId) async {
    reads++;
    if (failWith != null) throw failWith!;
    return OrderTracking(
      status: OrderStatus.pickedUp,
      pickup: (lat: 13.41, lng: 121.18),
      dropoff: (lat: 13.42, lng: 121.19),
      rider: rider,
      riderUpdatedAt: DateTime.now(),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeCurrent implements LocationSource {
  int reads = 0;
  LocationResult result = const LocationFix(
    LatLng(13.42, 121.19),
    accuracyM: 9,
  );

  @override
  Future<LocationResult> current() async {
    reads++;
    return result;
  }

  @override
  Future<bool> openSettings(LocationProblemKind kind) async => true;
}

Order _job(String status, {String rider = 'r1'}) => Order.fromRow({
  'id': 'o1',
  'code': 'BY-1',
  'service': 'food',
  'status': status,
  'customer_id': 'c1',
  'store_id': 's1',
  'rider_id': rider,
  'items_total_centavos': 10000,
  'delivery_fee_centavos': 4900,
  'rider_pay_centavos': 3920,
  'deposit_centavos': 0,
  'cash_due_centavos': 14900,
  'if_missing': 'remove',
  'pickup_text': 'Kusina, Rizal St.',
  'dropoff_text': 'Mabini St. 5',
  'placed_at': DateTime.now().toUtc().toIso8601String(),
  'version': 1,
});

OrderTracking _tracking({
  OrderStatus status = OrderStatus.pickedUp,
  bool withRider = true,
  DateTime? at,
}) => OrderTracking(
  status: status,
  pickup: (lat: 13.41, lng: 121.18),
  dropoff: (lat: 13.42, lng: 121.19),
  rider: withRider ? (lat: 13.415, lng: 121.185) : null,
  riderUpdatedAt: withRider ? (at ?? DateTime.now()) : null,
);

Future<StreamController<List<Order>>> _pumpTracker(
  WidgetTester tester,
  _FakeRepo repo,
  _FakeSource source, {
  List<Order>? jobs,
  _FakeCurrent? current,
}) async {
  final orders = StreamController<List<Order>>.broadcast();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        orderRepositoryProvider.overrideWithValue(repo),
        riderLocationSourceProvider.overrideWithValue(
          current ?? _FakeCurrent(),
        ),
        myOrdersProvider.overrideWith((ref) => orders.stream),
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
      child: MaterialApp(
        home: ActiveDeliveryTracker(
          source: source,
          every: const Duration(seconds: 1),
          child: const Scaffold(body: RiderLocationSharer(orderId: 'o1')),
        ),
      ),
    ),
  );
  orders.add(jobs ?? [_job('accepted')]);
  await tester.pump();
  await tester.pump();
  return orders;
}

const _fix = LocationFix(LatLng(13.4120, 121.1810), accuracyM: 8);

void main() {
  test('status line reads the age of the last point', () {
    final now = DateTime(2026, 12, 22, 10);
    expect(
      riderStatusLine(
        _tracking(at: now.subtract(const Duration(seconds: 20))),
        now,
      ),
      'Rider location updated 20 s ago.',
    );
    expect(
      riderStatusLine(
        _tracking(at: now.subtract(const Duration(minutes: 3))),
        now,
      ),
      contains('weak signal'),
    );
    expect(
      riderStatusLine(_tracking(withRider: false), now),
      "Waiting for the rider's location.",
    );
    expect(
      riderStatusLine(_tracking(status: OrderStatus.delivered), now),
      isNull,
    );
  });

  test('tracking row parses with and without a rider', () {
    final t = OrderTracking.fromRow(const {
      'status': 'picked_up',
      'pickup_lat': 13.41,
      'pickup_lng': 121.18,
      'dropoff_lat': 13.42,
      'dropoff_lng': 121.19,
      'rider_lat': 13.415,
      'rider_lng': 121.185,
      'rider_accuracy_m': 8,
      'rider_heading': null,
      'rider_updated_at': '2026-12-22T02:00:00Z',
    });
    expect(t.rider?.lat, 13.415);
    expect(t.riderAccuracyM, 8);
    final none = OrderTracking.fromRow(const {
      'status': 'placed',
      'pickup_lat': 13.41,
      'pickup_lng': 121.18,
      'dropoff_lat': 13.42,
      'dropoff_lng': 121.19,
    });
    expect(none.rider, isNull);
    expect(none.riderUpdatedAt, isNull);
  });

  test('notification text follows the step', () {
    expect(
      deliveryNoticeFor(_job('accepted')).text,
      'Head to Kusina, Rizal St.',
    );
    expect(deliveryNoticeFor(_job('ready')).title, 'Order BY-1 is ready');
    expect(
      deliveryNoticeFor(_job('picked_up')).title,
      'Delivering order BY-1',
    );
  });

  testWidgets('tracker starts on a job, sends at most every interval', (
    tester,
  ) async {
    final repo = _FakeRepo();
    final source = _FakeSource();
    final orders = await _pumpTracker(tester, repo, source);
    expect(source.notices.single.title, 'Going to the store for BY-1');
    source.last.add(_fix);
    await tester.pump();
    await tester.pump();
    expect(repo.pings, hasLength(1));
    expect(find.textContaining('also when the app is closed'), findsOneWidget);
    source.last.add(_fix);
    await tester.pump();
    await tester.pump();
    expect(repo.pings, hasLength(1), reason: 'too soon');
    await tester.pump(const Duration(seconds: 1));
    source.last.add(_fix);
    await tester.pump();
    await tester.pump();
    expect(repo.pings, hasLength(2));
    await orders.close();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the notification changes with the step and stops at the end', (
    tester,
  ) async {
    final repo = _FakeRepo();
    final source = _FakeSource();
    final orders = await _pumpTracker(tester, repo, source);
    orders.add([_job('picked_up')]);
    await tester.pump();
    await tester.pump();
    expect(source.notices.last.title, 'Delivering order BY-1');
    expect(source.controllers.first.hasListener, isFalse, reason: 'restarted');
    orders.add([_job('delivered')]);
    await tester.pump();
    await tester.pump();
    expect(source.last.hasListener, isFalse, reason: 'stopped');
    expect(find.byKey(const Key('rider-location-sharer')), findsNothing);
    await orders.close();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('no tracking for a job that is not mine', (tester) async {
    final source = _FakeSource();
    final orders = await _pumpTracker(
      tester,
      _FakeRepo(),
      source,
      jobs: [_job('picked_up', rider: 'someone-else')],
    );
    expect(source.notices, isEmpty);
    await orders.close();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a blocked permission is explained, with Settings', (
    tester,
  ) async {
    final repo = _FakeRepo();
    final source = _FakeSource();
    final orders = await _pumpTracker(tester, repo, source);
    source.last.add(const LocationProblem(LocationProblemKind.deniedForever));
    await tester.pump();
    await tester.pump();
    expect(repo.pings, isEmpty);
    expect(find.textContaining('blocked'), findsOneWidget);
    expect(find.byKey(const Key('rider-location-settings')), findsOneWidget);
    await orders.close();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Try again restarts the location stream', (tester) async {
    final source = _FakeSource();
    final orders = await _pumpTracker(tester, _FakeRepo(), source);
    source.last.add(const LocationProblem(LocationProblemKind.timeout));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.byKey(const Key('rider-location-retry')));
    await tester.pump();
    await tester.pump();
    expect(source.notices, hasLength(2));
    await orders.close();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('tracking stops when the server says the job ended', (
    tester,
  ) async {
    final repo = _FakeRepo()
      ..failWith = const RejectedFailure(
        'This job has ended.',
        code: 'job_not_active',
      );
    final source = _FakeSource();
    final orders = await _pumpTracker(tester, repo, source);
    source.last.add(_fix);
    await tester.pump();
    await tester.pump();
    expect(source.last.hasListener, isFalse);
    expect(find.byKey(const Key('rider-location-sharer')), findsNothing);
    await orders.close();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('offline: says so, then sends again', (tester) async {
    final repo = _FakeRepo()..failWith = const NetworkFailure();
    final source = _FakeSource();
    final orders = await _pumpTracker(tester, repo, source);
    source.last.add(_fix);
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('No connection'), findsOneWidget);
    repo.failWith = null;
    await tester.pump(const Duration(seconds: 1));
    source.last.add(_fix);
    await tester.pump();
    await tester.pump();
    expect(repo.pings, hasLength(1));
    expect(find.textContaining('Sharing your location'), findsOneWidget);
    await orders.close();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('quiet updates: reads the position itself and starts again', (
    tester,
  ) async {
    final repo = _FakeRepo();
    final source = _FakeSource();
    final orders = await _pumpTracker(tester, repo, source);
    source.last.add(_fix);
    await tester.pump();
    await tester.pump(const Duration(seconds: 65));
    await tester.pump();
    expect(repo.pings.last, (lat: 13.42, lng: 121.19));
    expect(source.notices.length, greaterThan(1));
    expect(source.controllers.first.hasListener, isFalse);
    expect(source.last.hasListener, isTrue);
    await orders.close();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a refused permission is not asked again by itself', (
    tester,
  ) async {
    final current = _FakeCurrent();
    final source = _FakeSource();
    final orders = await _pumpTracker(
      tester,
      _FakeRepo(),
      source,
      current: current,
    );
    source.last.add(const LocationProblem(LocationProblemKind.denied));
    await tester.pump();
    await tester.pump(const Duration(seconds: 95));
    expect(current.reads, 0);
    await orders.close();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a call that hangs does not block the next positions', (
    tester,
  ) async {
    final repo = _FakeRepo()..hang = Completer<void>();
    final source = _FakeSource();
    final orders = await _pumpTracker(tester, repo, source);
    source.last.add(_fix);
    await tester.pump();
    await tester.pump(const Duration(seconds: 16));
    repo.hang = null;
    source.last.add(_fix);
    await tester.pump();
    await tester.pump();
    expect(repo.pings, hasLength(1));
    await orders.close();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('in the background a new step keeps the running updates', (
    tester,
  ) async {
    final source = _FakeSource();
    final orders = await _pumpTracker(tester, _FakeRepo(), source);
    final binding = tester.binding;
    [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ].forEach(binding.handleAppLifecycleStateChanged);
    orders.add([_job('ready')]);
    await tester.pump();
    await tester.pump();
    expect(source.notices, hasLength(1));
    expect(source.last.hasListener, isTrue);
    [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ].forEach(binding.handleAppLifecycleStateChanged);
    await tester.pump();
    await tester.pump();
    expect(source.notices.last.title, 'Order BY-1 is ready');
    await orders.close();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('order map shows the rider line', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          orderTrackingProvider.overrideWith(
            (ref, id) => Stream.value(_tracking()),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(body: OrderTrackingMap(orderId: 'o1')),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('order-tracking-map')), findsOneWidget);
    expect(find.textContaining('Rider location updated'), findsOneWidget);
  });

  Future<_MapRepo> pumpMap(WidgetTester tester, _MapRepo repo) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          orderRepositoryProvider.overrideWithValue(repo),
          orderRouteProvider.overrideWith((ref, id) => null),
        ],
        child: const MaterialApp(
          home: Scaffold(body: OrderTrackingMap(orderId: 'o1')),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    return repo;
  }

  void lock(WidgetTester tester) => [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ].forEach(tester.binding.handleAppLifecycleStateChanged);

  void unlock(WidgetTester tester) => [
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ].forEach(tester.binding.handleAppLifecycleStateChanged);

  testWidgets('locked phone: the map stays and loads at once on unlock', (
    tester,
  ) async {
    final repo = await pumpMap(tester, _MapRepo());
    expect(find.byType(ByaheMap), findsOneWidget);
    // The connection breaks with a raw error, not one of our failures.
    repo.failWith = Exception('connection closed');
    await tester.pump(const Duration(seconds: 11));
    await tester.pump();
    expect(find.byType(ByaheMap), findsOneWidget);
    lock(tester);
    final before = repo.reads;
    await tester.pump(const Duration(minutes: 10));
    expect(repo.reads, before, reason: 'no loads while locked');
    repo.failWith = null;
    unlock(tester);
    await tester.pump();
    await tester.pump();
    expect(repo.reads, before + 1);
    expect(find.byType(ByaheMap), findsOneWidget);
    expect(find.byKey(const Key('order-tracking-error')), findsNothing);
    await tester.pump(const Duration(seconds: 11));
    expect(repo.reads, before + 2, reason: 'keeps refreshing');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a first load that fails is tried again until it works', (
    tester,
  ) async {
    final repo = await pumpMap(
      tester,
      _MapRepo()..failWith = Exception('offline'),
    );
    expect(find.byKey(const Key('order-tracking-error')), findsOneWidget);
    await tester.pump(const Duration(minutes: 3));
    repo.failWith = null;
    await tester.pump(const Duration(seconds: 11));
    await tester.pump();
    expect(find.byType(ByaheMap), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the map follows a rider who leaves the view', (tester) async {
    final repo = await pumpMap(tester, _MapRepo());
    LatLng center() => tester
        .widget<ByaheMap>(find.byType(ByaheMap))
        .controller!
        .camera
        .center;
    expect(center().latitude, closeTo(13.415, 0.0001));
    repo.rider = (lat: 13.4152, lng: 121.185);
    await tester.pump(const Duration(seconds: 11));
    await tester.pump();
    await tester.pump();
    expect(center().latitude, closeTo(13.415, 0.0001), reason: 'still in view');
    repo.rider = (lat: 13.45, lng: 121.185);
    await tester.pump(const Duration(seconds: 11));
    await tester.pump();
    await tester.pump();
    expect(center().latitude, closeTo(13.45, 0.0001));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('order map fails quietly', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          orderTrackingProvider.overrideWith(
            (ref, id) => Stream<OrderTracking>.error(const NetworkFailure()),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(body: OrderTrackingMap(orderId: 'o1')),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('order-tracking-error')), findsOneWidget);
  });
}
