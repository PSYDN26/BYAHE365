import 'package:byahe_core/byahe_core.dart';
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

  Future<void> open(
    WidgetTester tester, {
    required Future<Map<String, List<String>>> Function(String) dishes,
    Future<List<Store>> Function()? pasalubong,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          storeRepositoryProvider.overrideWithValue(_Repo(dishes)),
          liveStoresProvider(StoreKind.restaurant).overrideWith(
            (ref) async => [_s('f1', 'restaurant', 'Kusina ni Nena')],
          ),
          liveStoresProvider(StoreKind.pasalubong).overrideWith(
            (ref) =>
                pasalubong?.call() ??
                Future.value([_s('p1', 'pasalubong', 'Tindahan ni Ana')]),
          ),
        ],
        child: const MaterialApp(home: StoreSearchScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(
      find.byKey(const Key('store-search-field')),
      text,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
  }

  testWidgets('a dish or souvenir name finds its store (B365-099)', (
    tester,
  ) async {
    final asked = <String>[];
    await open(
      tester,
      dishes: (q) async {
        asked.add(q);
        return {
          if ('chicken adobo'.contains(q)) 'f1': ['Chicken Adobo'],
          if ('keychain'.contains(q)) 'p1': ['Keychain'],
          'not-live': ['Chicken Adobo'],
        };
      },
    );
    await type(tester, 'Adobo');
    expect(find.text('Food Delivery (1)'), findsOneWidget);
    expect(find.text('Has Chicken Adobo'), findsOneWidget);
    expect(find.text('Tindahan ni Ana'), findsNothing);
    await type(tester, 'keychain');
    expect(find.text('Pasalubong (1)'), findsOneWidget);
    expect(find.text('Has Keychain'), findsOneWidget);
    expect(asked, ['adobo', 'keychain']);
  });

  testWidgets('Pasalubong that does not load is told, not hidden', (
    tester,
  ) async {
    var fail = true;
    await open(
      tester,
      dishes: (_) async => const {},
      pasalubong: () async => fail
          ? throw const NetworkFailure()
          : [_s('p1', 'pasalubong', 'Tindahan ni Ana')],
    );
    expect(find.text('Food Delivery (1)'), findsOneWidget);
    expect(find.text('Pasalubong stores did not load.'), findsOneWidget);
    fail = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Pasalubong (1)'), findsOneWidget);
    expect(find.text('Pasalubong stores did not load.'), findsNothing);
  });

  testWidgets('store names still work when the menu search fails', (
    tester,
  ) async {
    await open(tester, dishes: (_) async => throw const NetworkFailure());
    await type(tester, 'nena');
    expect(find.text('Kusina ni Nena'), findsOneWidget);
    expect(find.byKey(const Key('dish-search-problem')), findsOneWidget);
  });
}

class _Repo extends Fake implements StoreRepository {
  _Repo(this.dishes);
  final Future<Map<String, List<String>>> Function(String) dishes;
  @override
  Future<Map<String, List<String>>> findDishes(String query) => dishes(query);
}
