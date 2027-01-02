import 'package:byahe_core/byahe_core.dart';
import 'package:feature_orders/feature_orders.dart';
import 'package:flutter_test/flutter_test.dart';

Order _order({
  String service = 'food',
  int items = 30000,
  int deposit = 0,
  String? paidBy,
}) => Order.fromRow({
  'id': 'o1',
  'code': 'BY-1',
  'service': service,
  'status': 'ready',
  'customer_id': 'c1',
  'store_id': service == 'express' ? null : 's1',
  'items_total_centavos': items,
  'delivery_fee_centavos': 4900,
  'rider_pay_centavos': 3920,
  'deposit_centavos': deposit,
  'cash_due_centavos': items + 4900 - deposit,
  'if_missing': 'remove',
  'pickup_text': 'A',
  'dropoff_text': 'B',
  'placed_at': DateTime.now().toUtc().toIso8601String(),
  'version': 1,
  'store_paid_by': paidBy,
});

void main() {
  test('rider pays the store the items total at pick-up', () {
    final o = _order(paidBy: 'rider');
    expect(o.customerPaidStore, isFalse);
    expect(o.storeCash, const Money(30000));
    expect(o.cashDue, const Money(34900));
  });

  test('after a deposit the rider pays the store only the rest', () {
    expect(
      _order(deposit: 10000, paidBy: 'rider').storeCash,
      const Money(20000),
    );
  });

  test('customer paid the store: the rider pays nothing, collects the fee', () {
    final o = _order(deposit: 30000, paidBy: 'customer');
    expect(o.customerPaidStore, isTrue);
    expect(o.storeCash, Money.zero);
    expect(o.cashDue, const Money(4900));
  });

  test('express has no store to pay', () {
    expect(_order(service: 'express', items: 0).storeCash, Money.zero);
  });

  test('pool job reads what the rider pays the store', () {
    final j = PoolJob.fromRow({
      'order_id': 'o1',
      'code': 'BY-1',
      'service': 'food',
      'status': 'ready',
      'pickup_text': 'Grill',
      'pickup_lat': 13.41,
      'pickup_lng': 121.18,
      'dropoff_lat': 13.42,
      'dropoff_lng': 121.19,
      'rider_pay_centavos': 3920,
      'cash_due_centavos': 34900,
      'distance_m': 2000,
      'placed_at': DateTime.now().toUtc().toIso8601String(),
      'store_cash_centavos': 30000,
    });
    expect(j.storeCash, const Money(30000));
  });
}
