import 'package:byahe_core/byahe_core.dart';
import 'package:feature_orders/feature_orders.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeRepo implements OrderRepository {
  ServiceStatus status = const ServiceStatus(code: ServiceStatusCode.ok);

  @override
  Future<ServiceStatus> serviceStatus(
    ServiceKind service, {
    required double lat,
    required double lng,
  }) async => status;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Store _store(String id, {required double lat, int limitM = 7000}) =>
    Store.fromRow({
      'id': id,
      'kind': 'restaurant',
      'status': 'live',
      'name': 'Store $id',
      'street': 'Rizal St.',
      'lat': lat,
      'lng': 121.1803,
      'delivery_limit_m': limitM,
    });

Widget _app(Widget child, _FakeRepo repo) => ProviderScope(
  overrides: [orderRepositoryProvider.overrideWithValue(repo)],
  child: MaterialApp(home: Scaffold(body: child)),
);

void main() {
  test('straight-line distance: Calapan 0.01 deg lat is about 1.1 km', () {
    final m = straightLineMeters(13.41, 121.18, 13.42, 121.18);
    expect(m, closeTo(1112, 5));
  });

  test('store hides only when surely beyond its road limit', () {
    final s = _store('a', lat: 13.4115, limitM: 3000);
    expect(s.deliveryLimitM, 3000);
    expect(s.surelyTooFar(13.4235, 121.1803), isFalse); // ~1.3 km
    expect(s.surelyTooFar(13.4500, 121.1803), isTrue); // ~4.3 km
    expect(
      Store.fromRow(const {
        'id': 'b',
        'kind': 'restaurant',
        'status': 'live',
        'name': 'B',
        'street': 'Rizal St.',
        'lat': 13.4,
        'lng': 121.1,
      }).deliveryLimitM,
      7000,
      reason: 'default 7 km',
    );
  });

  test(
    'nearby stores drop stores that cannot reach the delivery point',
    () async {
      final c = ProviderContainer(
        overrides: [
          liveStoresProvider(StoreKind.restaurant).overrideWith(
            (ref) async => [
              _store('near', lat: 13.4115),
              _store('far', lat: 13.20, limitM: 5000),
            ],
          ),
          deliveryPointProvider.overrideWith(
            (ref) async => (lat: 13.4235, lng: 121.1966),
          ),
        ],
      );
      addTearDown(c.dispose);
      final list = await c.read(
        nearbyStoresProvider(StoreKind.restaurant).future,
      );
      expect(list.map((s) => s.id), ['near']);
    },
  );

  test('service status messages', () {
    ServiceStatus s(Map<String, dynamic> j) => ServiceStatus.fromJson(j);
    expect(s({'code': 'ok', 'riders_online': 2}).message, isNull);
    expect(s({'code': 'no_riders'}).message, contains('No riders'));
    expect(
      s({
        'code': 'area_closed',
        'area': 'Calapan',
        'opens_at': '06:00',
        'closes_at': '22:00',
      }).message,
      'Delivery in Calapan is open 06:00 to 22:00 only. Please order during those hours.',
    );
    expect(
      s({'code': 'service_not_offered', 'area': 'Baco'}).message,
      contains('Baco'),
    );
    expect(s({'code': 'weird'}).code, ServiceStatusCode.outsideServiceArea);
  });

  testWidgets('status note shows only when the service cannot run', (
    tester,
  ) async {
    final repo = _FakeRepo()
      ..status = const ServiceStatus(code: ServiceStatusCode.noRiders);
    await tester.pumpWidget(
      _app(
        const ServiceStatusNote(
          service: ServiceKind.express,
          lat: 13.41,
          lng: 121.18,
        ),
        repo,
      ),
    );
    await tester.pump();
    expect(find.byKey(const Key('service-status-note')), findsOneWidget);

    final ok = _FakeRepo();
    await tester.pumpWidget(
      _app(
        const ServiceStatusNote(
          service: ServiceKind.food,
          lat: 13.5,
          lng: 121.2,
        ),
        ok,
      ),
    );
    await tester.pump();
    expect(find.byKey(const Key('service-status-note')), findsNothing);
  });
}
