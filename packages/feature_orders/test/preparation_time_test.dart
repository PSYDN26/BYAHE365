import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:clock/clock.dart';
import 'package:feature_orders/feature_orders.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final _now = DateTime(2026, 12, 29, 14);

Order _order(
  String status, {
  String service = 'food',
  String id = 'o1',
  int? ready,
  int? eta,
  String? rider,
  String? turn,
}) => Order.fromRow({
  'id': id,
  'code': 'BY-000001',
  'service': service,
  'status': status,
  'customer_id': 'c1',
  'store_id': 's1',
  'rider_id': rider,
  'items_total_centavos': 15000,
  'delivery_fee_centavos': 4900,
  'rider_pay_centavos': 3920,
  'deposit_centavos': 0,
  'cash_due_centavos': 19900,
  'if_missing': 'remove',
  'pickup_text': 'Kusina, Rizal St.',
  'dropoff_text': 'Mabini St. 5',
  'placed_at': _now.toUtc().toIso8601String(),
  'version': 1,
  'change_turn': turn,
  'prep_minutes': ready == null ? null : 20,
  'ready_due_at': ready == null ? null : _in(ready),
  'eta_at': eta == null ? null : _in(eta),
});

String _in(int minutes) =>
    _now.add(Duration(minutes: minutes)).toUtc().toIso8601String();

class _Repo implements OrderRepository {
  final moves = <({OrderStatus to, int? prep, String key})>[];
  AppFailure? fails;

