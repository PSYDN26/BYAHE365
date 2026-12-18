import 'package:flutter_test/flutter_test.dart';
import 'package:byahe365_prototype/data/chat.dart';
import 'package:byahe365_prototype/data/mock.dart';

void main() {
  test('chat and calls only while the order is ongoing; report keeps the conversation', () {
    final hub = ChatHub();
    final o = makeOrder('T-1', 'You', restaurants[0], homeAddress, [CartLine(restaurants[0].menu[0], 1)], 0, OrderStatus.preparing);

    expect(hub.isOpen(o), isFalse, reason: 'no rider yet');
    hub.send(o, ChatSide.customer, 'too early');
    expect(hub.thread(o).msgs.where((m) => m.side == ChatSide.customer), isEmpty);

    o.rider = 'Ramon C.';
    o.status = OrderStatus.assigned;
    expect(hub.isOpen(o), isTrue);
    hub.send(o, ChatSide.customer, 'Nasa gate po ako');
    o.status = OrderStatus.pickedUp;
    expect(hub.isOpen(o), isTrue);
    hub.logCall(o, ChatSide.rider, 42);

    o.status = OrderStatus.delivered;
    expect(hub.isOpen(o), isFalse);
    final t = hub.thread(o);
    expect(t.closedAt, isNotNull);
    hub.send(o, ChatSide.customer, 'after delivery');
    expect(t.msgs.any((m) => m.text == 'after delivery'), isFalse);

    final r = hub.report(o, ChatSide.customer, ReportReason.suspicious, 'test');
    expect(r.aboutName, 'Ramon C.');
    expect(r.transcript.any((m) => m.text == 'Nasa gate po ako'), isTrue);
    expect(r.transcript.any((m) => m.callSecs == 42), isTrue);
    expect(hub.reports.first, r);
  });
}
