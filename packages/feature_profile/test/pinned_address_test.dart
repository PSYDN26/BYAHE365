import 'dart:async';

import 'package:byahe_maps/byahe_maps.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_profile/feature_profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

const _east = '1705205051';
const _antonio = '1705205049';
const _lalud = '1705205031';
const _spot = LatLng(13.4115, 121.1803);

PinAddress _at({
  String code = _east,
  String name = 'San Vicente East',
  String? street = 'J.P. Rizal Street',
  String? number,
  String? near,
  bool inService = true,
  Set<String>? barangays,
}) => PinAddress(
  barangayCode: code,
  barangay: name,
  cityCode: '1705205000',
  city: 'City of Calapan',
  inService: inService,
  barangays: barangays ?? {code},
  street: street,
  houseNumber: number,
  near: near,
);

class _Places implements PlaceRepository {
  @override
  Future<List<Place>> serviceCities() async => const [
    Place(code: '1705205000', name: 'City of Calapan', inService: true),
  ];

  @override
  Future<List<Place>> barangays(String cityCode) async => const [
    Place(code: _lalud, name: 'Lalud', inService: true),
    Place(code: _antonio, name: 'San Antonio', inService: true),
    Place(code: _east, name: 'San Vicente East', inService: true),
  ];
}

class _Addresses implements AddressRepository {
  final saved = <AddressDraft>[];
  @override
  Future<void> add(AddressDraft draft) async => saved.add(draft);
  @override
  Future<void> delete(String id) async {}
  @override
  Future<List<SavedAddress>> list() async => const [];
  @override
  Future<void> update(String id, AddressDraft draft) async => saved.add(draft);
}

class _Gps implements LocationSource {
  @override
  Future<LocationResult> current() async =>
      const LocationFix(LatLng(13.4200, 121.1900), accuracyM: 8);
  @override
  Future<bool> openSettings(LocationProblemKind kind) async => true;
}

/// The person said no to the location question.
class _NoGps implements LocationSource {
  @override
  Future<LocationResult> current() async =>
      const LocationProblem(LocationProblemKind.denied);
  @override
  Future<bool> openSettings(LocationProblemKind kind) async => true;
}

late _Addresses _saved;

/// Each way to set the pin, and the latitude it must end at.
final Map<String, (double, Future<void> Function(WidgetTester))> _ways = {
  'my current location': (
    13.4200,
    (tester) => tester.tap(find.byKey(const Key('pin-my-location'))),
  ),
  'landmark search': (
    13.4280,
    (tester) async {
      await tester.enterText(find.byKey(const Key('place-search')), 'port');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      await tester.tap(find.byKey(const Key('place-hit-w4')));
    },
  ),
  'moving the map by hand': (
    0,
    (tester) => tester.dragFrom(const Offset(180, 500), const Offset(0, 120)),
  ),
};

