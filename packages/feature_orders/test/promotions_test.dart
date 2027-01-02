import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/feature_orders.dart';
import 'package:feature_orders/src/presentation/customer/promo_widgets.dart';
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

final DateTime _soon = DateTime.now().add(const Duration(days: 7));

Promotion _promo(String id, {PromoStatus status = PromoStatus.active}) =>
    Promotion(
      id: id,
      kind: PromoKind.voucher,
      title: 'Launch week',
      code: 'LAUNCH20',
      percent: 20,
      startsOn: DateTime.now().subtract(const Duration(days: 1)),
      endsOn: _soon,
      status: status,
      live: status == PromoStatus.active,
      itemIds: const ['Adobo'],
      usesPerCustomer: 1,
      claims: 3,
      uses: 1,
    );

class _Promos implements PromotionRepository {
  _Promos({this.list = const [], this.vouchers = const []});
  List<Promotion> list;
  List<MyVoucher> vouchers;
  final saved = <PromotionDraft>[];
  final statuses = <(String, PromoStatus)>[];
  final claims = <(String?, String?)>[];

  @override
  Future<List<Promotion>> mine() async => list;

  @override
  Future<Promotion> save(PromotionDraft draft) async {
    saved.add(draft);
    return _promo('new');
  }

  @override
  Future<Promotion> setStatus(String id, PromoStatus status) async {
    statuses.add((id, status));
    list = [_promo(id, status: status)];
    return list.first;
  }

  @override
  Future<List<StorePromo>> storePromos(String storeId) async => [
    StorePromo(
      id: 'a1',
      kind: PromoKind.auto,
      title: 'Opening sale',
      percent: 25,
      endsOn: _soon,
      itemIds: const ['Adobo'],
    ),
    StorePromo(
      id: 'v1',
      kind: PromoKind.voucher,
      title: 'Launch week',
      percent: 20,
      endsOn: _soon,
      itemIds: const ['Adobo'],
    ),
  ];

  @override
  Future<void> claim(String storeId, {String? code, String? voucherId}) async {
    claims.add((code, voucherId));
    if (code == 'NOPE') {
      throw const RejectedFailure(
        'That code does not work here.',
        code: 'voucher_not_found',
      );
    }
    vouchers = [
      ...vouchers,
      MyVoucher(
        id: 'v-${code ?? voucherId}',
        title: 'Launch week',
        percent: 20,
        endsOn: _soon,
        itemIds: const ['Adobo'],
        usable: true,
        usesLeft: 1,
      ),
    ];
  }

