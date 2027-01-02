import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/feature_orders.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final _store = Store.fromRow(const {
  'id': 's1',
  'kind': 'restaurant',
  'status': 'live',
  'name': 'Kusina',
  'street': 'Rizal St.',
  'lat': 13.41,
  'lng': 121.18,
});

Order _order(String id, String status, {int deposit = 0}) => Order.fromRow({
  'id': id,
  'code': 'BY-$id',
  'service': 'food',
  'status': status,
  'customer_id': 'c1',
  'store_id': 's1',
  'items_total_centavos': 25000,
  'delivery_fee_centavos': 4900,
  'rider_pay_centavos': 3920,
  'deposit_centavos': deposit * 100,
  'cash_due_centavos': 29900 - deposit * 100,
  'if_missing': 'remove',
  'pickup_text': 'A',
  'dropoff_text': 'B',
  'placed_at': DateTime.now().toUtc().toIso8601String(),
  'version': 1,
});

/// Server stand-in: one holder per mode, like food.store_devices.
class _Modes implements StoreModeRepository {
  final holders = <StoreMode, String>{};
  final labels = <StoreMode, String>{};
  final seen = <StoreMode, DateTime>{};
  bool noStore = false;

  @override
  Future<ModeClaim> claim(
    StoreMode mode, {
    required String deviceId,
    required String label,
    bool takeOver = false,
  }) async {
    if (noStore) throw const RejectedFailure('Set up your store first.');
    final held = holders[mode];
    if (held != null && held != deviceId && !takeOver) {
      return ModeTaken(
        label: labels[mode]!,
        seenAt: seen[mode] ?? DateTime.now(),
      );
    }
    holders.removeWhere((_, d) => d == deviceId);
    holders[mode] = deviceId;
    labels[mode] = label;
    return ModeClaimed(mode);
  }

  @override
  Future<StoreMode?> heartbeat(String deviceId) async {
    for (final e in holders.entries) {
      if (e.value == deviceId) return e.key;
    }
    return null;
  }

  @override
  Future<void> release(String deviceId) async =>
      holders.removeWhere((_, d) => d == deviceId);
}

class _Device implements DeviceIdStore {
  const _Device(this.id);
  final String id;
  @override
  Future<String> deviceId() async => id;
}

Widget _app(
  Widget child, {
  required _Modes modes,
  String device = 'd1',
  List<Order> orders = const [],
}) => ProviderScope(
  overrides: [
    storeModeRepositoryProvider.overrideWithValue(modes),
    deviceIdStoreProvider.overrideWithValue(_Device(device)),
    myStoreProvider.overrideWith((_) async => _store),
    storeOrdersProvider('s1').overrideWith((_) => Stream.value(orders)),
  ],
  child: MaterialApp(theme: buildByaheTheme(), home: child),
);

Widget _gate({Duration every = const Duration(minutes: 1)}) => StoreModeGate(
  checkEvery: every,
  builder: (_, mode) => Scaffold(body: Text('In ${mode.label}')),
);

/// What Change mode in the side menu does.
Future<void> _changeMode(WidgetTester tester) async {
  final container = ProviderScope.containerOf(
    tester.element(find.byType(StoreModeGate)),
  );
  await container.read(storeModeProvider.notifier).release();
  await tester.pumpAndSettle();
}

/// Each account has its own store; null = not set up yet.
class _Stores extends Fake implements StoreRepository {
  _Stores(this.current);
  Store? current;
  @override
  Future<Store?> myStore() async => current;
}

AuthSession _merchant(String id) => AuthSession(
  userId: id,
  role: AppRole.merchant,
  status: AccountStatus.active,
);

