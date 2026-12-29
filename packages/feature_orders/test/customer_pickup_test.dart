import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:clock/clock.dart';
import 'package:feature_orders/feature_orders.dart';
import 'package:feature_profile/feature_profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

// B365-073: the customer collects the order at the store. No rider, no
// delivery fee, 5 pesos booking + 5 pesos convenience.

final _now = DateTime(2026, 12, 29, 14);

Order _order(String status, {bool pickup = true, int? ready}) => Order.fromRow({
  'id': 'o1',
  'code': 'BY-000001',
  'service': 'food',
  'status': status,
  'customer_id': 'c1',
  'store_id': 's1',
  'items_total_centavos': 24000,
  'delivery_fee_centavos': pickup ? 0 : 4900,
  'rider_pay_centavos': 0,
  'deposit_centavos': 0,
  'cash_due_centavos': pickup ? 25000 : 28900,
  'if_missing': 'remove',
  'pickup_text': 'Pick Grill, Rizal St.',
  'dropoff_text': 'Pick Grill, Rizal St.',
  'placed_at': _now.toUtc().toIso8601String(),
  'fulfilment': pickup ? 'pickup' : 'delivery',
  'booking_fee_centavos': pickup ? 500 : 0,
  'convenience_fee_centavos': pickup ? 500 : 0,
  'ready_due_at': ready == null
      ? null
      : _now.add(Duration(minutes: ready)).toUtc().toIso8601String(),
});

const _store = Store(
  id: 's1',
  kind: StoreKind.restaurant,
  status: StoreStatus.live,
  name: 'Pick Grill',
  street: 'Rizal St.',
  lat: 13.41,
  lng: 121.18,
  acceptingOrders: true,
  prepMinutes: 20,
);

class _Repo implements OrderRepository {
  final placed = <({bool pickup, String? quote, String? address})>[];

  @override
  Future<PickupFees> pickupFees() async =>
      (booking: const Money(500), convenience: const Money(500));

  @override
  Future<PlacedOrder> placeStoreOrder({
    required IdempotencyKey key,
    required String storeId,
    required List<({String menuItemId, int qty})> items,
    required IfMissing ifMissing,
    String? quoteId,
    String? addressId,
    bool pickup = false,
    String? note,
    String? voucherId,
    bool customerPaysStore = false,
  }) async {
    placed.add((pickup: pickup, quote: quoteId, address: addressId));
    return const PlacedOrder(
      orderId: 'o1',
      code: 'BY-000001',
      status: OrderStatus.placed,
      cashDue: Money(25000),
      deposit: Money.zero,
    );
  }

  @override
  Future<ServiceStatus> serviceStatus(
    ServiceKind service, {
    required double lat,
    required double lng,
  }) async => const ServiceStatus(code: ServiceStatusCode.noRiders);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Promos implements PromotionRepository {
  @override
  Future<CartPrice> priceCart(
    String storeId,
    List<({String menuItemId, int qty})> items, {
    String? voucherId,
  }) async => throw const NetworkFailure();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

AuthSession _session(AppRole role) =>
    AuthSession(userId: 'c1', role: role, status: AccountStatus.active);

void main() {
  test('steps: the store hands a pick-up order over, never a delivery', () {
    List<OrderStatus> steps(Order o) => [
      for (final s in stepsFor(o, AppRole.merchant, 'owner')) s.to,
    ];
    expect(steps(_order('ready')), [
      OrderStatus.delivered,
      OrderStatus.cancelled,
    ]);
    expect(steps(_order('ready', pickup: false)), isEmpty);
  });

  test('money and words of a pick-up order', () {
    final o = _order('ready');
    expect(o.fees, const Money(1000));
    expect(o.storeCash, Money.zero);
    expect(o.statusText(forCustomer: true), 'Ready to collect');
    expect(_order('delivered').statusText(), 'Collected');
    expect(_order('delivered', pickup: false).statusText(), 'Delivered');
    expect(o.withItems(const []).isPickup, isTrue);
  });

  testWidgets('checkout: pick-up needs no address and costs 10 pesos', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = _Repo();
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const CheckoutScreen()),
        GoRoute(
          path: OrderPaths.order(':id'),
          builder: (_, s) => Text('order ${s.pathParameters['id']}'),
        ),
      ],
    );
    final container = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        orderRepositoryProvider.overrideWithValue(repo),
        promotionRepositoryProvider.overrideWithValue(_Promos()),
        myAddressesProvider.overrideWith((_) async => <SavedAddress>[]),
        myVouchersProvider('s1').overrideWith((_) async => []),
        myCodEligibleProvider.overrideWith((_) async => true),
        authSessionProvider.overrideWith(
          (_) => Stream.value(_session(AppRole.customer)),
        ),
      ],
    );
    addTearDown(container.dispose);
    container
        .read(cartProvider.notifier)
        .startWith(
          _store,
          const MenuItem(
            id: 'm1',
            storeId: 's1',
            name: 'Inasal',
            price: Money(24000),
            isAvailable: true,
          ),
        );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: buildByaheTheme(),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Delivery Address'), findsOneWidget);
    expect(find.textContaining('No riders are online'), findsOneWidget);

    await tester.tap(find.byKey(const Key('get-pickup')));
    await tester.pumpAndSettle();
    expect(find.text('Delivery Address'), findsNothing);
    expect(find.text('Paying the store'), findsNothing);
    expect(find.textContaining('No riders are online'), findsNothing);
    expect(find.text('Booking fee'), findsOneWidget);
    expect(find.text('Convenience fee'), findsOneWidget);
    expect(find.text(const Money(500).format()), findsNWidgets(2));
    expect(find.text('Cash to pay at the store'), findsOneWidget);
    expect(find.text(const Money(25000).format()), findsOneWidget);

    await tester.tap(find.byKey(const Key('place-order')));
    await tester.pumpAndSettle();
    expect(repo.placed, [(pickup: true, quote: null, address: null)]);
    expect(find.text('order o1'), findsOneWidget);
  });

  for (final (status, ready, head, words) in [
    ('accepted', 15, 'Ready in 15 min', 'We tell you when it is ready'),
    ('preparing', -2, 'Any minute now', 'We tell you when it is ready'),
    ('ready', -2, 'Ready now', 'Show #BY-000001 and pay'),
  ]) {
    testWidgets('customer card when $status', (tester) async {
      await withClock(Clock.fixed(_now), () async {
        await tester.pumpWidget(
          MaterialApp(
            theme: buildByaheTheme(),
            home: Scaffold(
              body: CollectCard(order: _order(status, ready: ready)),
            ),
          ),
        );
        expect(find.text(head), findsOneWidget);
        expect(find.textContaining(words), findsOneWidget);
        expect(find.textContaining('rider'), findsNothing);
      });
    });
  }

  testWidgets('timeline has no "On the Way" step', (tester) async {
    Future<void> show(Order o) => tester.pumpWidget(
      MaterialApp(
        theme: buildByaheTheme(),
        home: Scaffold(body: OrderProgress(order: o)),
      ),
    );
    await show(_order('ready'));
    expect(find.text('Ready to Collect'), findsOneWidget);
    expect(find.text('Collected'), findsOneWidget);
    expect(find.text('On the Way'), findsNothing);
    await show(_order('ready', pickup: false));
    expect(find.text('On the Way'), findsOneWidget);
  });
}
