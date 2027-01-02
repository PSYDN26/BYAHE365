import 'dart:async';

import 'package:byahe_notify/byahe_notify.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

PushMessage _step(int n) => PushMessage(
  title: 'Order BY-1',
  body: 'Step $n',
  data: const {'type': 'order', 'order_id': 'o1'},
  tapped: false,
);

void main() {
  testWidgets('a new alert replaces the old ones and goes away by itself', (
    tester,
  ) async {
    final messages = StreamController<PushMessage>();
    addTearDown(messages.close);
    final key = GlobalKey<ScaffoldMessengerState>();
    var seen = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          pushMessagesProvider.overrideWith((_) => messages.stream),
        ],
        child: MaterialApp(
          scaffoldMessengerKey: key,
          builder: (_, child) => PushHandler(
            messengerKey: key,
            onOpen: (_) {},
            onMessage: () => seen++,
            child: child!,
          ),
          home: const Scaffold(),
        ),
      ),
    );
    for (final n in [3, 4, 5]) {
      messages.add(_step(n));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.pump(const Duration(seconds: 1));
    expect(seen, 3);
    expect(find.textContaining('Step 5'), findsOneWidget);
    expect(find.textContaining('Step 4'), findsNothing);
    // Nobody tapped "Open": it still leaves.
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
  });
}
