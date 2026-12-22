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

  @override
  Future<bool> sendRiderPing({
    required String orderId,
    required double lat,
    required double lng,
    double? accuracyM,
    double? heading,
  }) async {
    if (failWith != null) throw failWith!;
    pings.add((lat: lat, lng: lng));
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSource implements LocationSource {
  _FakeSource(this.result);
  LocationResult result;

  @override
  Future<LocationResult> current() async => result;

  @override
  Future<bool> openSettings(LocationProblemKind kind) async => true;
}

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

Future<void> _pumpSharer(
  WidgetTester tester,
  _FakeRepo repo,
  LocationSource source,
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [orderRepositoryProvider.overrideWithValue(repo)],
      child: MaterialApp(
        home: Scaffold(
          body: RiderLocationSharer(
            orderId: 'o1',
            every: const Duration(seconds: 1),
            locationSource: source,
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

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

  testWidgets('sharer sends the position and says so', (tester) async {
    final repo = _FakeRepo();
    await _pumpSharer(
      tester,
      repo,
      _FakeSource(
        const LocationFix(LatLng(13.4120, 121.1810), accuracyM: 8),
      ),
    );
    expect(repo.pings, hasLength(1));
    expect(find.textContaining('Sharing your location'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(repo.pings, hasLength(2));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('sharer explains a blocked permission', (tester) async {
    final repo = _FakeRepo();
    await _pumpSharer(
      tester,
      repo,
      _FakeSource(const LocationProblem(LocationProblemKind.deniedForever)),
    );
    expect(repo.pings, isEmpty);
    expect(find.textContaining('blocked'), findsOneWidget);
    expect(find.byKey(const Key('rider-location-settings')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('sharer stops when the job has ended', (tester) async {
    final repo = _FakeRepo()
      ..failWith = const RejectedFailure(
        'This job has ended.',
        code: 'job_not_active',
      );
    await _pumpSharer(
      tester,
      repo,
      _FakeSource(const LocationFix(LatLng(13.41, 121.18), accuracyM: 8)),
    );
    expect(find.byKey(const Key('rider-location-sharer')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('sharer keeps going when offline', (tester) async {
    final repo = _FakeRepo()..failWith = const NetworkFailure();
    await _pumpSharer(
      tester,
      repo,
      _FakeSource(const LocationFix(LatLng(13.41, 121.18), accuracyM: 8)),
    );
    expect(find.textContaining('No connection'), findsOneWidget);
    repo.failWith = null;
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(repo.pings, hasLength(1));
    expect(find.textContaining('Sharing your location'), findsOneWidget);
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
