import 'package:byahe_core/byahe_core.dart';
import 'package:feature_orders/feature_orders.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Chat implements ChatRepository {
  final sent = <(String, bool)>[];

  @override
  Stream<List<ChatMessage>> watch(String orderId) => Stream.value([
    ChatMessage(
      id: 1,
      sender: ChatSender.customer,
      senderId: 'owner',
      kind: ChatKind.text,
      body: 'No onions po',
      at: DateTime.utc(2026, 12, 28),
    ),
  ]);

  @override
  Future<void> send(
    String orderId,
    String text, {
    bool asStore = false,
  }) async => sent.add((text, asStore));

  @override
  Future<Set<String>> blocked() async => const {};

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The owner ordered from their own store: customer and store are one person.
final _order = Order.fromRow(const {
  'id': 'o1',
  'code': 'BY-1',
  'service': 'food',
  'status': 'accepted',
  'customer_id': 'owner',
  'store_id': 's1',
  'rider_id': null,
  'items_total_centavos': 10000,
  'delivery_fee_centavos': 4900,
  'rider_pay_centavos': 3900,
  'deposit_centavos': 0,
  'cash_due_centavos': 14900,
  'if_missing': 'remove',
  'pickup_text': 'Kusina',
  'dropoff_text': 'Home',
  'placed_at': '2026-12-28T07:30:00Z',
});

void main() {
  for (final (role, asStore) in [
    (AppRole.customer, false),
    (AppRole.merchant, true),
  ]) {
    testWidgets('own-store order: $role writes on its own side', (
      tester,
    ) async {
      final chat = _Chat();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            chatRepositoryProvider.overrideWithValue(chat),
            orderProvider('o1').overrideWith((ref) => Stream.value(_order)),
            authSessionProvider.overrideWithValue(
              AsyncData(
                AuthSession(
                  userId: 'owner',
                  role: role,
                  status: AccountStatus.active,
                ),
              ),
            ),
          ],
          child: const MaterialApp(home: ChatScreen(orderId: 'o1')),
        ),
      );
      await tester.pump();
      await tester.pump();
      // The customer's message is "mine" (right) only on the customer side.
      final x = tester.getCenter(find.text('No onions po')).dx;
      expect(x > 400, !asStore);
      await tester.enterText(find.byKey(const Key('chat-input')), 'Hello');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(chat.sent, [('Hello', asStore)]);
    });
  }
}