  @override
  Future<OrderStatus> move({
    required IdempotencyKey key,
    required String orderId,
    required OrderStatus from,
    required OrderStatus to,
    String? note,
    int? prepMinutes,
  }) async {
    moves.add((to: to, prep: prepMinutes, key: key.value));
    if (fails case final f?) throw f;
    return to;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Runs [body] with the clock at 2:00 PM.
void _at2(String name, Future<void> Function(WidgetTester) body) => testWidgets(
  name,
  (tester) => withClock(Clock.fixed(_now), () => body(tester)),
);

Future<void> _actions(WidgetTester tester, Order o, _Repo repo) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authSessionProvider.overrideWith(
          (_) => Stream.value(
            const AuthSession(
              userId: 'owner',
              role: AppRole.merchant,
              status: AccountStatus.active,
            ),
          ),
        ),
        orderRepositoryProvider.overrideWithValue(repo),
        orderProvider('o1').overrideWith((_) => Stream.value(o)),
      ],
      child: MaterialApp(
        theme: buildByaheTheme(),
        home: Scaffold(
          body: SingleChildScrollView(child: OrderActions(order: o)),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _show(WidgetTester tester, Widget child) => tester.pumpWidget(
  MaterialApp(
    theme: buildByaheTheme(),
    home: Scaffold(body: SingleChildScrollView(child: child)),
  ),
);

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.tap(f);
  // The button spins behind the open question, so nothing ever settles.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
}

final Finder _accept = find.byKey(const Key('move-accepted'));

void main() {
  group('store accepts', () {
    _at2('only after a time and a confirmation', (tester) async {
      final repo = _Repo();
      await _actions(tester, _order('placed'), repo);
      await _tap(tester, _accept);
      expect(find.byKey(const Key('prep-confirm')), findsNothing);

      await _tap(tester, find.text('20 min'));
      await _tap(tester, _accept);
      expect(find.textContaining('Preparation: 20 minutes'), findsOneWidget);
      expect(find.textContaining('Ready at 2:20'), findsOneWidget);
      await _tap(tester, find.text('Go back'));
      expect(repo.moves, isEmpty);

      await _tap(tester, _accept);
      await _tap(tester, find.byKey(const Key('prep-confirm')));
      expect(repo.moves.single.to, OrderStatus.accepted);
      expect(repo.moves.single.prep, 20);
    });

    _at2('with custom minutes from 1 to 120', (tester) async {
      final repo = _Repo();
      await _actions(tester, _order('placed'), repo);
      await _tap(tester, find.text('Custom'));
      final field = find.byKey(const Key('prep-custom'));
      for (final bad in ['0', '121']) {
        await tester.enterText(field, bad);
        await tester.pump();
        expect(find.text('Type 1 to 120'), findsOneWidget);
        await _tap(tester, _accept);
        expect(find.byKey(const Key('prep-confirm')), findsNothing);
      }
      await tester.enterText(field, '45');
      await tester.pump();
      await _tap(tester, _accept);
      await _tap(tester, find.byKey(const Key('prep-confirm')));
      expect(repo.moves.single.prep, 45);
    });

    _at2('a retry keeps the key, another time gets a new one', (tester) async {
      final repo = _Repo()..fails = const NetworkFailure();
      await _actions(tester, _order('placed'), repo);
      for (final t in ['10 min', '10 min', '15 min']) {
        await _tap(tester, find.text(t));
        await _tap(tester, _accept);
        await _tap(tester, find.byKey(const Key('prep-confirm')));
      }
      expect(repo.moves[1].key, repo.moves[0].key);
      expect(repo.moves[2].key, isNot(repo.moves[0].key));
    });

    _at2('pasalubong as before, with no time', (tester) async {
      final repo = _Repo();
      await _actions(tester, _order('placed', service: 'pasalubong'), repo);
      expect(find.byKey(const Key('prep-time')), findsNothing);
      await _tap(tester, _accept);
      expect(repo.moves.single.prep, isNull);
    });
  });

  group('customer sees', () {
    _at2('the confirmation and the arrival', (tester) async {
      await _show(
        tester,
        ArrivalCard(order: _order('accepted', ready: 20, eta: 28)),
      );
      expect(find.text('28–38 min'), findsOneWidget);
      expect(find.text('2:28 PM – 2:38 PM'), findsOneWidget);
      expect(
        find.textContaining('The store confirmed your order'),
        findsOneWidget,
      );
      expect(find.textContaining('about 20 minutes'), findsOneWidget);
    });

    _at2('an honest line when the food is late', (tester) async {
      await _show(
        tester,
        ArrivalCard(order: _order('preparing', ready: -15, eta: -11)),
      );
      expect(find.text('Any minute now'), findsOneWidget);
      expect(find.textContaining('longer than planned'), findsOneWidget);
      expect(find.textContaining('a little more time'), findsOneWidget);
    });

    _at2('the times in the order timeline', (tester) async {
      await _show(
        tester,
        OrderProgress(order: _order('preparing', ready: 20, eta: 28)),
      );
      expect(find.text('Ready about 2:20 PM'), findsOneWidget);
      expect(
        find.text('Estimated arrival 2:28 PM – 2:38 PM'),
        findsOneWidget,
      );
      await _show(tester, OrderProgress(order: _order('preparing')));
      expect(find.textContaining('Estimated arrival'), findsNothing);
      await _show(
        tester,
        OrderProgress(order: _order('delivered', ready: 20, eta: 28)),
      );
      expect(find.textContaining('Estimated arrival'), findsNothing);
    });
  });

  _at2('store and rider see the time left, then how late it is', (
    tester,
  ) async {
    await _show(tester, KitchenTime(_now.add(const Duration(minutes: 9))));
    expect(find.text('Ready in 9 min · 2:09 PM'), findsOneWidget);
    await _show(tester, KitchenTime(_now.subtract(const Duration(minutes: 4))));
    expect(find.text('4 min late'), findsOneWidget);
  });

  testWidgets('the new order voice repeats until the store answers', (
    tester,
  ) async {
    final orders = StreamController<List<Order>>();
    addTearDown(orders.close);
    var rings = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storeOrdersProvider('s1').overrideWith((_) => orders.stream),
        ],
        child: MaterialApp(
          home: NewOrderRinger(
            storeId: 's1',
            play: () async => rings++,
            child: const Text('any page'),
          ),
        ),
      ),
    );
    Future<void> show(List<Order> list) async {
      orders.add(list);
      await tester.pump();
      await tester.pump();
    }

    await show([_order('awaiting_deposit')]);
    expect(rings, 1);
    await tester.pump(const Duration(minutes: 1));
    expect(rings, 1, reason: 'a deposit order rings one time');

    await show([_order('placed')]);
    expect(rings, 2);
    await tester.pump(const Duration(seconds: 12));
    expect(rings, 3);
    await show([_order('placed', turn: 'customer')]);
    await tester.pump(const Duration(minutes: 1));
    expect(rings, 3, reason: 'quiet while the customer chooses');

    await show([_order('placed', turn: 'store')]);
    expect(rings, 4);
    await show([_order('accepted', ready: 20, eta: 28)]);
    await tester.pump(const Duration(minutes: 1));
    expect(rings, 4, reason: 'accepted: quiet');
  });
}
