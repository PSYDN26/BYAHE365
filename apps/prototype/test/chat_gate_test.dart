import 'package:flutter_test/flutter_test.dart';
import 'package:byahe365_prototype/data/chat.dart';
import 'package:byahe365_prototype/data/mock.dart';

void main() {
  test('food chat: shop until pickup, then rider; each side sees only its part', () {
    final hub = ChatHub();
    final o = makeOrder('T-1', 'You', restaurants[0], homeAddress, [CartLine(restaurants[0].menu[0], 1)], 0, OrderStatus.pending);

    // Before pickup: customer <-> merchant. The rider cannot chat yet.
    expect(hub.counterpart(o, ChatSide.customer), ChatSide.merchant);
    expect(hub.gate(o, ChatSide.customer), ChatGate.open);
    expect(hub.gate(o, ChatSide.merchant), ChatGate.open);
    expect(hub.gate(o, ChatSide.rider), ChatGate.notYet);
    hub.send(o, ChatSide.customer, 'Extra rice po');
    hub.send(o, ChatSide.rider, 'too early');
    expect(hub.thread(o).msgs.any((m) => m.text == 'too early'), isFalse);

    // Hand-off at pickup.
    o.rider = 'Ramon C.';
    o.status = OrderStatus.pickedUp;
    expect(hub.counterpart(o, ChatSide.customer), ChatSide.rider);
    expect(hub.gate(o, ChatSide.merchant), ChatGate.readOnly);
    expect(hub.gate(o, ChatSide.rider), ChatGate.open);
    hub.send(o, ChatSide.merchant, 'after hand-off');
    expect(hub.thread(o).msgs.any((m) => m.text == 'after hand-off'), isFalse);
    hub.send(o, ChatSide.customer, 'Nasa gate po ako');
    hub.logCall(o, ChatSide.rider, 42);

    // The rider does not see the shop part; the merchant does not see the rider part; the customer sees all.
    bool has(ChatSide me, String t) => hub.visible(o, me).any((m) => m.text == t);
    expect(has(ChatSide.rider, 'Extra rice po'), isFalse);
    expect(has(ChatSide.rider, 'Nasa gate po ako'), isTrue);
    expect(has(ChatSide.merchant, 'Extra rice po'), isTrue);
    expect(has(ChatSide.merchant, 'Nasa gate po ako'), isFalse);
    expect(has(ChatSide.customer, 'Extra rice po') && has(ChatSide.customer, 'Nasa gate po ako'), isTrue);

    // Delivered: closed for everyone, reports still work with the reporter's view.
    o.status = OrderStatus.delivered;
    for (final s in [ChatSide.customer, ChatSide.rider, ChatSide.merchant]) {
      expect(hub.gate(o, s), ChatGate.closed);
    }
    expect(hub.thread(o).closedAt, isNotNull);
    final r = hub.report(o, ChatSide.rider, ReportReason.suspicious, 'test');
    expect(r.transcript.any((m) => m.callSecs == 42), isTrue);
    expect(r.transcript.any((m) => m.text == 'Extra rice po'), isFalse);
    expect(hub.reports.first, r);
  });
}
