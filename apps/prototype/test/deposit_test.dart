import 'package:flutter_test/flutter_test.dart';
import 'package:byahe365_prototype/data/chat.dart';
import 'package:byahe365_prototype/data/mock.dart';
import 'package:byahe365_prototype/data/store.dart';

void main() {
  final r = restaurants[0];

  test('large order: deposit request, proof, confirm takes it off the cash', () {
    final hub = ChatHub();
    final s = settingsOf(r)
      ..largeOrderOn = true
      ..largeOrderAmount = 1500
      ..depositType = DepositType.percent
      ..depositValue = 30
      ..qrUploaded = true;
    final small = makeOrder('T-S', 'You', r, homeAddress, [CartLine(r.menu[0], 1)], 0, OrderStatus.pending);
    applyLargeOrderRule(small);
    expect(small.deposit, 0);

    final o = makeOrder('T-L', 'You', r, homeAddress, [CartLine(r.menu[0], 12)], 0, OrderStatus.pending);
    applyLargeOrderRule(o);
    expect(o.subtotal, greaterThanOrEqualTo(s.largeOrderAmount));
    expect(o.deposit, (o.subtotal * 0.3).roundToDouble());

    hub.requestDeposit(o);
    expect(o.depositState, DepositState.waiting);
    expect(hub.thread(o).msgs.any((m) => m.kind == MsgKind.depositRequest), isTrue);

    hub.uploadProof(o, '123');
    expect(o.depositState, DepositState.proofSent);
    expect(o.cashAtDrop, o.total, reason: 'not deducted before the shop confirms');

    hub.confirmDeposit(o);
    expect(o.depositState, DepositState.confirmed);
    expect(o.cashAtDrop, o.total - o.deposit);

    // Shop cancels after the deposit: the customer files a CSR ticket.
    hub.merchantCancel(o, 'test');
    expect(o.status, OrderStatus.cancelled);
    final t = hub.fileTicket(o, '');
    expect(t.isTicket, isTrue);
    expect(t.amount, o.deposit);
    expect(hub.ticketFor(o), t);
  });

  test('a store has 1 to 3 categories from the admin list', () {
    final cats = StoreCategories();
    final shop = restaurants[1];
    shop.categories = ['BBQ'];
    expect(cats.toggle(shop, 'BBQ'), isNotNull, reason: 'keep at least 1');
    expect(cats.toggle(shop, 'Filipino'), isNull);
    expect(cats.toggle(shop, 'Casual'), isNull);
    expect(cats.toggle(shop, 'Seafood'), isNotNull, reason: 'max 3');
    expect(cats.add(ShopKind.food, 'bbq'), isNotNull, reason: 'no duplicates');
    cats.remove(ShopKind.food, 'Casual');
    expect(shop.categories.contains('Casual'), isFalse);
  });
}
