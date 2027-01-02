import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/feature_orders.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Map<String, dynamic> _row(int id, String order, String sender, String body) => {
  'id': id,
  'order_id': order,
  'sender': sender,
  'sender_id': '$sender-1',
  'kind': 'text',
  'body': body,
  'created_at': '2026-12-30T08:00:00Z',
  'orders': {'code': 'BY-$order'},
};

void main() {
  test('a chat waits while its last message is not from the store', () {
    final list = waitingMessages([
      _row(9, 'a', 'system', 'Order accepted'),
      _row(8, 'a', 'customer', 'Less rice po'),
      _row(7, 'b', 'merchant', 'Ready soon'),
      _row(6, 'b', 'customer', 'How long?'),
      _row(5, 'a', 'customer', 'Hello'),
      _row(4, 'c', 'rider', 'I am outside'),
    ]);
    expect([for (final m in list) m.message.id], [8, 4]);
  });

  group('windows', () {
    late StreamController<List<WaitingMessage>> messages;
    late ProviderContainer container;
    var taps = 0;
    var sounds = 0;

    Future<void> pump(WidgetTester tester, double width) async {
      tester.view
        ..physicalSize = Size(width, 800)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      messages = StreamController.broadcast();
      addTearDown(messages.close);
      taps = 0;
      sounds = 0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authSessionProvider.overrideWith(
              (_) => Stream.value(
                const AuthSession(
                  userId: 'm1',
                  role: AppRole.merchant,
                  status: AccountStatus.active,
                ),
              ),
            ),
            storeMessagesProvider('s1').overrideWith((_) => messages.stream),
            blockedUsersProvider.overrideWith((_) async => {}),
            orderProvider('a').overrideWith((_) => const Stream.empty()),
            chatProvider('a').overrideWith((_) => Stream.value(const [])),
          ],
          child: MaterialApp(
            theme: buildByaheTheme(),
            home: Scaffold(
              body: StorePopupHost(
                storeId: 's1',
                play: () async => sounds++,
                child: Align(
                  alignment: Alignment.topLeft,
                  child: TextButton(
                    onPressed: () => taps++,
                    child: const Text('Accept order'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      container = ProviderScope.containerOf(
        tester.element(find.byType(StorePopupHost)),
      );
    }

    testWidgets('a message opens the chat, and the orders still work', (
      tester,
    ) async {
      await pump(tester, 1280);
      messages.add(waitingMessages([_row(8, 'a', 'customer', 'Less rice po')]));
      await tester.pump();
      await tester.pump();
      expect(find.text('Less rice po'), findsOneWidget);
      expect(sounds, 1);
      await tester.tap(find.text('Less rice po'));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('chat-popup')), findsOneWidget);
      expect(find.text('Less rice po'), findsNothing);

      await tester.tap(find.text('Accept order'));
      expect(taps, 1);

      // The chat is open: no second window and no sound for it.
      messages.add(waitingMessages([_row(9, 'a', 'customer', 'Salamat')]));
      await tester.pump();
      await tester.pump();
      expect(sounds, 1);
      await tester.tap(find.byKey(const Key('chat-close')));
      await tester.pump();
      expect(find.byKey(const Key('chat-popup')), findsNothing);
      expect(find.text('Salamat'), findsNothing);
    });

    testWidgets('a small screen opens the full page', (tester) async {
      await pump(tester, 600);
      expect(
        container.read(storePopupsProvider.notifier).openChat('a'),
        isFalse,
      );
    });
  });
}
