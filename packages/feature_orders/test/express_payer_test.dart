import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/feature_orders.dart';
import 'package:feature_profile/feature_profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _open(WidgetTester tester) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [myCodEligibleProvider.overrideWith((ref) async => true)],
      child: MaterialApp.router(
        theme: buildByaheTheme(),
        routerConfig: GoRouter(
          routes: [
            GoRoute(path: '/', builder: (_, _) => const ExpressScreen()),
          ],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

// B365-074: the person who books can be the sender or the recipient, so no
// text on the booking page says that they are the sender.
void main() {
  testWidgets('the payer is Sender or Recipient, never "me"', (tester) async {
    tester.view.physicalSize = const Size(400, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _open(tester);

    expect(find.text('Sender'), findsOneWidget);
    expect(find.text('Recipient'), findsOneWidget);
    expect(find.textContaining('(me)'), findsNothing);
    expect(find.textContaining('you sending'), findsNothing);

    expect(find.text('Cash · sender'), findsOneWidget);
    await tester.tap(find.text('Recipient'));
    await tester.pump();
    expect(find.text('Cash · recipient'), findsOneWidget);
  });

  // B365-075: the person at the pick-up is optional.
  testWidgets('the sender contact is optional, a wrong number is not sent', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _open(tester);
    final form = tester.state<FormState>(find.byType(Form));
    const wrong = 'Use a PH mobile number, like 0917 123 4567.';

    await tester.enterText(
      find.byKey(const Key('express-recipient-phone')),
      '0917 111 0001',
    );
    form.validate();
    await tester.pump();
    expect(find.text(wrong), findsNothing);

    final phone = find.byKey(const Key('express-sender-phone'));
    await tester.enterText(phone, '12345');
    form.validate();
    await tester.pump();
    expect(find.text(wrong), findsOneWidget);

    await tester.enterText(phone, '0917 111 0009');
    form.validate();
    await tester.pump();
    expect(find.text(wrong), findsNothing);
  });

  test('the sender contact goes to the server and comes back', () {
    const d = ExpressDetails(
      pickupText: 'Rizal St.',
      dropoffText: 'Mabini St.',
      payer: ExpressPayer.sender,
      recipientName: 'Ana',
      recipientPhone: '+639171110001',
      senderName: 'Lola Nena',
      senderPhone: '+639171110009',
    );
    expect(d.toJson()['sender_name'], 'Lola Nena');
    expect(d.toJson()['sender_phone'], '+639171110009');
  });

  testWidgets('the rider sees the sender contact on the parcel', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final order = Order.fromRow({
      'id': 'o1',
      'code': 'BY-1',
      'service': 'express',
      'status': 'accepted',
      'customer_id': 'c1',
      'rider_id': 'r1',
      'items_total_centavos': 0,
      'delivery_fee_centavos': 4900,
      'rider_pay_centavos': 4900,
      'booking_fee_centavos': 500,
      'convenience_fee_centavos': 500,
      'deposit_centavos': 0,
      'cash_due_centavos': 5900,
      'if_missing': 'remove',
      'pickup_text': 'Rizal St.',
      'dropoff_text': 'Mabini St.',
      'parcel_size': 'small',
      'payer': 'sender',
      'recipient_name': 'Ana',
      'recipient_phone': '+639171110001',
      'sender_name': 'Lola Nena',
      'sender_phone': '+639171110009',
      'placed_at': DateTime.now().toUtc().toIso8601String(),
      'version': 1,
    }).withItems(const []);
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          authSessionProvider.overrideWith(
            (_) => Stream.value(
              const AuthSession(
                userId: 'r1',
                role: AppRole.deliveryRider,
                status: AccountStatus.active,
              ),
            ),
          ),
          orderProvider('o1').overrideWith((_) => Stream.value(order)),
          orderTrackingProvider(
            'o1',
          ).overrideWith((_) => const Stream<OrderTracking>.empty()),
        ],
        child: MaterialApp.router(
          theme: buildByaheTheme(),
          routerConfig: GoRouter(
            routes: [
              GoRoute(
                path: '/',
                builder: (_, _) => const OrderScreen(orderId: 'o1'),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    // B365-097: the fixed fees show next to the delivery fee.
    expect(find.text('Booking fee'), findsOneWidget);
    expect(find.text('Convenience fee'), findsOneWidget);
    expect(find.text('₱59'), findsWidgets);
    expect(find.text('Lola Nena · +639171110009'), findsOneWidget);
    expect(find.text('Ana · +639171110001'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
