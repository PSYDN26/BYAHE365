import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/feature_orders.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

Map<String, dynamic> _line(
  String id,
  String name,
  int pesos, {
  bool available = true,
  bool added = false,
}) => {
  'id': id,
  'menu_item_id': 'm-$id',
  'name': name,
  'unit_price_centavos': pesos * 100,
  'qty': 1,
  'is_available': available,
  'added_later': added,
};

/// 1 Inasal (150) is there, 1 Halo-halo (90) is missing.
Order _order(
  String? turn, {
  String status = 'placed',
  int deposit = 0,
  bool nothingLeft = false,
  bool added = false,
  String? rider,
}) {
  final items = (nothingLeft ? 0 : 150) + (added ? 100 : 0);
  final rest = items - deposit;
  return Order.fromRow({
    'id': 'o1',
    'code': 'BY-000001',
    'service': 'food',
    'status': status,
    'customer_id': 'c1',
    'store_id': 's1',
    'rider_id': rider,
    'items_total_centavos': items * 100,
    'delivery_fee_centavos': 4900,
    'rider_pay_centavos': 3920,
    'deposit_centavos': deposit * 100,
    'cash_due_centavos': 4900 + (rest > 0 ? rest * 100 : 0),
    'if_missing': 'remove',
    'pickup_text': 'Kusina, Rizal St.',
    'dropoff_text': 'Mabini St. 5',
    'placed_at': DateTime.now().toUtc().toIso8601String(),
    'version': 1,
    'change_turn': turn,
    'change_until': turn == 'customer'
        ? DateTime(2026, 12, 29, 14, 40).toUtc().toIso8601String()
        : null,
    'order_items': [
      _line('a', 'Inasal', 150, available: !nothingLeft),
      _line('b', 'Halo-halo', 90, available: false),
      if (added) _line('c', 'Leche flan', 100, added: true),
    ],
  });
}

class _Repo implements OrderRepository {
  final sent = <({String key, List<({String menuItemId, int qty})> items})>[];
  Money? expected;
  List<String>? confirmedWithout;
  int? prep;
  AppFailure? previewFails;

  @override
  Future<ItemChangePrice> previewItemChange(
    String orderId,
    List<({String menuItemId, int qty})> items,
  ) async {
    if (previewFails case final f?) throw f;
    return const ItemChangePrice(
      itemsTotal: Money(35000),
      cashDue: Money(39900),
    );
  }

  @override
  Future<void> sendItemChange({
    required IdempotencyKey key,
    required String orderId,
    List<({String menuItemId, int qty})> items = const [],
    Money? expected,
  }) async {
    sent.add((key: key.value, items: items));
    this.expected = expected;
  }

  @override
  Future<void> confirmNewItems({
    required IdempotencyKey key,
    required String orderId,
    List<String> missingItemIds = const [],
    int? prepMinutes,
  }) async {
    confirmedWithout = missingItemIds;
    prep = prepMinutes;
  }

