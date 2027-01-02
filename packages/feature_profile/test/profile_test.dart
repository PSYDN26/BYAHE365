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

  @override
  Future<IdentityState> identity() async => IdentityState.todo;

  @override
  Future<String> checkFaces() async => 'none';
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

  @override
  Future<IdentityState> identity() async => IdentityState.todo;

  @override
  Future<String> checkFaces() async => 'none';
}

/// Selfie sent before; the ID comes now. The server decides [result].
class _Step1 implements KycRepository {
  _Step1(this.result);

  /// Null = the face check is down.
  final String? result;
  IdentityState state = IdentityState.todo;
  final List<String> calls = [];

  @override
  Future<List<KycDocument>> mine() async => [
    for (final t in [
      KycDocType.selfie,
      if (calls.contains('submit')) KycDocType.governmentId,
    ])
      KycDocument(
        type: t,
        status: calls.contains('reject')
            ? KycStatus.rejected
            : KycStatus.submitted,
        reviewNote: calls.contains('reject') ? 'Faces look different' : null,
        createdAt: DateTime(2026),
      ),
  ];

  @override
  Future<String> submit(
    KycDocType type,
    Uint8List bytes, {
    required String mimeType,
  }) async {
    calls.add('submit');
    state = IdentityState.checking;
    return 'id';
  }

  @override
  Future<void> saveChecks(
    String docId,
    Map<String, Object?> hints, {
    String? idNumber,
  }) async => calls.add('checks');

  @override
  Future<IdentityState> identity() async => state;

  @override
  Future<String> checkFaces() async {
    calls.add('faces');
    switch (result) {
      case 'pass':
        state = IdentityState.passed;
      case 'reject':
        calls.add('reject');
        state = IdentityState.todo;
      case _:
        throw const NetworkFailure();
    }
    return result!;
  }
}

class _Offline extends _Step1 {
  _Offline(super.result);
  bool online = false;
  final List<Uint8List> photos = [];

  @override
  Future<String> submit(
    KycDocType type,
    Uint8List bytes, {
    required String mimeType,
  }) {
    photos.add(bytes);
    if (!online) throw const NetworkFailure();
    return super.submit(type, bytes, mimeType: mimeType);
  }
}

Future<void> _openStep1(WidgetTester tester, _Step1 repo) async {
  tester.view.physicalSize = const Size(1080, 3600);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        kycRepositoryProvider.overrideWithValue(repo),
        authSessionProvider.overrideWithValue(
          const AsyncData(
            AuthSession(
              userId: 'u',
              role: AppRole.merchant,
              status: AccountStatus.pendingReview,
            ),
          ),
        ),
      ],
      child: MaterialApp(
        theme: buildByaheTheme(),
        home: KycScreen(
          analyze: (type, bytes, {required accountName, today}) async =>
              const KycHints(sharp: true),
          recoverLost: () async => (
            type: KycDocType.governmentId,
            photo: WebpPhoto(
              bytes: Uint8List(4),
              originalBytes: 4,
            ),
          ),
        ),
      ),
    ),
  );
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 100));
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
    tester.view.physicalSize = const Size(1080, 2800);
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
    // The ID is missing; two papers open only after step 1.
    expect(find.text('Not sent yet'), findsOneWidget);
    expect(find.text('Opens after step 1'), findsNWidgets(2));
    expect(find.text('Upload'), findsOneWidget);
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

  testWidgets('step 1: the faces are compared after the photo checks, then the '
      'papers open', (tester) async {
    final repo = _Step1('pass');
    await _openStep1(tester, repo);
    expect(repo.calls, ['submit', 'checks', 'faces']);
    expect(find.byKey(const Key('identity-passed')), findsOneWidget);
    expect(find.text('Checked'), findsNWidgets(2));
    expect(find.text('Replace'), findsNothing);
    expect(find.text('Opens after step 1'), findsNothing);
    expect(find.text('Upload'), findsNWidgets(3));
  });

  testWidgets('step 1: different faces ask for both again', (tester) async {
    await _openStep1(tester, _Step1('reject'));
    expect(find.byKey(const Key('identity-todo')), findsOneWidget);
    expect(find.text('Faces look different'), findsNWidgets(2));
    expect(find.text('Replace'), findsNWidgets(2));
    expect(find.text('Opens after step 1'), findsNWidgets(3));
  });

  testWidgets('step 1: a face check that is down says so and tries again', (
    tester,
  ) async {
    final repo = _Step1(null);
    await _openStep1(tester, repo);
    expect(find.textContaining('Our staff will check your'), findsOneWidget);
    await tester.tap(find.byKey(const Key('face-retry')));
    await tester.pump(const Duration(seconds: 1));
    expect(repo.calls.where((c) => c == 'faces'), hasLength(2));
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

  testWidgets('a photo that did not arrive is kept and sent again', (
    tester,
  ) async {
    final repo = _Offline('pass');
    await _openStep1(tester, repo);
    expect(find.byKey(const Key('unsent-government_id')), findsOneWidget);
    expect(repo.photos, hasLength(1));
    // Still no connection: the photo stays.
    final again = find.byKey(const Key('send-again-government_id'));
    await tester.tap(again);
    await tester.pumpAndSettle();
    expect(again, findsOneWidget);
    repo.online = true;
    await tester.tap(again);
    await tester.pumpAndSettle();
    expect(again, findsNothing);
    expect(repo.photos, hasLength(3));
    expect(identical(repo.photos.first, repo.photos.last), isTrue);
    expect(repo.calls, contains('faces'));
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
