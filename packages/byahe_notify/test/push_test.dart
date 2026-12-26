import 'package:byahe_notify/byahe_notify.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('push stays off without Firebase values', () {
    expect(PushConfig.fromDefines().isSet, isFalse);
  });

  test('rider app uses its own Firebase app id', () {
    const c = PushConfig(
      apiKey: 'k',
      projectId: 'p',
      senderId: 's',
      appIdAndroid: 'a-cust',
      appIdIos: 'i-cust',
      appIdWeb: 'w',
      vapidKey: '',
      appIdAndroidPartner: 'a-rider',
      appIdIosPartner: 'i-rider',
    );
    expect(
      c.appIdFor(PushApp.partner, platform: TargetPlatform.android, web: false),
      'a-rider',
    );
    expect(
      c.appIdFor(PushApp.partner, platform: TargetPlatform.iOS, web: false),
      'i-rider',
    );
    expect(
      c.appIdFor(PushApp.customer, platform: TargetPlatform.iOS, web: false),
      'i-cust',
    );
    expect(c.appIdFor(PushApp.web, web: true), 'w');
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
