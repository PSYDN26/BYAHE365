import 'dart:async';

import 'dart:typed_data';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_profile/feature_profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class _Places implements PlaceRepository {
  @override
  Future<List<Place>> serviceCities() async => const [
    Place(code: '1705205000', name: 'City of Calapan', inService: true),
  ];

  @override
  Future<List<Place>> barangays(String cityCode) async => const [
    Place(code: '1705205001', name: 'Balingayan', inService: true),
    Place(code: '1705205002', name: 'Balite', inService: true),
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
  Future<void> update(String id, AddressDraft draft) async {}
}

class _Waiting implements KycRepository {
  KycStatus status = KycStatus.submitted;

  @override
  Future<List<KycDocument>> mine() async => [
    KycDocument(
      type: KycDocType.governmentId,
      status: status,
      createdAt: DateTime(2026),
    ),
  ];

  @override
  Future<String> submit(
    KycDocType type,
    Uint8List bytes, {
    required String mimeType,
  }) async => 'doc';

  @override
  Future<void> saveChecks(
    String docId,
    Map<String, Object?> hints, {
    String? idNumber,
  }) async {}
}

class _Kyc implements KycRepository {
  final List<KycDocType> sent = [];

  @override
  Future<List<KycDocument>> mine() async => [
    KycDocument(
      type: KycDocType.driversLicense,
      status: KycStatus.approved,
      createdAt: DateTime(2026),
    ),
    KycDocument(
      type: KycDocType.selfie,
      status: KycStatus.rejected,
      reviewNote: 'Face not clear',
      createdAt: DateTime(2026),
    ),
  ];

  final List<Map<String, Object?>> hints = [];
  final List<String?> numbers = [];

  @override
  Future<String> submit(
    KycDocType type,
    Uint8List bytes, {
    required String mimeType,
  }) async {
    sent.add(type);
    return 'doc-${sent.length}';
  }

  @override
  Future<void> saveChecks(
    String docId,
    Map<String, Object?> hints, {
    String? idNumber,
  }) async {
    this.hints.add(hints);
    numbers.add(idNumber);
  }
}

void main() {
  test('city code from barangay code', () {
    expect(cityCodeOf('1705205001'), '1705205000');
  });

  test('required documents per role', () {
    expect(
      KycDocType.requiredFor(AppRole.deliveryRider),
      contains(KycDocType.driversLicense),
    );
    expect(
      KycDocType.requiredFor(AppRole.merchant),
      contains(KycDocType.bir2303),
    );
    expect(KycDocType.requiredFor(AppRole.customer), [
      KycDocType.governmentId,
      KycDocType.selfie,
    ]);
    expect(
      KycDocType.requiredFor(AppRole.merchant),
      containsAll([KycDocType.governmentId, KycDocType.selfie]),
    );
    expect(
      KycDocType.requiredFor(AppRole.merchant),
      isNot(contains(KycDocType.storefrontPhoto)),
    );
  });

  testWidgets('add address form needs a map pin before saving', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    addTearDown(tester.view.reset);
    final addresses = _Addresses();
    final router = GoRouter(
      initialLocation: '/start',
      routes: [
        GoRoute(path: '/start', builder: (_, _) => const Text('START')),
        ...profileRoutes(),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          placeRepositoryProvider.overrideWithValue(_Places()),
          addressRepositoryProvider.overrideWithValue(addresses),
        ],
        child: MaterialApp.router(
          theme: buildByaheTheme(),
          routerConfig: router,
        ),
      ),
    );
    unawaited(router.push(ProfilePaths.newAddress));
    await tester.pumpAndSettle();

    await tester.tap(find.text('City / town'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('City of Calapan').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Barangay'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Balite').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'Rizal St. 12');
    await tester.tap(find.text('Save address'));
    await tester.pumpAndSettle();

    // Everything filled except the pin: nothing is saved yet.
    expect(addresses.saved, isEmpty);
    expect(find.text('Please pin the spot on the map.'), findsOneWidget);
    expect(find.text('Pin on map'), findsOneWidget);
  });

  testWidgets('documents page shows each status', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          kycRepositoryProvider.overrideWithValue(_Kyc()),
          authSessionProvider.overrideWithValue(
            const AsyncData(
              AuthSession(
                userId: 'u',
                role: AppRole.deliveryRider,
                status: AccountStatus.pendingReview,
              ),
            ),
          ),
        ],
        child: MaterialApp(theme: buildByaheTheme(), home: const KycScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Approved'), findsOneWidget);
    expect(find.text('Face not clear'), findsOneWidget);
    expect(find.text('Not sent yet'), findsNWidgets(3));
    expect(find.text('Replace'), findsOneWidget);
    // Sent and approved are counted apart (Dec 23: "0/4" beside four
    // "Waiting for review" lines read as nothing sent).
    expect(
      find.textContaining(
        RegExp('1 of 5 sent, 1 approved', caseSensitive: false),
      ),
      findsOneWidget,
    );
    expect(find.text('1/5 approved'), findsOneWidget);
  });

  testWidgets('documents page finishes an upload cut off by Android', (
    tester,
  ) async {
    final kyc = _Kyc();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          kycRepositoryProvider.overrideWithValue(kyc),
          authSessionProvider.overrideWithValue(
            const AsyncData(
              AuthSession(
                userId: 'u',
                role: AppRole.deliveryRider,
                status: AccountStatus.pendingReview,
              ),
            ),
          ),
        ],
        child: MaterialApp(
          theme: buildByaheTheme(),
          home: KycScreen(
            analyze: (type, bytes, {required accountName, today}) async =>
                const KycHints(
                  sharp: true,
                  name: NameMatch.match,
                  idNumber: 'N0123456789',
                ),
            recoverLost: () async => (
              type: KycDocType.driversLicense,
              photo: WebpPhoto(
                bytes: Uint8List(4),
                mimeType: 'image/webp',
                originalBytes: 4,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(kyc.sent, [KycDocType.driversLicense]);
    expect(find.textContaining('sent for review'), findsOneWidget);
    // The free checks follow the upload; the ID number goes only to the
    // duplicate check, never into the stored hints.
    expect(kyc.hints.single['sharp'], isTrue);
    expect(kyc.hints.single['name'], 'match');
    expect(kyc.hints.single.containsKey('idNumber'), isFalse);
    expect(kyc.hints.single.toString(), isNot(contains('N0123456789')));
    expect(kyc.numbers.single, 'N0123456789');
  });

  testWidgets('documents page shows an approval without a manual refresh', (
    tester,
  ) async {
    final kyc = _Waiting();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          kycRepositoryProvider.overrideWithValue(kyc),
          myCodEligibleProvider.overrideWith((_) async => false),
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
        child: MaterialApp(
          theme: buildByaheTheme(),
          home: KycScreen(recoverLost: () async => null),
        ),
      ),
    );
    await tester.pumpAndSettle();
    kyc.status = KycStatus.approved;
    await tester.pump(const Duration(seconds: 31));
    await tester.pump();
    await tester.pump();
    expect(find.text('Valid government ID approved.'), findsOneWidget);
  });

  testWidgets('customer documents page shows COD eligibility status', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          kycRepositoryProvider.overrideWithValue(_Kyc()),
          myCodEligibleProvider.overrideWith((_) async => false),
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
        child: MaterialApp(theme: buildByaheTheme(), home: const KycScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('COD not yet enabled'), findsOneWidget);
    expect(find.text('Valid government ID'), findsOneWidget);
    expect(find.text('Live selfie'), findsOneWidget);
  });

  testWidgets('customer sees the limits until staff check the ID', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          kycRepositoryProvider.overrideWithValue(_Kyc()),
          myCodEligibleProvider.overrideWith((_) async => true),
          myCodLimitsProvider.overrideWith(
            (_) async =>
                const CodLimits(maxOrderCentavos: 50000, maxOpenOrders: 1),
          ),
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
        child: MaterialApp(theme: buildByaheTheme(), home: const KycScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Cash on delivery enabled'), findsOneWidget);
    expect(find.textContaining('per order, 1 open order at a time'), findsOne);
  });

  testWidgets('saved addresses list shows default badge and landmark', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          myAddressesProvider.overrideWith(
            (_) async => const [
              SavedAddress(
                id: 'a1',
                label: AddressLabel.home,
                barangayCode: '1705205002',
                barangayName: 'Balite',
                cityName: 'City of Calapan',
                street: '12 Rizal St',
                landmark: 'Near blue gate',
                isDefault: true,
                lat: 13.41,
                lng: 121.18,
              ),
            ],
          ),
        ],
        child: MaterialApp(
          theme: buildByaheTheme(),
          home: const AddressListScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('DEFAULT'), findsOneWidget);
    expect(find.text('Near blue gate'), findsOneWidget);
    expect(find.text('Add address'), findsOneWidget);
  });
}
