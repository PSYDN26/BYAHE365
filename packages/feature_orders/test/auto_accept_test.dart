import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/feature_orders.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Stores extends Fake implements StoreRepository {
  _Stores({this.kind = 'restaurant'});
  final String kind;
  final saved = <Map<String, Object?>>[];

  @override
  Future<Store?> myStore() async => Store.fromRow({
    'id': 's1',
    'kind': kind,
    'status': 'live',
    'name': 'Kusina',
    'street': 'Rizal St.',
    'lat': 13.41,
    'lng': 121.18,
    for (final s in saved) ...s,
  });

  @override
  Future<void> updateMyStore(String id, Map<String, Object?> changes) async =>
      saved.add(changes);
}

Order _order(String status, {bool auto = false, String? turn}) =>
    Order.fromRow({
      'id': 'o1',
      'code': 'BY-1',
      'service': 'food',
      'status': status,
      'customer_id': 'c1',
      'store_id': 's1',
      'items_total_centavos': 12000,
      'delivery_fee_centavos': 4900,
      'rider_pay_centavos': 4900,
      'deposit_centavos': 0,
      'cash_due_centavos': 16900,
      'if_missing': 'remove',
      'pickup_text': 'A',
      'dropoff_text': 'B',
      'placed_at': DateTime.now().toUtc().toIso8601String(),
      'change_turn': turn,
      'auto_accepted': auto,
    });

/// 360 wide = the POS list and a small phone.
Future<void> _board(
  WidgetTester tester,
  _Stores stores, [
  List<Order> orders = const [],
]) async {
  tester.view
    ..physicalSize = const Size(360, 800)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        storeRepositoryProvider.overrideWithValue(stores),
        myStoreProvider.overrideWith((_) => stores.myStore()),
        storeOrdersProvider('s1').overrideWith((_) => Stream.value(orders)),
      ],
      child: MaterialApp(
        theme: buildByaheTheme(),
        home: const Scaffold(body: LiveOrdersView()),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

final Finder _switch = find.byKey(const Key('auto-accept'));
bool _isOn(WidgetTester t) => t.widget<Switch>(_switch).value;

void main() {
  // The real font, so that the width of the header is the real one.
  setUpAll(() async {
    for (final family in [
      'packages/byahe_ui/PlusJakartaSans',
      'PlusJakartaSans',
    ]) {
      await (FontLoader(family)..addFont(
            rootBundle.load(
              'packages/byahe_ui/assets/fonts/PlusJakartaSans-800.ttf',
            ),
          ))
          .load();
    }
  });

  testWidgets('sits between Live orders and All accepted', (tester) async {
    await _board(tester, _Stores());
    final x = tester.getCenter(_switch).dx;
    expect(x, greaterThan(tester.getBottomRight(find.text('Live orders')).dx));
    expect(x, lessThan(tester.getTopLeft(find.text('All accepted')).dx));
    expect(_isOn(tester), isFalse);
  });

  testWidgets('turning on asks the preparing time and saves it', (
    tester,
  ) async {
    final stores = _Stores();
    await _board(tester, stores);
    await tester.tap(_switch);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Go back'));
    await tester.pumpAndSettle();
    expect(stores.saved, isEmpty);
    expect(_isOn(tester), isFalse);

    await tester.tap(_switch);
    await tester.pumpAndSettle();
    final time = find.byKey(const Key('auto-accept-prep'));
    expect(find.text('20'), findsOneWidget);
    await tester.enterText(time, '3');
    await tester.pump();
    expect(find.text('Type 5 to 120'), findsOneWidget);
    await tester.enterText(time, '15');
    await tester.pump();
    await tester.tap(find.byKey(const Key('auto-accept-on')));
    await tester.pumpAndSettle();
    expect(stores.saved, [
      {'auto_accept': true, 'prep_minutes': 15},
    ]);
    expect(_isOn(tester), isTrue);

    await tester.tap(_switch);
    await tester.pumpAndSettle();
    expect(stores.saved.last, {'auto_accept': false});
    expect(_isOn(tester), isFalse);
  });

  testWidgets('a pasalubong store has no preparing time', (tester) async {
    final stores = _Stores(kind: 'pasalubong');
    await _board(tester, stores);
    await tester.tap(_switch);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('auto-accept-prep')), findsNothing);
    await tester.tap(find.byKey(const Key('auto-accept-on')));
    await tester.pumpAndSettle();
    expect(stores.saved, [
      {'auto_accept': true},
    ]);
  });

  testWidgets('the header fits with every status text', (tester) async {
    await _board(tester, _Stores(), [_order('placed', turn: 'customer')]);
    expect(find.text('Customer\nis choosing'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await _board(tester, _Stores(), [_order('placed')]);
    expect(find.text('Ringing'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await _board(tester, _Stores(), [_order('accepted', auto: true)]);
    expect(find.text('Auto accepted'), findsOneWidget);
  });

  testWidgets('an order that accepted itself rings one time', (tester) async {
    var rings = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storeOrdersProvider('s1').overrideWith(
            (_) => Stream.value([_order('accepted', auto: true)]),
          ),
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
    await tester.pump();
    await tester.pump(const Duration(minutes: 1));
    expect(rings, 1);
  });
}
