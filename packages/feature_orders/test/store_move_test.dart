import 'package:byahe_maps/byahe_maps.dart';
import 'package:feature_orders/feature_orders.dart';
import 'package:feature_profile/feature_profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _balite = PinAddress(
  barangayCode: '1705205002',
  barangay: 'Balite',
  cityCode: '1705205000',
  city: 'Calapan',
  inService: true,
  barangays: {'1705205002'},
);

class _FakeStores implements StoreRepository {
  StoreMove? move;
  final sent = <(String, String, double, String?)>[];
  final cancelled = <String>[];
  PinAddress pinAt = _balite;

  Future<PinAddress?> addressAt(LatLng at) async => pinAt;

  @override
  Future<StoreAddress> storeAddress(String storeId) async => StoreAddress(
    now: (street: 'Rizal St.', place: 'Balite, Calapan', lat: 13.4, lng: 121.2),
    barangayCode: '1705205002',
    cityCode: '1705205000',
    move: move,
  );

  @override
  Future<bool> requestStoreMove(
    String storeId, {
    required String barangayCode,
    required String street,
    required double lat,
    required double lng,
    String? reason,
  }) async {
    sent.add((barangayCode, street, lat, reason));
    move = StoreMove(
      id: 'm1',
      status: StoreMoveStatus.pending,
      to: (street: street, place: 'Balite, Calapan', lat: lat, lng: lng),
      reason: reason ?? '',
    );
    return reason != null;
  }

  @override
  Future<void> cancelStoreMove(String moveId) async {
    cancelled.add(moveId);
    move = null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Store _store(StoreStatus status) => Store(
  id: 's1',
  kind: StoreKind.restaurant,
  status: status,
  name: 'Calapan Grill',
  street: 'Rizal St.',
  lat: 13.4,
  lng: 121.2,
  acceptingOrders: true,
  prepMinutes: 20,
);

Future<void> _pump(WidgetTester tester, _FakeStores repo, Store store) async {
  tester.view.physicalSize = const Size(900, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        storeRepositoryProvider.overrideWithValue(repo),
        myStoreProvider.overrideWith((ref) async => store),
        serviceCitiesProvider.overrideWith(
          (ref) async => const [
            Place(code: '1705205000', name: 'Calapan', inService: true),
          ],
        ),
        pinAddressProvider.overrideWithValue(repo.addressAt),
        barangaysProvider.overrideWith(
          (ref, city) async => const [
            Place(code: '1705205002', name: 'Balite', inService: true),
          ],
        ),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: StoreAddressSection(store: store)),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a live store asks to move, waits, and can take it back', (
    tester,
  ) async {
    final repo = _FakeStores();
    await _pump(tester, repo, _store(StoreStatus.live));
    expect(find.text('Balite, Calapan'), findsOneWidget);
    await tester.tap(find.text('Move my store'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('address-street')),
      'Mabini St.',
    );
    await tester.tap(find.byKey(const Key('store-move-send')));
    await tester.pumpAndSettle();
    expect(find.text('Please write the reason.'), findsOneWidget);
    expect(repo.sent, isEmpty);
    await tester.enterText(
      find.byKey(const Key('store-move-reason')),
      'Bigger place',
    );
    await tester.tap(find.byKey(const Key('store-move-send')));
    await tester.pumpAndSettle();
    expect(repo.sent, [('1705205002', 'Mabini St.', 13.4, 'Bigger place')]);
    // The old address stays on top of the waiting request.
    expect(find.text('Rizal St.'), findsOneWidget);
    expect(find.byKey(const Key('store-move-waiting')), findsOneWidget);
    expect(find.byKey(const Key('store-move-open')), findsNothing);
    await tester.tap(find.byKey(const Key('store-move-cancel')));
    await tester.pumpAndSettle();
    expect(repo.cancelled, ['m1']);
    expect(find.byKey(const Key('store-move-open')), findsOneWidget);
  });

  testWidgets('a store that was never live changes its address without a '
      'reason', (tester) async {
    final repo = _FakeStores();
    await _pump(tester, repo, _store(StoreStatus.pendingReview));
    await tester.tap(find.text('Change address'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('store-move-reason')), findsNothing);
    await tester.tap(find.text('Save address'));
    await tester.pumpAndSettle();
    expect(repo.sent.single.$4, isNull);
  });

  testWidgets('a pin in another barangay than the address is not sent', (
    tester,
  ) async {
    final repo = _FakeStores()
      ..pinAt = const PinAddress(
        barangayCode: '1705205031',
        barangay: 'Lalud',
        cityCode: '1705205000',
        city: 'Calapan',
        inService: true,
        barangays: {'1705205031'},
      );
    await _pump(tester, repo, _store(StoreStatus.pendingReview));
    await tester.tap(find.text('Change address'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pin-mismatch')), findsOneWidget);
    await tester.tap(find.byKey(const Key('store-move-send')));
    await tester.pumpAndSettle();
    expect(repo.sent, isEmpty);
  });

  testWidgets('a rejected move shows the reason and can be sent again', (
    tester,
  ) async {
    final repo = _FakeStores()
      ..move = const StoreMove(
        id: 'm0',
        status: StoreMoveStatus.rejected,
        to: (street: 'Mabini St.', place: 'Balite', lat: 13.4, lng: 121.2),
        reason: 'Bigger place',
        reviewNote: 'Pin is on the road',
      );
    await _pump(tester, repo, _store(StoreStatus.live));
    expect(find.textContaining('Pin is on the road'), findsOneWidget);
    expect(find.byKey(const Key('store-move-open')), findsOneWidget);
  });
}