  @override
  Future<List<MyVoucher>> myVouchers(String storeId) async => vouchers;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Stores implements StoreRepository {
  @override
  Future<Menu> menu(String storeId) async => Menu(
    categories: const [MenuCategory(id: 'c1', name: 'Rice meals')],
    items: [
      for (final id in ['Adobo', 'Sinigang'])
        MenuItem(
          id: id,
          storeId: 's1',
          name: id,
          price: const Money.pesos(100),
          isAvailable: true,
          categoryId: 'c1',
        ),
    ],
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _pump(
  WidgetTester tester,
  Widget child,
  _Promos repo, {
  List<dynamic> more = const [],
}) async {
  tester.view
    ..physicalSize = const Size(1200, 1600)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        myStoreProvider.overrideWith((_) async => _store),
        promotionRepositoryProvider.overrideWithValue(repo),
        storeRepositoryProvider.overrideWithValue(_Stores()),
        ...more.cast(),
      ],
      child: MaterialApp(
        theme: buildByaheTheme(),
        home: Scaffold(body: child),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('sale price rounds the discount down like the server', () {
    expect(discounted(const Money(9999), 15).centavos, 8500);
    expect(discounted(const Money.pesos(100), 25), const Money.pesos(75));
  });

  test('the form checks the same rules as the server', () {
    final today = DateTime(2026, 12, 26);
    PromotionDraft d({
      String title = 'Sale',
      int percent = 10,
      Set<String> items = const {'a'},
      PromoKind kind = PromoKind.auto,
      String? code,
      DateTime? end,
    }) => PromotionDraft(
      kind: kind,
      title: title,
      percent: percent,
      startsOn: today,
      endsOn: end ?? today,
      itemIds: items,
      code: code,
    );
    expect(d().problem(), isNull);
    expect(d(percent: 91).problem(), contains('1% to 90%'));
    expect(d(percent: 0).problem(), contains('1% to 90%'));
    expect(d(items: {}).problem(), contains('at least one item'));
    expect(d(title: ' ').problem(), contains('name'));
    expect(
      d(end: today.subtract(const Duration(days: 1))).problem(),
      contains('before the start'),
    );
    expect(d(kind: PromoKind.voucher, code: 'AB').problem(), contains('code'));
    expect(d(kind: PromoKind.voucher, code: 'launch20').problem(), isNull);
    expect(
      d(kind: PromoKind.voucher, code: 'launch20').toJson()['code'],
      'LAUNCH20',
    );
  });

  testWidgets('empty list invites the merchant to add one', (tester) async {
    await _pump(tester, const MyPromotionsView(), _Promos());
    expect(find.text('No promotions yet'), findsOneWidget);
  });

  testWidgets('merchant adds a voucher with a code and items', (
    tester,
  ) async {
    final repo = _Promos();
    await _pump(tester, const MyPromotionsView(), repo);
    await tester.tap(find.byKey(const Key('promo-add')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('promo-save')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('promo-error')), findsOneWidget);
    expect(repo.saved, isEmpty);

    await tester.tap(find.byKey(const Key('promo-kind-voucher')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('promo-title')), 'Launch');
    await tester.enterText(find.byKey(const Key('promo-code')), 'launch20');
    await tester.enterText(find.byKey(const Key('promo-percent')), '20');
    await tester.scrollUntilVisible(
      find.byKey(const Key('promo-item-Adobo')),
      200,
      scrollable: find
          .descendant(
            of: find.byType(Dialog),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(find.byKey(const Key('promo-item-Adobo')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('promo-save')));
    await tester.tap(find.byKey(const Key('promo-save')));
    await tester.pumpAndSettle();

    expect(repo.saved, hasLength(1));
    final d = repo.saved.single;
    expect(d.kind, PromoKind.voucher);
    expect(d.toJson()['code'], 'LAUNCH20');
    expect(d.percent, 20);
    expect(d.itemIds, {'Adobo'});
    expect(find.byKey(const Key('promo-save')), findsNothing);
  });

  testWidgets('merchant pauses a live promotion', (tester) async {
    final repo = _Promos(list: [_promo('p1')]);
    await _pump(tester, const MyPromotionsView(), repo);
    expect(find.text('Live'), findsOneWidget);
    await tester.tap(find.byKey(const Key('promo-toggle-p1')));
    await tester.pumpAndSettle();
    expect(repo.statuses, [('p1', PromoStatus.paused)]);
    expect(find.text('Paused'), findsWidgets);
  });

  testWidgets('sale price shows the old price struck through', (
    tester,
  ) async {
    await _pump(
      tester,
      const PromoPrice(price: Money.pesos(100), percent: 25),
      _Promos(),
    );
    expect(find.text(const Money.pesos(75).format()), findsOneWidget);
    expect(find.text('-25%'), findsOneWidget);
    final old = tester.widget<Text>(
      find.text(const Money.pesos(100).format()),
    );
    expect(old.style?.decoration, TextDecoration.lineThrough);
  });

  testWidgets('store strip lists deals; signed-in customer claims one', (
    tester,
  ) async {
    final repo = _Promos();
    await _pump(
      tester,
      const StorePromosStrip(storeId: 's1'),
      repo,
      more: [
        authSessionProvider.overrideWithValue(
          const AsyncData(
            AuthSession(
              userId: 'c1',
              role: AppRole.customer,
              status: AccountStatus.active,
            ),
          ),
        ),
      ],
    );
    expect(find.text('25% off · Opening sale'), findsOneWidget);
    expect(find.textContaining('Already in the prices'), findsOneWidget);
    expect(find.byKey(const Key('claim-a1')), findsNothing);
    await tester.tap(find.byKey(const Key('claim-v1')));
    await tester.pumpAndSettle();
    expect(repo.claims, [(null, 'v1')]);
  });

  testWidgets('checkout picks a voucher, enters a code, shows refusals', (
    tester,
  ) async {
    final repo = _Promos(
      vouchers: [
        MyVoucher(
          id: 'used',
          title: 'Old',
          percent: 10,
          endsOn: _soon,
          itemIds: const ['Adobo'],
          usable: false,
          reason: 'voucher_used_up',
        ),
      ],
    );
    String? picked;
    await _pump(
      tester,
      StatefulBuilder(
        builder: (context, setState) => CheckoutVoucherPicker(
          storeId: 's1',
          selectedId: picked,
          onSelect: (id) => setState(() => picked = id),
          refusal: 'Spend at least ₱300.00 to use this voucher.',
        ),
      ),
      repo,
    );
    expect(find.text('Already used'), findsOneWidget);
    await tester.tap(find.byKey(const Key('voucher-used')));
    await tester.pump();
    expect(picked, isNull, reason: 'a used voucher cannot be picked');
    expect(find.byKey(const Key('voucher-refusal')), findsOneWidget);

    await tester.tap(find.byKey(const Key('checkout-enter-code')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('voucher-code-field')), 'NOPE');
    await tester.tap(find.byKey(const Key('voucher-code-claim')));
    await tester.pumpAndSettle();
    expect(find.text('That code does not work here.'), findsOneWidget);
    expect(picked, isNull);

    await tester.tap(find.byKey(const Key('checkout-enter-code')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('voucher-code-field')),
      'LAUNCH20',
    );
    await tester.tap(find.byKey(const Key('voucher-code-claim')));
    await tester.pumpAndSettle();
    expect(repo.claims.last, ('LAUNCH20', null));
    expect(picked, 'v-LAUNCH20', reason: 'a new claimed voucher is chosen');
  });

  testWidgets('checkout says when the voucher is used', (tester) async {
    await _pump(
      tester,
      CheckoutVoucherPicker(
        storeId: 's1',
        selectedId: null,
        onSelect: (_) {},
      ),
      _Promos(
        vouchers: [
          MyVoucher(
            id: 'v1',
            title: 'Launch',
            percent: 20,
            endsOn: _soon,
            itemIds: const ['Adobo'],
            usable: true,
          ),
        ],
      ),
    );
    expect(find.byKey(const Key('voucher-hint')), findsOneWidget);
    expect(find.byKey(const Key('voucher-applied')), findsNothing);
    await _pump(
      tester,
      CheckoutVoucherPicker(
        storeId: 's1',
        selectedId: 'v1',
        applied: true,
        onSelect: (_) {},
      ),
      _Promos(),
    );
    expect(find.byKey(const Key('voucher-applied')), findsOneWidget);
  });
}
