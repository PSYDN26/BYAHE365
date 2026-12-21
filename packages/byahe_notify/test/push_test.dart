import 'package:byahe_notify/byahe_notify.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('push stays off without Firebase values', () {
    expect(PushConfig.fromDefines().isSet, isFalse);
  });

  test('message helpers read order data', () {
    const m = PushMessage(
      title: 't',
      body: 'b',
      data: {'type': 'chat', 'order_id': 'o1'},
      tapped: true,
    );
    expect(m.orderId, 'o1');
    expect(m.isChat, isTrue);
  });
}