void main() {
  group('controller', () {
    test('the pin fills barangay, street and landmark', () async {
      final c = PinnedAddressController();
      addTearDown(c.dispose);
      await c.setPin(_spot, (_) async => _at(near: 'Test Bakery'));
      expect(c.cityCode, '1705205000');
      expect(c.barangayCode, _east);
      expect(c.street.text, 'J.P. Rizal Street');
      expect(c.landmark.text, 'Near Test Bakery');
      expect(c.problem, isNull);
    });

    test('moving the pin updates filled text, not typed text', () async {
      final c = PinnedAddressController();
      addTearDown(c.dispose);
      await c.setPin(_spot, (_) async => _at());
      await c.setPin(
        _spot,
        (_) async => _at(code: _antonio, name: 'San Antonio', street: 'Mabini'),
      );
      expect(c.barangayCode, _antonio);
      expect(c.street.text, 'Mabini');
      c.street.text = '14 Mabini St., blue gate';
      await c.setPin(_spot, (_) async => _at());
      expect(c.barangayCode, _east);
      expect(c.street.text, '14 Mabini St., blue gate');
      expect(c.found!.streetDiffers(c.street.text), isTrue);
    });

    test('a barangay that does not go with the pin blocks saving', () async {
      final c = PinnedAddressController();
      addTearDown(c.dispose);
      await c.setPin(_spot, (_) async => _at());
      c.chooseBarangay(_lalud);
      expect(await c.problemBeforeSave(), contains('San Vicente East'));
      c.useBarangayOfPin();
      expect(await c.problemBeforeSave(), isNull);
    });

    test('a neighbour within the margin is allowed and kept', () async {
      final c = PinnedAddressController();
      addTearDown(c.dispose);
      Future<PinAddress?> find(LatLng _) async =>
          _at(barangays: {_east, _antonio});
      await c.setPin(_spot, find);
      c.chooseBarangay(_antonio);
      expect(c.problem, isNull);
      await c.setPin(_spot, find);
      expect(c.barangayCode, _antonio);
    });

    test('sea, unserved town, offline and late answers', () async {
      final c = PinnedAddressController();
      addTearDown(c.dispose);
      await c.setPin(_spot, (_) async => null);
      expect(c.problem, contains('no barangay'));
      await c.setPin(
        _spot,
        (_) async => _at(code: '1705201001', name: 'Alag', inService: false),
      );
      expect(c.problem, contains('do not serve'));
      expect(c.barangayCode, isNull);
      await c.setPin(_spot, (_) async => throw Exception('offline'));
      expect(c.problem, isNull, reason: 'the server still checks');

      final slow = Completer<PinAddress?>();
      final first = c.setPin(_spot, (_) => slow.future);
      await c.setPin(_spot, (_) async => _at());
      slow.complete(_at(code: _lalud, name: 'Lalud'));
      await first;
      expect(c.barangayCode, _east, reason: 'the last pin wins');
    });

    test('opening a saved address only checks it', () async {
      final c = PinnedAddressController(
        street: '14 Mabini St.',
        barangayCode: _lalud,
        pin: _spot,
      );
      addTearDown(c.dispose);
      await c.check((_) async => _at());
      expect(c.street.text, '14 Mabini St.');
      expect(c.barangayCode, _lalud);
      expect(c.barangayDiffers, isTrue);
    });

    test('a saved street stays for a small move, not for a real one', () async {
      final c = PinnedAddressController(
        street: '12 Rizal St., blue gate',
        landmark: 'Beside the bakery',
        barangayCode: _east,
        pin: _spot,
      );
      addTearDown(c.dispose);
      await c.setPin(_spot, (_) async => _at());
      expect(c.street.text, '12 Rizal St., blue gate');
      expect(c.landmark.text, 'Beside the bakery');
      await c.setPin(
        _spot,
        (_) async => _at(code: _antonio, name: 'San Antonio', street: null),
      );
      expect(c.street.text, isEmpty, reason: 'the old street is elsewhere');
      expect(c.landmark.text, isEmpty);
    });
  });

  test('street hint accepts short forms of the same street', () {
    final a = _at();
    expect(a.streetDiffers('12 Rizal St.'), isFalse);
    expect(a.streetDiffers('Mabini Street'), isTrue);
    expect(a.streetDiffers(''), isFalse);
    expect(_at(street: null).streetDiffers('Mabini'), isFalse);
  });

  testWidgets('form: pin on the map, fields fill, wrong barangay refused', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 3200);
    addTearDown(tester.view.reset);
    final addresses = _Addresses();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          placeRepositoryProvider.overrideWithValue(_Places()),
          addressRepositoryProvider.overrideWithValue(addresses),
          serviceAreaProvider.overrideWith((ref) => null),
          placeSearchProvider.overrideWithValue((q, near) async => const []),
          pinAddressProvider.overrideWithValue((at) async => _at()),
          barangayCenterProvider.overrideWithValue((code) async => _spot),
        ],
        child: MaterialApp(
          theme: buildByaheTheme(),
          home: const AddressFormScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('pick-pin')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    // The map shows the address under the pin.
    expect(find.byKey(const Key('pin-address')), findsOneWidget);
    expect(find.text('J.P. Rizal Street'), findsOneWidget);
    expect(find.text('San Vicente East, City of Calapan'), findsOneWidget);
    await tester.tap(find.byKey(const Key('pin-use-spot')));
    await tester.pumpAndSettle();

    expect(find.text('San Vicente East'), findsOneWidget);
    expect(find.byKey(const Key('add-house-number')), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('address-street')),
      '12 J.P. Rizal Street',
    );
    await tester.pumpAndSettle();

    // Another barangay than the pin: told at once, and not saved.
    await tester.tap(find.text('San Vicente East'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lalud').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pin-mismatch')), findsOneWidget);
    await tester.tap(find.text('Save address'));
    await tester.pumpAndSettle();
    expect(addresses.saved, isEmpty);

    await tester.tap(find.byKey(const Key('use-pin-barangay')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pin-mismatch')), findsNothing);
  });

  for (final MapEntry(key: name, value: (lat, act)) in _ways.entries) {
    testWidgets('empty form with errors, then pin by $name: all filled', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 3200);
      addTearDown(tester.view.reset);
      final addresses = _Addresses();
      final asked = <LatLng>[];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            placeRepositoryProvider.overrideWithValue(_Places()),
            addressRepositoryProvider.overrideWithValue(addresses),
            myAddressesProvider.overrideWith((ref) async => const []),
            serviceAreaProvider.overrideWith((ref) => null),
            pinLocationSourceProvider.overrideWithValue(_Gps()),
            placeSearchProvider.overrideWithValue(
              (q, near) async => const [
                PlaceHit(
                  id: 'w4',
                  name: 'Calapan Port',
                  point: LatLng(13.4280, 121.1960),
                ),
              ],
            ),
            pinAddressProvider.overrideWithValue((at) async {
              asked.add(at);
              return _at(near: 'Test Bakery');
            }),
          ],
          child: MaterialApp(
            theme: buildByaheTheme(),
            home: const AddressFormScreen(),
          ),
        ),
      );
      await tester.pump();
      // As in Sherwin's screenshot: Save first, so every field is red.
      await tester.tap(find.text('Save address'));
      await tester.pumpAndSettle();
      expect(find.text('Choose your city or town.'), findsOneWidget);
      expect(find.text('Enter the house number and street.'), findsOneWidget);

      await tester.tap(find.byKey(const Key('pick-pin')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await act(tester);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('J.P. Rizal Street'), findsOneWidget);
      await tester.tap(find.byKey(const Key('pin-use-spot')));
      await tester.pumpAndSettle();

      if (lat > 0) {
        expect(asked.last.latitude, closeTo(lat, 0.0005));
      } else {
        expect(
          asked.last.latitude,
          isNot(closeTo(kCalapanCenter.latitude, 1e-5)),
        );
      }
      expect(find.text('City of Calapan'), findsOneWidget);
      expect(find.text('San Vicente East'), findsOneWidget);
      expect(find.text('J.P. Rizal Street'), findsOneWidget);
      expect(find.text('Near Test Bakery'), findsOneWidget);
      expect(find.text('Choose your city or town.'), findsNothing);
      expect(find.text('Choose your barangay.'), findsNothing);
      expect(find.text('Enter the house number and street.'), findsNothing);
    });
  }

  // B365-101: no phone location anywhere in these flows.
  Future<List<(String, String?, String?)>> openFind(
    WidgetTester tester,
    Future<List<PlaceHit>> Function() answer, {
    bool fill = true,
  }) async {
    tester.view.physicalSize = const Size(1080, 3600);
    addTearDown(tester.view.reset);
    final asked = <(String, String?, String?)>[];
    final router = GoRouter(
      initialLocation: '/new',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Text('START'),
          routes: [
            GoRoute(path: 'new', builder: (_, _) => const AddressFormScreen()),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          placeRepositoryProvider.overrideWithValue(_Places()),
          addressRepositoryProvider.overrideWithValue(_saved = _Addresses()),
          myAddressesProvider.overrideWith((ref) async => const []),
          serviceAreaProvider.overrideWith((ref) => null),
          pinLocationSourceProvider.overrideWithValue(_NoGps()),
          barangayCenterProvider.overrideWithValue((code) async => _spot),
          addressFinderProvider.overrideWithValue((
            text, {
            barangayCode,
            landmark,
            near,
          }) {
            asked.add((text, barangayCode, landmark));
            return answer();
          }),
          pinAddressProvider.overrideWithValue((at) async => _at()),
        ],
        child: MaterialApp.router(
          theme: buildByaheTheme(),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    if (fill) {
      await tester.tap(find.text('City / town'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('City of Calapan').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Barangay'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('San Vicente East').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('address-street')),
        '45 Rizal St.',
      );
    }
    await tester.tap(find.byKey(const Key('find-address')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    return asked;
  }

  const rizal = PlaceHit(
    id: 'w1',
    name: 'J.P. Rizal Street',
    point: LatLng(13.4120, 121.1806),
    source: 'street',
  );

  testWidgets('typed address: pick one, confirm the pin, save', (tester) async {
    final asked = await openFind(
      tester,
      () async => const [
        rizal,
        PlaceHit(id: 'n9', name: 'Test Bakery', point: _spot),
      ],
    );
    expect(asked, [('45 Rizal St.', _east, null)]);
    await tester.tap(find.byKey(const Key('address-choice-w1')));
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    expect(find.textContaining('The pin is on J.P. Rizal'), findsOneWidget);
    await tester.tap(find.byKey(const Key('pin-use-spot')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('find-address')), findsNothing);
    await tester.tap(find.text('Save address'));
    await tester.pumpAndSettle();
    expect(find.text('START'), findsOneWidget);
    final saved = _saved.saved.single;
    expect(saved.street, '45 Rizal St.', reason: 'typed text stays');
    expect(saved.barangayCode, _east);
    expect(saved.lat, closeTo(13.4120, 1e-4));
  });

  testWidgets('one match opens the map; leaving the map sets no pin', (
    tester,
  ) async {
    await openFind(tester, () async => const [rizal]);
    expect(find.byKey(const Key('pin-use-spot')), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Required'), findsOneWidget);
  });

  testWidgets('no match opens the map at the barangay and says so', (
    tester,
  ) async {
    await openFind(tester, () async => const []);
    expect(find.textContaining('could not find this address'), findsOneWidget);
    await tester.tap(find.byKey(const Key('pin-my-location')));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const Key('pin-location-problem')), findsOneWidget);
    expect(find.byKey(const Key('pin-use-spot')), findsOneWidget);
  });

  testWidgets('offline: a message, and no map', (
    tester,
  ) async {
    await openFind(tester, () async => throw Exception('offline'));
    expect(find.textContaining('could not search now'), findsOneWidget);
    expect(find.byKey(const Key('pin-use-spot')), findsNothing);
  });

  testWidgets('nothing typed: says what to fill first', (tester) async {
    final asked = await openFind(tester, () async => const [], fill: false);
    expect(asked, isEmpty);
    expect(find.byKey(const Key('find-address-problem')), findsOneWidget);
  });
}
