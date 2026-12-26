import 'package:feature_orders/feature_orders.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Store _s(String id, String kind, String name, {List<String> cats = const []}) =>
    Store.fromRow({
      'id': id,
      'kind': kind,
      'status': 'live',
      'name': name,
      'street': 'Rizal St.',
      'lat': 13.41,
      'lng': 121.18,
      'store_category_links': [
        for (final c in cats)
          {
            'store_categories': {'name': c},
          },
      ],
    });

void main() {
  test('store search matches name, category and street, any case', () {
    final s = _s('a', 'restaurant', 'Kusina ni Nena', cats: ['Filipino']);
    expect(s.matches(''), isTrue);
    expect(s.matches('NENA'), isTrue);
    expect(s.matches('filip'), isTrue);
    expect(s.matches('rizal'), isTrue);
    expect(s.matches('pizza'), isFalse);
  });

  testWidgets('one search shows food and pasalubong apart (BUG-004)', (
    tester,
  ) async {
    final food = [_s('f1', 'restaurant', 'Kusina ni Nena')];
    final pasa = [_s('p1', 'pasalubong', 'Suman sa Lihiya Shop')];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          liveStoresProvider(
            StoreKind.restaurant,
          ).overrideWith((ref) async => food),
          liveStoresProvider(
            StoreKind.pasalubong,
          ).overrideWith((ref) async => pasa),
        ],
        child: const MaterialApp(home: StoreSearchScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Food Delivery (1)'), findsOneWidget);
    expect(find.text('Pasalubong (1)'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('store-search-field')),
      'suman',
    );
    await tester.pumpAndSettle();
    expect(find.text('Pasalubong (1)'), findsOneWidget);
    expect(find.text('Food Delivery (1)'), findsNothing);
    expect(find.text('Suman sa Lihiya Shop'), findsOneWidget);

    await tester.tap(find.text('Food'));
    await tester.pumpAndSettle();
    expect(find.text('Nothing found'), findsOneWidget);
  });
}
