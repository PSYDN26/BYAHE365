import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/feature_orders.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

final _store = Store.fromRow(const {
  'id': 's1',
  'kind': 'restaurant',
  'status': 'live',
  'name': 'Kusina',
  'street': 'Rizal St.',
  'lat': 13.41,
  'lng': 121.18,
});

Order _order(
  String id,
  String status,
  int pesos, {
  int deposit = 0,
  String? customer,
}) => Order.fromRow({
  'id': id,
  'code': 'BY-$id',
  'service': 'food',
  'status': status,
  'customer_id': 'c1',
  'store_id': 's1',
  'items_total_centavos': pesos * 100,
  'delivery_fee_centavos': 4900,
  'rider_pay_centavos': 3920,
  'deposit_centavos': deposit * 100,
  'cash_due_centavos': pesos * 100 + 4900 - deposit * 100,
  'if_missing': 'remove',
  'pickup_text': 'A',
  'dropoff_text': 'B',
  'placed_at': DateTime.now().toUtc().toIso8601String(),
  'version': 1,
  'customer_name': customer,
  'order_items': [
    {
      'id': 'i$id',
      'name': 'Adobo',
      'unit_price_centavos': pesos * 50,
      'qty': 2,
    },
  ],
});

class _Orders implements OrderRepository {
  _Orders(this.list, {this.fail = false});
  final List<Order> list;
  final bool fail;
  final ranges = <(DateTime, DateTime)>[];

  @override
  Future<List<Order>> storeHistory(
    String storeId, {
    required DateTime from,
    required DateTime to,
  }) async {
    ranges.add((from, to));
    if (fail) throw const NetworkFailure();
    return list;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Stores implements StoreRepository {
  @override
  Future<Menu> menu(String storeId) async => Menu(
    categories: const [
      MenuCategory(id: 'c1', name: 'Rice meals'),
      MenuCategory(id: 'c2', name: 'Drinks'),
    ],
    items: [
      for (final (id, cat) in [
        ('Adobo', 'c1'),
        ('Sinigang', 'c1'),
        ('Iced tea', 'c2'),
      ])
        MenuItem(
          id: id,
          storeId: 's1',
          name: id,
          price: const Money.pesos(100),
          isAvailable: true,
          categoryId: cat,
        ),
    ],
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _pump(WidgetTester tester, Widget child, List<dynamic> o) async {
  tester.view.physicalSize = const Size(1200, 2400);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        myStoreProvider.overrideWith((_) async => _store),
        ...o.cast(),
      ],
      child: MaterialApp(
        theme: buildByaheTheme(),
        home: Scaffold(body: child),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('history sums delivered food totals only', (tester) async {
    final repo = _Orders([
      _order('1', 'delivered', 250, deposit: 50, customer: 'Ana R.'),
      _order('2', 'delivered', 120),
      _order('3', 'cancelled', 999),
    ]);
    await _pump(tester, const StoreHistoryView(), [
      orderRepositoryProvider.overrideWithValue(repo),
      storeFeesOwedProvider('s1').overrideWith((_) async => const Money(3000)),
    ]);
    expect(find.byKey(const Key('history-fees-owed')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('history-earned'))).data,
      const Money.pesos(370).format(),
    );
    expect(find.text('BY-1 · Ana R.'), findsOneWidget);
    expect(find.text('2 × Adobo'), findsNWidgets(3));
    expect(find.text('BY-3'), findsOneWidget);
    expect(find.text('Cancelled'), findsOneWidget);
    expect(find.textContaining('Delivery fees go to the rider'), findsOne);

    // Today = local midnight to the next midnight.
    final (from, to) = repo.ranges.single;
    expect(to.difference(from), const Duration(days: 1));
    await tester.tap(find.text('Last 7 days'));
    await tester.pumpAndSettle();
    expect(repo.ranges.last.$2.difference(repo.ranges.last.$1).inDays, 7);
  });

  testWidgets('tapping a past order opens its details', (tester) async {
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: StoreHistoryView()),
        ),
        GoRoute(
          path: '/orders/:id',
          builder: (_, s) => Text('order ${s.pathParameters['id']}'),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          myStoreProvider.overrideWith((_) async => _store),
          orderRepositoryProvider.overrideWithValue(
            _Orders([_order('1', 'delivered', 250)]),
          ),
          storeFeesOwedProvider('s1').overrideWith((_) async => Money.zero),
        ],
        child: MaterialApp.router(
          theme: buildByaheTheme(),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('history-order-1')),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.byKey(const Key('history-order-1')));
    await tester.pumpAndSettle();
    expect(find.text('order 1'), findsOneWidget);
  });

  testWidgets('history shows empty and error states', (tester) async {
    await _pump(tester, const StoreHistoryView(), [
      orderRepositoryProvider.overrideWithValue(_Orders(const [])),
    ]);
    expect(find.text('No finished orders'), findsOneWidget);

    await _pump(tester, const StoreHistoryView(), [
      orderRepositoryProvider.overrideWithValue(_Orders(const [], fail: true)),
    ]);
    expect(find.byType(ErrorView), findsOneWidget);
  });

  testWidgets('tapping a category shows only its items', (tester) async {
    await _pump(tester, MenuEditor(store: _store), [
      storeRepositoryProvider.overrideWithValue(_Stores()),
    ]);
    expect(find.text('Iced tea'), findsOneWidget);
    expect(find.text('All (3)'), findsOneWidget);

    await tester.tap(find.byKey(const Key('menu-cat-c1')));
    await tester.pumpAndSettle();
    expect(find.text('Adobo'), findsOneWidget);
    expect(find.text('Sinigang'), findsOneWidget);
    expect(find.text('Iced tea'), findsNothing);
    expect(find.byKey(const Key('menu-rename-category')), findsOneWidget);

    // Tap again (or All) to show everything.
    await tester.tap(find.byKey(const Key('menu-cat-c1')));
    await tester.pumpAndSettle();
    expect(find.text('Iced tea'), findsOneWidget);
    expect(find.byKey(const Key('menu-rename-category')), findsNothing);
  });
}
