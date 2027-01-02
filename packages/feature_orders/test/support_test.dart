import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/feature_orders.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

SupportTicket _ticket(String id, SupportStatus status) => SupportTicket(
  id: id,
  customerId: 'c1',
  orderId: 'o1',
  topic: SupportTopic.depositRefund,
  status: status,
  createdAt: DateTime(2026, 12, 25, 9),
  updatedAt: DateTime(2026, 12, 25, 9),
);

class _Support implements SupportRepository {
  final opened = <(SupportTopic, String, String?)>[];
  final replies = <String>[];
  final closed = <(String, String?)>[];
  SupportStatus status = SupportStatus.open;
  AppFailure? failOpen;
  final msgs = <SupportMessage>[
    SupportMessage(
      id: 1,
      fromStaff: false,
      body: 'Store cancelled after my deposit.',
      at: DateTime(2026, 12, 25, 9),
    ),
  ];

  @override
  Future<String> open({
    required SupportTopic topic,
    required String message,
    String? orderId,
  }) async {
    if (failOpen case final e?) throw e;
    opened.add((topic, message, orderId));
    return 't1';
  }

  @override
  Future<void> reply(String ticketId, String body) async {
    replies.add(body);
    msgs.add(
      SupportMessage(id: 2, fromStaff: true, body: body, at: DateTime(2026)),
    );
    status = SupportStatus.answered;
  }

  @override
  Future<void> close(String ticketId, {String? note}) async {
    closed.add((ticketId, note));
    status = SupportStatus.closed;
  }

  @override
  Future<List<SupportTicket>> list({required bool closed}) async =>
      closed ? [_ticket('t9', SupportStatus.closed)] : [_ticket('t1', status)];

  @override
  Future<SupportTicket> ticket(String id) async => _ticket(id, status);

  @override
  Future<List<SupportMessage>> messages(String ticketId) async => List.of(msgs);
}

Widget _routed(_Support repo, String start) {
  final router = GoRouter(
    initialLocation: start,
    routes: [
      GoRoute(
        path: '/orders/:id/help',
        builder: (_, s) => NewTicketScreen(
          orderId: s.pathParameters['id'],
          topic: s.uri.queryParameters['topic'] == null
              ? null
              : SupportTopic.fromWire(s.uri.queryParameters['topic']),
        ),
      ),
      GoRoute(
        path: '/support/:id',
        builder: (_, s) => TicketScreen(ticketId: s.pathParameters['id']!),
      ),
    ],
  );
  return ProviderScope(
    overrides: [supportRepositoryProvider.overrideWithValue(repo)],
    child: MaterialApp.router(theme: buildByaheTheme(), routerConfig: router),
  );
}

void main() {
  testWidgets('customer must pick a topic and write a message', (
    tester,
  ) async {
    final repo = _Support();
    await tester.pumpWidget(_routed(repo, '/orders/o1/help'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('help-send')));
    await tester.pumpAndSettle();
    expect(find.text('Pick what this is about.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('help-topic-late')));
    await tester.enterText(find.byKey(const Key('help-message')), 'hi');
    await tester.tap(find.byKey(const Key('help-send')));
    await tester.pumpAndSettle();
    expect(
      find.text('Tell us a bit more (at least 5 letters).'),
      findsOneWidget,
    );
    expect(repo.opened, isEmpty);
  });

  testWidgets('deposit link pre-picks the topic, sends, opens the ticket', (
    tester,
  ) async {
    final repo = _Support();
    await tester.pumpWidget(
      _routed(repo, '/orders/o1/help?topic=deposit_refund'),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('help-message')),
      'Store cancelled after my deposit.',
    );
    await tester.tap(find.byKey(const Key('help-send')));
    await tester.pumpAndSettle();
    expect(repo.opened.single.$1, SupportTopic.depositRefund);
    expect(repo.opened.single.$3, 'o1');
    expect(find.text('Support ticket'), findsOneWidget);
    expect(find.text('Store cancelled after my deposit.'), findsOneWidget);
    expect(find.byKey(const Key('ticket-close')), findsNothing);
  });

  testWidgets('server refusal shows its message', (tester) async {
    final repo = _Support()
      ..failOpen = const RejectedFailure(
        'You have 5 open tickets. Please wait for an answer first.',
      );
    await tester.pumpWidget(_routed(repo, '/orders/o1/help?topic=late'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('help-message')), 'Very late');
    await tester.tap(find.byKey(const Key('help-send')));
    await tester.pumpAndSettle();
    expect(
      find.text('You have 5 open tickets. Please wait for an answer first.'),
      findsOneWidget,
    );
  });

  testWidgets('customer sees each ticket status, also resolved ones', (
    tester,
  ) async {
    final repo = _Support()..status = SupportStatus.answered;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [supportRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          theme: buildByaheTheme(),
          home: const MyTicketsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('In progress'), findsOneWidget);
    await tester.tap(find.text('Resolved'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ticket-t9')), findsOneWidget);
    expect(find.byType(TicketStatusTag), findsOneWidget);
  });

  testWidgets('CSR answers, then closes the ticket', (tester) async {
    final repo = _Support();
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [supportRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          theme: buildByaheTheme(),
          home: const Scaffold(body: SupportQueue()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Pick a ticket'), findsOneWidget);
    await tester.tap(find.byKey(const Key('ticket-t1')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('ticket-reply')),
      'We are checking with the store.',
    );
    await tester.tap(find.byKey(const Key('ticket-send')));
    await tester.pumpAndSettle();
    expect(repo.replies.single, 'We are checking with the store.');
    expect(find.text('In progress'), findsWidgets);
    await tester.tap(find.byKey(const Key('ticket-close')));
    await tester.pumpAndSettle();
    expect(repo.closed.single, ('t1', null));
    expect(find.byKey(const Key('ticket-reply')), findsNothing);
  });
}
