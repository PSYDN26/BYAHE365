import 'package:flutter_test/flutter_test.dart';
import 'package:byahe365_prototype/data/mock.dart';

void main() {
  test('an item marked not available is removed from the total', () {
    final r = restaurants[0];
    final o = makeOrder('T-2', 'You', r, homeAddress, [CartLine(r.menu[0], 2), CartLine(r.menu[1], 1)], 0, OrderStatus.pending)
      ..ifUnavailable = IfUnavailable.call;
    final full = o.total;
    o.lines[1].unavailable = true;
    expect(o.removed.single.item, r.menu[1]);
    expect(o.total, full - r.menu[1].price);
    expect(o.subtotal, 2 * r.menu[0].price);
    expect(o.ifUnavailable, IfUnavailable.call);
  });
}