  @override
  Future<OrderTracking> tracking(String orderId) async =>
      throw const NetworkFailure();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

MenuItem _menuItem(String id, String name, int pesos) => MenuItem(
  id: id,
  storeId: 's1',
  name: name,
  price: Money.pesos(pesos),
  isAvailable: true,
);

Future<void> _open(
  WidgetTester tester,
  Order order, {
  required AppRole role,
  required _Repo repo,
  String at = '/orders/o1',
}) async {
  tester.view.physicalSize = const Size(420, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: at,
    routes: [
      GoRoute(
        path: '/orders/:id',
        builder: (_, s) => OrderScreen(orderId: s.pathParameters['id']!),
        routes: [
          GoRoute(path: 'chat', builder: (_, _) => const Text('CHAT PAGE')),
          GoRoute(
            path: 'change',
            builder: (_, s) =>
                ItemChangeScreen(orderId: s.pathParameters['id']!),
          ),
        ],
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authSessionProvider.overrideWith(
          (_) => Stream.value(
            AuthSession(
              userId: role == AppRole.customer
                  ? 'c1'
                  : role == AppRole.deliveryRider
                  ? 'r1'
                  : 'owner',
              role: role,
              status: AccountStatus.active,
            ),
          ),
        ),
        orderRepositoryProvider.overrideWithValue(repo),
        orderProvider('o1').overrideWith((_) => Stream.value(order)),
        orderTrackingProvider(
          'o1',
        ).overrideWith((_) => const Stream<OrderTracking>.empty()),
        storeModeProvider.overrideWithBuild((_, _) async => StoreMode.pos),
        storePromosProvider('s1').overrideWith((_) async => const []),
        menuProvider('s1').overrideWith(
          (_) async => Menu(
            categories: const [],
            items: [
              _menuItem('m-b', 'Halo-halo', 90),
              _menuItem('m-c', 'Leche flan', 100),
            ],
          ),
        ),
      ],
      child: MaterialApp.router(
        theme: buildByaheTheme(),
        routerConfig: router,
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

Finder _add(String name) => find.byWidgetPredicate(
  (w) => w is QtyButton && w.label == 'Add $name',
);

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.tap(f);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  test('money: the store returns what was paid too much', () {
    expect(_order('done', deposit: 240).storeRefund, const Money.pesos(90));
    expect(_order('done').storeRefund, Money.zero);
    expect(
      _order('done', deposit: 240, status: 'cancelled').storeRefund,
      Money.zero,
    );
  });

  group('customer', () {
    testWidgets('is told to ask the store first, then sends one change', (
      tester,
    ) async {
      final repo = _Repo();
      await _open(
        tester,
        _order('customer'),
        role: AppRole.customer,
        repo: repo,
      );
      expect(find.text('Your turn to choose'), findsOneWidget);
      expect(find.text('Your turn: Halo-halo not available'), findsOneWidget);
      expect(find.textContaining('2:40'), findsOneWidget);

      await _tap(tester, find.byKey(const Key('change-replace')));
      expect(find.text('Ask the store first'), findsOneWidget);
      expect(find.textContaining('only ONE time'), findsOneWidget);
      await _tap(tester, find.byKey(const Key('change-choose')));

      // The missing item cannot be chosen again.
      expect(find.byKey(const Key('change-item-m-b')), findsNothing);
      expect(find.byKey(const Key('change-review')), findsNothing);
      await _tap(tester, _add('Leche flan'));
      await _tap(tester, _add('Leche flan'));
      await _tap(tester, find.text('Review 2 new items'));
      expect(find.text('Cash to pay the rider'), findsOneWidget);
      expect(find.textContaining('only ONE change'), findsOneWidget);
      expect(repo.sent, isEmpty);

      await _tap(tester, find.byKey(const Key('change-send')));
      expect(repo.sent.single.items, [(menuItemId: 'm-c', qty: 2)]);
      expect(repo.expected, const Money(35000));
      expect(find.byType(OrderScreen), findsOneWidget);
    });

    testWidgets('can go to the chat from the message', (tester) async {
      await _open(
        tester,
        _order('customer'),
        role: AppRole.customer,
        repo: _Repo(),
      );
      await _tap(tester, find.byKey(const Key('change-replace')));
      await _tap(tester, find.byKey(const Key('change-ask-store')));
      expect(find.text('CHAT PAGE'), findsOneWidget);
    });

    testWidgets('continues without the item', (tester) async {
      final repo = _Repo();
      await _open(
        tester,
        _order('customer'),
        role: AppRole.customer,
        repo: repo,
      );
      await _tap(tester, find.byKey(const Key('change-keep')));
      expect(repo.sent, isEmpty);
      await _tap(tester, find.byKey(const Key('change-keep-confirm')));
      expect(repo.sent.single.items, isEmpty);
    });

    testWidgets('cannot continue when nothing is left', (tester) async {
      await _open(
        tester,
        _order('customer', nothingLeft: true),
        role: AppRole.customer,
        repo: _Repo(),
      );
      expect(find.byKey(const Key('change-keep')), findsNothing);
      expect(find.textContaining('the order is cancelled'), findsOneWidget);
    });

    testWidgets('a refused change is not sent and says why', (tester) async {
      final repo = _Repo()
        ..previewFails = const RejectedFailure('Please choose another.');
      await _open(
        tester,
        _order('customer'),
        role: AppRole.customer,
        repo: repo,
        at: '/orders/o1/change',
      );
      await _tap(tester, _add('Leche flan'));
      await _tap(tester, find.byKey(const Key('change-review')));
      expect(find.text('Please choose another.'), findsOneWidget);
      expect(repo.sent, isEmpty);
    });

    testWidgets('has no buttons left after the change', (tester) async {
      await _open(
        tester,
        _order('store', added: true),
        role: AppRole.customer,
        repo: _Repo(),
      );
      expect(find.text('Store is checking'), findsOneWidget);
      expect(find.byKey(const Key('change-replace')), findsNothing);
    });

    testWidgets('the choosing page closes when the change is used', (
      tester,
    ) async {
      await _open(
        tester,
        _order('store', added: true),
        role: AppRole.customer,
        repo: _Repo(),
        at: '/orders/o1/change',
      );
      expect(find.text('This order can no longer be changed'), findsOneWidget);
    });
  });

  group('store', () {
    testWidgets('waits for the customer: no Accept, can decline', (
      tester,
    ) async {
      await _open(
        tester,
        _order('customer'),
        role: AppRole.merchant,
        repo: _Repo(),
      );
      expect(find.text('Waiting for the customer'), findsOneWidget);
      expect(find.byKey(const Key('move-accepted')), findsNothing);
      expect(find.byKey(const Key('move-declined')), findsOneWidget);
    });

    testWidgets('checks the new items and accepts in one step', (tester) async {
      final repo = _Repo();
      await _open(
        tester,
        _order('store', added: true),
        role: AppRole.merchant,
        repo: repo,
      );
      expect(find.text('Your turn: check the new items'), findsOneWidget);
      expect(find.byKey(const Key('move-accepted')), findsNothing);
      await _tap(tester, find.byKey(const Key('have-c')));
      expect(find.text('Not available, will be removed'), findsOneWidget);
      // Nothing happens without a preparation time (B365-072).
      await _tap(tester, find.byKey(const Key('confirm-new-items')));
      expect(find.byKey(const Key('prep-confirm')), findsNothing);
      await _tap(tester, find.text('15 min'));
      await _tap(tester, find.byKey(const Key('confirm-new-items')));
      await _tap(tester, find.byKey(const Key('prep-confirm')));
      expect(repo.confirmedWithout, ['c']);
      expect(repo.prep, 15);
    });

    testWidgets('with nothing left it can only decline', (tester) async {
      await _open(
        tester,
        _order('store', added: true, nothingLeft: true),
        role: AppRole.merchant,
        repo: _Repo(),
      );
      await _tap(tester, find.byKey(const Key('have-c')));
      expect(find.byKey(const Key('confirm-new-items')), findsNothing);
      expect(find.byKey(const Key('move-declined')), findsOneWidget);
    });
  });

  testWidgets('rider sees only the final list', (tester) async {
    await _open(
      tester,
      _order('done', status: 'ready', added: true, rider: 'r1'),
      role: AppRole.deliveryRider,
      repo: _Repo(),
    );
    expect(find.text('The items are final'), findsOneWidget);
    expect(find.textContaining('Halo-halo'), findsNothing);
    expect(find.textContaining('Leche flan'), findsOneWidget);
  });
}