void main() {
  testWidgets('opens in POS without asking; Change mode shows the choice', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 2000);
    addTearDown(tester.view.reset);
    final modes = _Modes();
    await tester.pumpWidget(_app(_gate(), modes: modes));
    await tester.pumpAndSettle();
    expect(find.text('In POS'), findsOneWidget);
    expect(modes.holders[StoreMode.pos], 'd1');

    await _changeMode(tester);
    expect(find.text('How will you use this device?'), findsOneWidget);
    expect(find.byKey(const Key('mode-notice')), findsNothing);
  });

  testWidgets('a device keeps the mode it holds', (tester) async {
    final modes = _Modes()..holders[StoreMode.foh] = 'd1';
    await tester.pumpWidget(_app(_gate(), modes: modes));
    await tester.pumpAndSettle();
    expect(find.text('In Front of house'), findsOneWidget);
    expect(modes.holders[StoreMode.pos], isNull);
  });

  testWidgets('POS moves here when the other device was closed', (
    tester,
  ) async {
    final modes = _Modes()
      ..holders[StoreMode.pos] = 'old'
      ..labels[StoreMode.pos] = 'Old laptop'
      ..seen[StoreMode.pos] = DateTime.now().subtract(
        const Duration(minutes: 11),
      );
    await tester.pumpWidget(_app(_gate(), modes: modes));
    await tester.pumpAndSettle();
    expect(find.text('In POS'), findsOneWidget);
    expect(modes.holders[StoreMode.pos], 'd1');
  });

  test(
    'another account in the same browser starts without the old store',
    () async {
      final session = StreamController<AuthSession?>();
      addTearDown(session.close);
      final stores = _Stores(_store);
      final modes = _Modes();
      final c = ProviderContainer(
        overrides: [
          authSessionProvider.overrideWith((_) => session.stream),
          storeRepositoryProvider.overrideWithValue(stores),
          storeModeRepositoryProvider.overrideWithValue(modes),
          deviceIdStoreProvider.overrideWithValue(const _Device('d1')),
        ],
      );
      addTearDown(c.dispose);
      final live = <String?>[];
      c
        ..listen(myLiveStoreIdProvider, (_, v) => live.add(v))
        ..listen(storeModeProvider, (_, _) {});
      session.add(_merchant('a'));
      await pumpEventQueue();
      expect(c.read(myLiveStoreIdProvider), 's1');
      expect(c.read(storeModeProvider).value, StoreMode.pos);

      // The next account has no store: no mode is claimed for it.
      stores.current = null;
      modes.noStore = true;
      session.add(_merchant('b'));
      await pumpEventQueue();
      expect(live.last, isNull);
      expect(c.read(myStoreProvider).value, isNull);
      expect(c.read(storeModeProvider).hasError, isFalse);
      expect(c.read(storeModeProvider).value, isNull);
    },
  );

  testWidgets('pick a mode; a held mode asks before moving it', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 2000);
    addTearDown(tester.view.reset);
    final modes = _Modes()
      ..holders[StoreMode.pos] = 'tablet'
      ..labels[StoreMode.pos] = 'Counter tablet';
    await tester.pumpWidget(_app(_gate(), modes: modes));
    await tester.pumpAndSettle();
    expect(find.text('How will you use this device?'), findsOneWidget);
    expect(
      find.textContaining('POS is in use on "Counter tablet"'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('mode-pos')));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('"Counter tablet" has POS mode'),
      findsOneWidget,
    );
    await tester.tap(find.text('Keep it there'));
    await tester.pumpAndSettle();
    expect(modes.holders[StoreMode.pos], 'tablet');

    await tester.tap(find.byKey(const Key('mode-pos')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('mode-take-over')));
    await tester.pumpAndSettle();
    expect(find.text('In POS'), findsOneWidget);
    expect(modes.holders[StoreMode.pos], 'd1');
  });

  testWidgets('a free mode opens at once and names the device', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 2000);
    addTearDown(tester.view.reset);
    final modes = _Modes();
    await tester.pumpWidget(_app(_gate(), modes: modes));
    await tester.pumpAndSettle();
    await _changeMode(tester);
    await tester.enterText(
      find.byKey(const Key('mode-device-name')),
      'Kitchen phone',
    );
    await tester.tap(find.byKey(const Key('mode-foh')));
    await tester.pumpAndSettle();
    expect(find.text('In Front of house'), findsOneWidget);
    expect(modes.labels[StoreMode.foh], 'Kitchen phone');
  });

  testWidgets('losing the mode to another device returns to the picker', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 2000);
    addTearDown(tester.view.reset);
    final modes = _Modes()..holders[StoreMode.onePhone] = 'd1';
    await tester.pumpWidget(
      _app(_gate(every: const Duration(seconds: 5)), modes: modes),
    );
    await tester.pumpAndSettle();
    expect(find.text('In One phone'), findsOneWidget);

    modes.holders[StoreMode.onePhone] = 'other';
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('mode-notice')), findsOneWidget);
    expect(find.text('One phone mode moved to another device.'), findsOne);
  });

  testWidgets('FOH lists deposits to check first, with a chat button', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const Scaffold(body: FohOrdersView()),
        modes: _Modes(),
        orders: [
          _order('1', 'preparing'),
          _order('2', 'awaiting_deposit', deposit: 100),
          _order('3', 'delivered'),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('foh-BY-3')), findsNothing);
    final deposit = tester.getTopLeft(find.byKey(const Key('foh-BY-2')));
    final working = tester.getTopLeft(find.byKey(const Key('foh-BY-1')));
    expect(deposit.dy, lessThan(working.dy));
    expect(find.textContaining('Check the deposit proof'), findsOneWidget);
    expect(find.byKey(const Key('foh-chat-BY-1')), findsOneWidget);
  });

  testWidgets('one-phone bar shows new orders and opens the list', (
    tester,
  ) async {
    var opened = 0;
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: NewOrdersTopBar(
            onOpen: () => opened++,
            child: const Text('Menu page'),
          ),
        ),
        modes: _Modes(),
        orders: [_order('1', 'placed'), _order('2', 'placed')],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('2 orders wait for you. Tap to open.'), findsOneWidget);
    expect(find.text('Menu page'), findsOneWidget);
    await tester.tap(find.byKey(const Key('new-orders-bar')));
    expect(opened, 1);
  });

  testWidgets('no bar when nothing is new', (tester) async {
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: NewOrdersTopBar(onOpen: () {}, child: const Text('Menu page')),
        ),
        modes: _Modes(),
        orders: [_order('1', 'preparing')],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('new-orders-bar')), findsNothing);
  });
}
