import 'package:byahe_core/byahe_core.dart';
import 'package:feature_orders/feature_orders.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Store _store({
  String id = 's1',
  int? threshold,
  String? kind,
  int? value,
}) => Store.fromRow({
  'id': id,
  'kind': 'restaurant',
  'status': 'live',
  'name': 'Kusina',
  'street': 'Rizal St.',
  'lat': 13.41,
  'lng': 121.18,
  'deposit_threshold_centavos': threshold,
  'deposit_kind': kind,
  'deposit_value': value,
});

MenuItem _item(String id, int pesos, {String? cat}) => MenuItem(
  id: id,
  storeId: 's1',
  name: id,
  price: Money.pesos(pesos),
  isAvailable: true,
  categoryId: cat,
);

Order _order({
  required String status,
  String service = 'food',
  String? rider,
}) => Order.fromRow({
  'id': 'o1',
  'code': 'BY-000001',
  'service': service,
  'status': status,
  'customer_id': 'c1',
  'store_id': service == 'express' ? null : 's1',
  'rider_id': rider,
  'items_total_centavos': 10000,
  'delivery_fee_centavos': 4900,
  'rider_pay_centavos': 3920,
  'deposit_centavos': 0,
  'cash_due_centavos': 14900,
  'if_missing': 'remove',
  'pickup_text': 'A',
  'dropoff_text': 'B',
  'placed_at': '2026-12-19T10:00:00Z',
  'version': 1,
});

void main() {
  group('deposit rule (same as food.place_order)', () {
    test('no rule = no deposit', () {
      expect(_store().depositFor(const Money.pesos(5000)), Money.zero);
    });
    test('percent above threshold', () {
      final s = _store(threshold: 100000, kind: 'percent', value: 50);
      expect(s.depositFor(const Money.pesos(999)), Money.zero);
      expect(s.depositFor(const Money.pesos(1200)), const Money.pesos(600));
    });
    test('fixed is capped at the items total', () {
      final s = _store(threshold: 100, kind: 'fixed', value: 50000);
      expect(s.depositFor(const Money.pesos(300)), const Money.pesos(300));
      expect(s.depositFor(const Money.pesos(800)), const Money.pesos(500));
    });
  });

  group('cart', () {
    test('adds, counts, removes; one store at a time', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      final cart = c.read(cartProvider.notifier);
      final s1 = _store();
      expect(cart.add(s1, _item('a', 129)), isTrue);
      expect(cart.add(s1, _item('a', 129)), isTrue);
      expect(cart.add(s1, _item('b', 95)), isTrue);
      expect(c.read(cartProvider).count, 3);
      expect(c.read(cartProvider).itemsTotal, const Money.pesos(353));
      expect(cart.add(_store(id: 's2'), _item('x', 10)), isFalse);
      cart.remove('a');
      expect(c.read(cartProvider).qtyOf('a'), 1);
      cart
        ..remove('a')
        ..remove('b');
      expect(c.read(cartProvider).isEmpty, isTrue);
      expect(c.read(cartProvider).store, isNull);
    });
  });

  test('store reads embedded category names', () {
    expect(_store().categories, isEmpty);
    final s = Store.fromRow(const {
      'id': 's2',
      'kind': 'restaurant',
      'status': 'live',
      'name': 'Lutong Bahay',
      'street': 'Rizal St.',
      'lat': 13.41,
      'lng': 121.18,
      'store_category_links': [
        {
          'store_categories': {'name': 'Filipino'},
        },
        {'store_categories': null},
        {
          'store_categories': {'name': 'Grill'},
        },
      ],
    });
    expect(s.categories, ['Filipino', 'Grill']);
  });

  test('menu sections keep category order and put the rest last', () {
    final m = Menu(
      categories: const [
        MenuCategory(id: 'c2', name: 'Drinks'),
        MenuCategory(id: 'c1', name: 'Meals'),
      ],
      items: [
        _item('rice', 20),
        _item('coke', 30, cat: 'c2'),
      ],
    );
    expect(m.sections.map((s) => s.$1), ['Drinks', 'More']);
  });

  group('next steps mirror food.order_status_rules', () {
    List<OrderStatus> to(Order o, AppRole r, [String? me]) =>
        stepsFor(o, r, me).map((s) => s.to).toList();

    test('merchant: placed -> accept or decline', () {
      expect(to(_order(status: 'placed'), AppRole.merchant), [
        OrderStatus.accepted,
        OrderStatus.declined,
      ]);
    });
    test('customer can cancel only before accept (store)', () {
      expect(to(_order(status: 'placed'), AppRole.customer), [
        OrderStatus.cancelled,
      ]);
      expect(to(_order(status: 'accepted'), AppRole.customer), isEmpty);
    });
    test('rider picks up only own ready order', () {
      final o = _order(status: 'ready', rider: 'r1');
      expect(to(o, AppRole.deliveryRider, 'r1'), [OrderStatus.pickedUp]);
      expect(to(o, AppRole.deliveryRider, 'r2'), isEmpty);
    });
    test('express: rider picks up after grab', () {
      final o = _order(status: 'accepted', service: 'express', rider: 'r1');
      expect(to(o, AppRole.deliveryRider, 'r1'), [OrderStatus.pickedUp]);
      expect(to(o, AppRole.merchant), isEmpty);
    });
  });
}
