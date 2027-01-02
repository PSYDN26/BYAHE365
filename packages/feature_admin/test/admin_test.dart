import 'dart:typed_data';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_maps/byahe_maps.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_admin/feature_admin.dart';
import 'package:feature_orders/feature_orders.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'bans_admin_test.dart' show FakeBans;

class _FakeAdminRepo implements AdminRepository {
  final fareSaves = <(FareRow, String)>[];
  AppFailure? fareError;

  @override
  Future<List<FareRow>> fares() async => [
    FareRow.fromRow(const {
      'service': 'food',
      'version': 1,
      'base_fee_centavos': 4900,
      'base_distance_m': 2000,
      'per_km_centavos': 1200,
      'size_addon_centavos': {'small': 0, 'medium': 0, 'large': 0},
      'rider_share_bp': 8000,
      'max_distance_m': 30000,
      'is_active': true,
    }),
  ];

  @override
  Future<int> setFare(FareRow f, {required String reason}) async {
    if (fareError case final e?) throw e;
    fareSaves.add((f, reason));
    return f.version;
  }

  final fixedSaves = <(FixedFees, String)>[];

  @override
  Future<FixedFees> fixedFees() async =>
      (booking: const Money(500), convenience: const Money(500));

  @override
  Future<void> setFixedFees(FixedFees f, {required String reason}) async =>
      fixedSaves.add((f, reason));

  final remits = <(String, int, String?)>[];
  final limits = <int>[];
  AppFailure? remitError;

  @override
  Future<List<RiderCashRow>> riderCash() async => const [
    RiderCashRow(
      riderId: 'r1',
      name: 'Ana Rider',
      publicId: 'BYAHE-R00001',
      owed: Money(520000),
      overLimit: true,
    ),
  ];

  final feesPaid = <(String, int)>[];

  @override
  Future<List<StoreFeesRow>> storeFees() async => const [
    StoreFeesRow(storeId: 's1', name: 'Pick Grill', owed: Money(3000)),
  ];

  @override
  Future<Money> recordStoreFees(
    String storeId,
    Money amount, {
    String? note,
  }) async {
    feesPaid.add((storeId, amount.centavos));
    return Money(3000 - amount.centavos);
  }

  @override
  Future<Money> riderCashLimit() async => const Money(500000);

  @override
  Future<void> setRiderCashLimit(Money limit) async =>
      limits.add(limit.centavos);

  @override
  Future<Money> recordRemittance(
    String riderId,
    Money amount, {
    String? note,
  }) async {
    if (remitError case final e?) throw e;
    remits.add((riderId, amount.centavos, note));
    return Money(520000 - amount.centavos);
  }

  final assigns = <(String, String, String)>[];
  AppFailure? assignError;
  List<RiderChoice> riders = const [
    RiderChoice(
      riderId: 'r1',
      name: 'Ana Rider',
      publicId: 'BYAHE-R00001',
      online: true,
      km: 1.2,
    ),
  ];

  @override
  Future<List<LateOrder>> lateOrders() async => const [
    LateOrder(
      orderId: 'o1',
      code: 'BY-000123',
      status: 'preparing',
      service: 'food',
      reason: 'No rider yet',
      minutes: 14,
    ),
    LateOrder(
      orderId: 'o2',
      code: 'BY-000124',
      status: 'picked_up',
      service: 'express',
      reason: 'Delivery taking long',
      minutes: 50,
      riderId: 'r9',
    ),
    LateOrder(
      orderId: 'o3',
      code: 'BY-000125',
      status: 'placed',
      service: 'food',
      reason: 'Store has not accepted',
      minutes: 12,
    ),
  ];

  @override
  Future<List<RiderChoice>> riderChoices(String orderId) async => riders;

  @override
  Future<void> assignRider(
    String orderId,
    String riderId, {
    required String reason,
  }) async {
    if (assignError case final e?) throw e;
    assigns.add((orderId, riderId, reason));
  }

  final savedAreas = <({String name, int points, int? id})>[];
  final qrReviews = <(String, bool, String?)>[];

  final moveReviews = <(String, bool, String?)>[];

  @override
  Future<List<StoreMoveRow>> storeMoves(StoreMoveStatus status) async => [
    if (status == StoreMoveStatus.pending)
      for (final (id, open) in [('m1', 0), ('m2', 2)])
        StoreMoveRow(
          id: id,
          storeName: 'Store $id',
          status: status,
          reason: 'Bigger place',
          from: (street: 'Rizal St.', place: 'Balite', lat: 13.41, lng: 121.18),
          to: (street: 'Mabini St.', place: 'Lalud', lat: 13.42, lng: 121.19),
          movedM: 1550,
          openOrders: open,
        ),
  ];

  @override
  Future<void> reviewStoreMove(
    String moveId, {
    required bool approve,
    String? note,
  }) async => moveReviews.add((moveId, approve, note));

  @override
  Future<List<DepositQr>> depositQrs(QrStatus status) async => [
    if (status == QrStatus.pending)
      const DepositQr(
        storeId: 's1',
        photoPath: 's1/qr-1.webp',
        accountName: 'Juan Dela Cruz',
        status: QrStatus.pending,
        storeName: 'Calapan Grill',
      ),
  ];

  @override
  Future<void> reviewDepositQr(
    String storeId, {
    required bool approve,
    String? note,
  }) async => qrReviews.add((storeId, approve, note));

  @override
  Future<String> depositQrUrl(String path) async =>
      'https://example.test/$path';
  final toggled = <(int, bool)>[];
  final rules = <(int, Set<String>, String?, String?)>[];
  final placeActions = <(String, String, String?, String?)>[];
  final resolved = <(String, String, String)>[];

  @override
  Future<List<PlaceSuggestionRow>> placeSuggestions(String status) async => [
    if (status == 'pending') ...[
      PlaceSuggestionRow(
        id: 'p1',
        name: 'Kape ni Juan',
        category: 'cafe',
        lat: 13.402,
        lng: 121.172,
        status: 'pending',
        createdAt: DateTime(2026, 12, 22),
        landmark: 'Beside the chapel',
        checks: const {
          'score': 50,
          'overture': {
            'id': 'ov1',
            'name': 'Kape ni Juan Coffee',
            'distance_m': 12,
          },
          'barangay': {'name': 'Lalud', 'distance_m': 300},
          'gps_distance_m': 40,
          'other_people': 0,
        },
      ),
      PlaceSuggestionRow(
        id: 'p2',
        name: 'Public Market',
        category: 'market',
        lat: 13.414,
        lng: 121.179,
        status: 'pending',
        createdAt: DateTime(2026, 12, 22),
        checks: const {
          'score': 20,
          'osm': {
            'id': 'n3',
            'name': 'Calapan Public Market',
            'distance_m': 30,
          },
        },
      ),
    ],
  ];

  @override
  Future<void> reviewPlaceSuggestion(
    String id,
    String action, {
    String? note,
    String? mergeInto,
  }) async => placeActions.add((id, action, note, mergeInto));

  @override
  Future<String> placePhotoUrl(String path) async =>
      'https://example.test/$path';

  @override
  Future<List<PlaceReportRow>> placeReports() async => const [
    PlaceReportRow(
      source: 'osm',
      placeId: 'n9',
      name: 'Old Bakery',
      reports: 3,
      reasons: ['closed'],
      hidden: false,
      lat: 13.41,
      lng: 121.18,
    ),
  ];

  @override
  Future<void> resolvePlaceReports(
    String source,
    String placeId,
    String action,
  ) async => resolved.add((source, placeId, action));
  final dispatch = <(bool, int, int)>[];

  @override
  Future<void> setServiceAreaRules(
    int id, {
    required Set<String> services,
    String? opensAt,
    String? closesAt,
  }) async => rules.add((id, services, opensAt, closesAt));

  @override
  Future<DispatchSettings> dispatchSettings() async =>
      const DispatchSettings(pauseWithoutRiders: true, riderJobRadiusM: 5000);

  @override
  Future<void> saveDispatchSettings({
    required bool pauseWithoutRiders,
    required int riderJobRadiusM,
    required int storeAnswerMinutes,
  }) async => dispatch.add((
    pauseWithoutRiders,
    riderJobRadiusM,
    storeAnswerMinutes,
  ));

  @override
  Future<List<ServiceAreaRow>> serviceAreas() async => const [
    ServiceAreaRow(
      id: 1,
      name: 'Oriental Mindoro',
      isActive: true,
      areaKm2: 4238.5,
      ridersOnline: 2,
      geojson: {
        'type': 'MultiPolygon',
        'coordinates': [
          [
            [
              [121.0, 13.3],
              [121.3, 13.3],
              [121.3, 13.5],
              [121.0, 13.5],
              [121.0, 13.3],
            ],
          ],
        ],
      },
    ),
    ServiceAreaRow(
      id: 2,
      name: 'Puerto Galera',
      isActive: false,
      areaKm2: 72.3,
      geojson: {},
    ),
  ];

  @override
  Future<int> saveServiceArea({
    required String name,
    required List<({double lat, double lng})> ring,
    int? id,
    bool active = true,
  }) async {
    savedAreas.add((name: name, points: ring.length, id: id));
    return id ?? 3;
  }

  @override
  Future<void> setServiceAreaActive(int id, {required bool active}) async {
    toggled.add((id, active));
  }

  @override
  Future<Map<String, int>> counts() async => const {
    'partners_pending': 3,
    'kyc_pending': 5,
    'stores_pending': 2,
    'store_moves_pending': 2,
    'reports_open': 1,
    'orders_active': 4,
    'orders_late': 2,
    'support_open': 6,
    'orders_today': 12,
    'delivered_today': 8,
  };

  @override
  Future<List<OpsAlert>> openAlerts() async => [
    OpsAlert(id: 1, kind: 'sms_credit_low', at: DateTime.now()),
  ];

  @override
  Future<void> resolveAlert(int id) async {}

  @override
  Future<List<PartnerRow>> partners({required AccountStatus status}) async => [
    PartnerRow(
      id: 'p1',
      publicId: 'BYAHE-R0001',
      role: AppRole.deliveryRider,
      status: status,
      name: 'Juan Rider',
      phone: '+639171234567',
      createdAt: DateTime.now().subtract(const Duration(hours: 2)),
    ),
  ];

  @override
  Future<List<KycRow>> kyc(String userId, AppRole role) async => const [
    KycRow(
      id: 'k1',
      type: 'government_id',
      status: 'approved',
      path: 'u/id.webp',
    ),
    KycRow(
      id: 'k2',
      type: 'selfie',
      status: 'submitted',
      path: 'u/selfie.webp',
    ),
  ];

  @override
  Future<List<PartnerRow>> findPeople(String text) async => [
    PartnerRow(
      id: 'u1',
      publicId: 'BYAHE-C0009',
      role: AppRole.customer,
      status: AccountStatus.active,
      name: 'Maria Santos',
      phone: '+639170001111',
      createdAt: DateTime(2026),
      roles: const {
        AppRole.customer: AccountStatus.active,
        AppRole.deliveryRider: AccountStatus.pendingReview,
      },
    ),
  ];

  @override
  Future<void> setStatus(
    String userId,
    AccountStatus status, {
    String? note,
    AppRole? role,
  }) async {}

  @override
  Future<void> setRole(String userId, AppRole role) async {}

  @override
  Future<List<Map<String, dynamic>>> stores(String status) async => [
    {
      'id': 's1',
      'name': 'Calapan Grill',
      'kind': 'restaurant',
      'status': status,
      'street': 'J.P. Rizal St',
      'phone': '+639179990000',
      'owner_status': 'pending_review',
    },
  ];

  @override
  Future<void> setStoreStatus(
    String id,
    String status, {
    String? note,
  }) async {}

  bool ordersEmpty = false;

  @override
  Future<List<Map<String, dynamic>>> orders({String? code}) async => [
    if (!ordersEmpty)
      {
        'id': 'o1',
        'code': 'BY-000123',
        'service': 'food',
        'status': 'preparing',
        'cash_due_centavos': 24500,
        'placed_at': DateTime.now().toIso8601String(),
      },
  ];

  @override
  Future<List<ReportRow>> reports({String status = 'open'}) async => [
    ReportRow(
      id: 7,
      orderId: 'o1',
      orderCode: 'BY-000123',
      reason: 'Asked to pay outside the app',
      status: status,
      createdAt: DateTime.now(),
    ),
  ];

  @override
  Future<void> closeReport(int id, String status) async {}

  @override
  Future<List<Map<String, dynamic>>> storeCategories() async => [
    {'id': 1, 'name': 'Rice Meals', 'sort': 0, 'is_active': true},
    {'id': 2, 'name': 'Kakanin', 'sort': 1, 'is_active': false},
  ];

  @override
  Future<void> saveStoreCategory({
    required String name,
    int? id,
    int sort = 0,
    bool active = true,
  }) async {}
}

class _FakeHomeRepo implements HomeRepository {
  @override
  Future<List<HomeBanner>> allBanners() async => const [
    HomeBanner(
      id: 'b1',
      title: 'Mindoro Pasalubong',
      subtitle: 'Fresh local treats',
      photoPath: 'home/b1.webp',
      photoUrl: 'https://example.test/b1.webp',
      isActive: true,
    ),
  ];

  @override
  Future<List<String>> featuredIds() async => const ['s1'];

  @override
  Future<HomeContent> load({double? lat, double? lng}) async =>
      const HomeContent(banners: [], featured: []);

  HomeSettings stored = const HomeSettings();
  final savedSettings = <HomeSettings>[];

  @override
  Future<HomeSettings> settings() async => stored;

  @override
  Future<void> saveSettings(HomeSettings s) async {
    savedSettings.add(s);
    stored = s;
  }

  @override
  Future<void> addBanner({
    required String title,
    required Uint8List photo,
    required String contentType,
    String? subtitle,
    String? storeId,
    ServiceKind? service,
    int sort = 0,
  }) async {}

  @override
  Future<void> deleteBanner(String id) async {}

  @override
  Future<void> saveFeatured(List<String> storeIds) async {}

  @override
  Future<void> setBannerActive(String id, {required bool active}) async {}
}

Widget _wrap(
  Widget child, {
  List<dynamic> extraOverrides = const [],
  _FakeAdminRepo? repo,
}) => ProviderScope(
  overrides: [
    adminRepositoryProvider.overrideWithValue(repo ?? _FakeAdminRepo()),
    banRepositoryProvider.overrideWithValue(FakeBans()),
    ...extraOverrides.cast(),
  ],
  child: MaterialApp(
    theme: buildByaheTheme(),
    home: Scaffold(body: child),
  ),
);

void main() {
  test('staff levels match core.staff_level()', () {
    expect(staffLevel(AppRole.customer), 0);
    expect(staffLevel(AppRole.merchant), 0);
    expect(staffLevel(AppRole.csr), 1);
    expect(staffLevel(AppRole.adminManager), 2);
    expect(staffLevel(AppRole.adminExecutive), 3);
    expect(staffLevel(AppRole.superAdmin), 4);
  });

  test('account status wire names', () {
    expect(AccountStatus.pendingReview.wire, 'pending_review');
    expect(AccountStatus.fromWire('suspended'), AccountStatus.suspended);
  });

  test('staff cannot give a customer pick-up to a rider', () {
    LateOrder late(String way) => LateOrder.fromRow({
      'order_id': 'o1',
      'code': 'BY-1',
      'status': 'ready',
      'service': 'food',
      'reason': 'x',
      'minutes': 61,
      'fulfilment': way,
    });
    expect(late('pickup').canAssign, isFalse);
    expect(late('delivery').canAssign, isTrue);
  });

  testWidgets('AdminDashboard renders alerts and overview counts', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_wrap(const AdminDashboard()));
    await tester.pumpAndSettle();

    expect(
      find.text('Semaphore credit is low. Please top up.'),
      findsOneWidget,
    );
    expect(find.text('Partners waiting'), findsOneWidget);
    expect(find.text('Delivered today'), findsOneWidget);
    expect(find.text('8'), findsOneWidget);
  });

  testWidgets('PartnersReview selects a partner and shows KYC documents', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_wrap(const PartnersReview()));
    await tester.pumpAndSettle();

    expect(find.text('Pick a partner'), findsOneWidget);
    await tester.tap(find.text('Juan Rider'));
    await tester.pumpAndSettle();

    expect(find.text('Valid government ID'), findsOneWidget);
    expect(find.text('Approved'), findsOneWidget);
    expect(find.text('Submitted'), findsOneWidget);
    expect(find.byKey(const Key('person-ban')), findsOneWidget);
  });

  testWidgets('StoresReview, ReportsReview, StoreCategoriesAdmin render', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_wrap(const StoresReview()));
    await tester.pumpAndSettle();
    expect(find.text('Calapan Grill'), findsOneWidget);
    expect(find.text('Make live'), findsOneWidget);
    // Store approval is separate from the owner's identity review.
    expect(find.byKey(const Key('store-owner-pending')), findsOneWidget);

    await tester.pumpWidget(_wrap(const ReportsReview()));
    await tester.pumpAndSettle();
    expect(find.text('Asked to pay outside the app'), findsOneWidget);
    expect(find.text('Read chat'), findsOneWidget);

    await tester.pumpWidget(_wrap(const StoreCategoriesAdmin()));
    await tester.pumpAndSettle();
    expect(find.text('Rice Meals'), findsOneWidget);
    expect(find.text('Hidden'), findsOneWidget);
  });

  testWidgets('StaffRoles finds a person and shows role dropdown', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_wrap(const StaffRoles()));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'BYAHE-C0009');
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();

    expect(find.text('Maria Santos'), findsOneWidget);
    // Every role of the number, not only its first one.
    expect(find.text('Customer · Active'), findsOneWidget);
    expect(find.text('Delivery rider · Not approved yet'), findsOneWidget);
    expect(find.text('Set role'), findsOneWidget);
  });

  testWidgets('HomeManager renders hero banners and featured stores', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    const store = Store(
      id: 's1',
      kind: StoreKind.restaurant,
      status: StoreStatus.live,
      name: 'Calapan Grill',
      street: 'J.P. Rizal St',
      lat: 13.41,
      lng: 121.18,
      acceptingOrders: true,
      prepMinutes: 20,
    );

    await tester.pumpWidget(
      _wrap(
        const HomeManager(),
        extraOverrides: [
          homeRepositoryProvider.overrideWithValue(_FakeHomeRepo()),
          liveStoresProvider(
            StoreKind.restaurant,
          ).overrideWith((_) async => const [store]),
          liveStoresProvider(
            StoreKind.pasalubong,
          ).overrideWith((_) async => const []),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Mindoro Pasalubong'), findsOneWidget);
    expect(find.text('Calapan Grill'), findsOneWidget);
    expect(find.text('#1'), findsOneWidget);
  });

  testWidgets('ServiceAreasAdmin lists areas and toggles one', (tester) async {
    tester.view.physicalSize = const Size(1280, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = _FakeAdminRepo();
    await tester.pumpWidget(_wrap(const ServiceAreasAdmin(), repo: repo));
    await tester.pump();
    await tester.pump();
    expect(find.text('Oriental Mindoro'), findsOneWidget);
    expect(find.textContaining('Off'), findsOneWidget);
    await tester.tap(find.byKey(const Key('area-active-2')));
    await tester.pump();
    expect(repo.toggled, [(2, true)]);
  });

  testWidgets('Area rules: Express off, evening hours, saved', (tester) async {
    tester.view.physicalSize = const Size(1280, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = _FakeAdminRepo();
    await tester.pumpWidget(_wrap(const ServiceAreasAdmin(), repo: repo));
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('2 riders online'), findsOneWidget);
    await tester.tap(find.byKey(const Key('area-edit-rules-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('rules-service-express')));
    await tester.tap(find.byKey(const Key('rules-all-day')));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('rules-opens')), '25:00');
    await tester.tap(find.byKey(const Key('rules-save')));
    await tester.pump();
    expect(repo.rules, isEmpty, reason: 'bad time is refused in the app');
    await tester.enterText(find.byKey(const Key('rules-opens')), '18:00');
    await tester.enterText(find.byKey(const Key('rules-closes')), '02:00');
    await tester.tap(find.byKey(const Key('rules-save')));
    await tester.pumpAndSettle();
    expect(repo.rules.single.$1, 1);
    expect(repo.rules.single.$2, {'food', 'pasalubong'});
    expect(repo.rules.single.$3, '18:00');
    expect(repo.rules.single.$4, '02:00');
  });

  testWidgets('Dispatch rules: turn off pause and save', (tester) async {
    tester.view.physicalSize = const Size(1280, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = _FakeAdminRepo();
    await tester.pumpWidget(_wrap(const ServiceAreasAdmin(), repo: repo));
    await tester.pump();
    await tester.pump();
    expect(find.text('Riders see jobs within 5 km of them'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('dispatch-pause')));
    await tester.tap(find.byKey(const Key('dispatch-pause')));
    await tester.pump();
    expect(
      find.text(
        'Decline an order when the store does not answer in 10 minutes',
      ),
      findsOneWidget,
    );
    await tester.ensureVisible(find.byKey(const Key('dispatch-answer')));
    await tester.tap(find.byKey(const Key('dispatch-answer')));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('dispatch-save')));
    await tester.tap(find.byKey(const Key('dispatch-save')));
    await tester.pump();
    expect(repo.dispatch.single.$1, isFalse);
    expect(repo.dispatch.single.$2, 5000);
    expect(repo.dispatch.single.$3, greaterThan(10));
  });

  testWidgets('Place suggestions: checks, Google Maps, approve, merge', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = _FakeAdminRepo();
    final opened = <Uri>[];
    await tester.pumpWidget(
      _wrap(PlaceReview(openLink: (u) async => opened.add(u)), repo: repo),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Score 50/100'), findsOneWidget);
    expect(
      find.textContaining('Overture Places has Kape ni Juan Coffee'),
      findsOneWidget,
    );
    expect(find.textContaining('near Lalud'), findsOneWidget);
    await tester.tap(find.byKey(const Key('place-maps-p1')));
    await tester.pump();
    expect(opened.single.host, 'www.google.com');
    expect(opened.single.queryParameters['query'], '13.402000,121.172000');
    await tester.tap(find.byKey(const Key('place-approve-p1')));
    await tester.pump();
    expect(repo.placeActions.first, ('p1', 'approve', null, null));
    await tester.tap(find.byKey(const Key('place-merge-p2')));
    await tester.pump();
    expect(repo.placeActions.last, ('p2', 'merge', null, 'osm:n3'));
  });

  testWidgets('Place reports: keep or hide', (tester) async {
    tester.view.physicalSize = const Size(1280, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = _FakeAdminRepo();
    await tester.pumpWidget(_wrap(const PlaceReview(), repo: repo));
    await tester.pump();
    await tester.tap(find.text('Reports').last);
    await tester.pump();
    await tester.pump();
    expect(find.text('Old Bakery'), findsOneWidget);
    expect(
      find.textContaining('Hidden from search until checked'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('report-hide-n9')));
    await tester.pump();
    expect(repo.resolved, [('osm', 'n9', 'hide')]);
  });

  testWidgets('ServiceAreaEditor needs 3 corners, then saves', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = _FakeAdminRepo();
    await tester.pumpWidget(_wrap(const ServiceAreaEditor(), repo: repo));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('area-name')), 'Naujan');
    final map = find.byType(ByaheMap);
    final c = tester.getCenter(map);
    await tester.tapAt(c);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tapAt(c + const Offset(80, 0));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('2 corners'), findsOneWidget);
    await tester.tapAt(c + const Offset(40, 70));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('3 corners'), findsOneWidget);
    await tester.tap(find.byKey(const Key('area-undo')));
    await tester.pump();
    expect(find.textContaining('2 corners'), findsOneWidget);
    await tester.tapAt(c + const Offset(40, 70));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const Key('area-save')));
    await tester.pump();
    expect(repo.savedAreas, hasLength(1));
    expect(repo.savedAreas.single.name, 'Naujan');
    expect(repo.savedAreas.single.points, 3);
  });

  testWidgets('Featured mode: switch to Automatic and save', (tester) async {
    tester.view.physicalSize = const Size(1280, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final home = _FakeHomeRepo();
    await tester.pumpWidget(
      _wrap(
        const FeaturedModeCard(),
        extraOverrides: [homeRepositoryProvider.overrideWithValue(home)],
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Manual'), findsOneWidget);
    expect(find.byKey(const Key('home-weight-Distance')), findsNothing);
    await tester.tap(find.text('Automatic'));
    await tester.pump();
    expect(find.byKey(const Key('home-weight-Distance')), findsOneWidget);
    await tester.tap(find.byKey(const Key('featured-save')));
    await tester.pump();
    await tester.pump();
    expect(home.savedSettings.single.automatic, isTrue);
    expect(home.savedSettings.single.wDistance, 25);
  });

  test('home settings need a weight above 0', () {
    const zero = HomeSettings(
      wOrders: 0,
      wRecommend: 0,
      wDistance: 0,
      wReviews: 0,
    );
    expect(zero.valid, isFalse);
    expect(const HomeSettings().valid, isTrue);
    expect(const HomeSettings(count: 6).valid, isFalse);
  });

  testWidgets('Deposit QR review approves a waiting QR', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = _FakeAdminRepo();
    await tester.pumpWidget(_wrap(const DepositQrReview(), repo: repo));
    await tester.pump();
    await tester.pump();
    expect(find.text('Calapan Grill'), findsOneWidget);
    expect(find.text('Account name: Juan Dela Cruz'), findsOneWidget);
    await tester.tap(find.byKey(const Key('qr-approve-s1')));
    await tester.pump();
    expect(repo.qrReviews, [('s1', true, null)]);
  });

  testWidgets('Stores → Moves approves a move, not one with open orders', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = _FakeAdminRepo();
    await tester.pumpWidget(_wrap(const StoresReview(), repo: repo));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.text('Moves'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Rizal St., Balite'), findsNWidgets(2));
    expect(find.text('Mabini St., Lalud'), findsNWidgets(2));
    expect(find.textContaining('moves 1.6 km'), findsNWidgets(2));
    expect(find.byKey(const Key('move-open-orders-m2')), findsOneWidget);
    await tester.tap(find.byKey(const Key('move-approve-m2')));
    await tester.pump();
    expect(repo.moveReviews, isEmpty);
    await tester.tap(find.byKey(const Key('move-approve-m1')));
    await tester.pump();
    expect(repo.moveReviews, [('m1', true, null)]);
  });

  test('fare preview matches core.compute_fee rounding', () {
    final f = FareRow.fromRow(const {
      'service': 'food',
      'version': 1,
      'base_fee_centavos': 4900,
      'base_distance_m': 2000,
      'per_km_centavos': 1200,
      'size_addon_centavos': {'small': 0, 'medium': 2000, 'large': 5000},
      'rider_share_bp': 8000,
      'max_distance_m': 30000,
      'is_active': true,
    });
    expect(f.feeFor(1500).centavos, 4900);
    // 5 km: 30 tenths x 1.20 = 36.00 -> 85.00
    expect(f.feeFor(5000).centavos, 8500);
    // 2.05 km: 1 started tenth = 1.20 -> 50.20 -> rounded up to 51
    expect(f.feeFor(2050).centavos, 5100);
    expect(f.feeFor(2000, size: 'large').centavos, 9900);
  });

  testWidgets('Fares: managers read only, executives change with a reason', (
    tester,
  ) async {
    final repo = _FakeAdminRepo();
    await tester.pumpWidget(
      _wrap(const FaresAdmin(canEdit: false), repo: repo),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('fare-food')), findsOneWidget);
    expect(find.textContaining('5 km ₱85'), findsOneWidget);
    expect(find.byKey(const Key('fare-edit-food')), findsNothing);
    expect(find.byKey(const Key('fixed-fees-edit')), findsNothing);
    expect(find.textContaining('hands in ₱10 per delivery'), findsOneWidget);

    await tester.pumpWidget(_wrap(const FaresAdmin(canEdit: true), repo: repo));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fare-edit-food')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('fare-base')), '59');
    await tester.pump();
    expect(find.textContaining('5 km ₱95'), findsOneWidget);
    await tester.tap(find.byKey(const Key('fare-save')));
    await tester.pumpAndSettle();
    expect(find.text('Write why the fare changes.'), findsOneWidget);
    expect(repo.fareSaves, isEmpty);
    await tester.enterText(find.byKey(const Key('fare-reason')), 'Fuel up');
    await tester.tap(find.byKey(const Key('fare-save')));
    await tester.pumpAndSettle();
    expect(repo.fareSaves.single.$1.baseFee.centavos, 5900);
    expect(repo.fareSaves.single.$2, 'Fuel up');
    expect(find.byKey(const Key('fare-save')), findsNothing);
  });

  testWidgets('Fares: executives change the two fixed fees', (tester) async {
    final repo = _FakeAdminRepo();
    await tester.pumpWidget(_wrap(const FaresAdmin(canEdit: true), repo: repo));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fixed-fees-edit')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('fixed-booking')), '7.50');
    await tester.tap(find.byKey(const Key('fixed-save')));
    await tester.pumpAndSettle();
    expect(find.text('Write why the fees change.'), findsOneWidget);
    expect(repo.fixedSaves, isEmpty);
    await tester.enterText(find.byKey(const Key('fixed-reason')), 'New price');
    await tester.tap(find.byKey(const Key('fixed-save')));
    await tester.pumpAndSettle();
    expect(repo.fixedSaves.single, (
      (booking: const Money(750), convenience: const Money(500)),
      'New price',
    ));
    expect(find.byKey(const Key('fixed-save')), findsNothing);
  });

  testWidgets('Fares: server refusal is shown in the dialog', (tester) async {
    final repo = _FakeAdminRepo()
      ..fareError = const RejectedFailure('A value is outside the safe range.');
    await tester.pumpWidget(_wrap(const FaresAdmin(canEdit: true), repo: repo));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fare-edit-food')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('fare-reason')), 'Testing');
    await tester.tap(find.byKey(const Key('fare-save')));
    await tester.pumpAndSettle();
    expect(find.text('A value is outside the safe range.'), findsOneWidget);
  });

  testWidgets('Late orders stand out; staff assign a rider with a reason', (
    tester,
  ) async {
    final repo = _FakeAdminRepo();
    await tester.pumpWidget(_wrap(const OrdersSupport(), repo: repo));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('late-panel')), findsOneWidget);
    expect(find.text('3 late orders'), findsOneWidget);
    expect(find.textContaining('No rider yet · 14 min'), findsOneWidget);
    // Picked up: the rider can no longer change.
    expect(find.byKey(const Key('late-assign-BY-000124')), findsNothing);
    // The store has not said yes: the server would refuse a rider.
    expect(find.byKey(const Key('late-assign-BY-000125')), findsNothing);
    expect(find.byKey(const Key('assign-rider-BY-000123')), findsOneWidget);

    await tester.tap(find.byKey(const Key('late-assign-BY-000123')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('assign-save')));
    await tester.pumpAndSettle();
    expect(find.text('Pick a rider.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('assign-BYAHE-R00001')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('assign-save')));
    await tester.pumpAndSettle();
    expect(find.text('Write why you are changing the rider.'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('assign-reason')),
      'No rider for 14 min',
    );
    await tester.tap(find.byKey(const Key('assign-save')));
    await tester.pumpAndSettle();
    expect(repo.assigns.single, ('o1', 'r1', 'No rider for 14 min'));
    expect(find.byKey(const Key('assign-save')), findsNothing);
  });

  testWidgets('The order list refreshes with the late panel', (tester) async {
    final repo = _FakeAdminRepo()..ordersEmpty = true;
    await tester.pumpWidget(_wrap(const OrdersSupport(), repo: repo));
    await tester.pumpAndSettle();
    expect(find.text('No active orders'), findsOneWidget);
    repo.ordersEmpty = false;
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();
    expect(find.text('No active orders'), findsNothing);
    expect(find.byKey(const Key('assign-rider-BY-000123')), findsOneWidget);
  });

  testWidgets('Assign rider: no free rider, and a server refusal', (
    tester,
  ) async {
    final repo = _FakeAdminRepo()..riders = const [];
    await tester.pumpWidget(
      _wrap(
        const AssignRiderDialog(orderId: 'o1', code: 'BY-1'),
        repo: repo,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('assign-empty')), findsOneWidget);

    final busy = _FakeAdminRepo()
      ..assignError = const RejectedFailure('That rider already has a job.');
    await tester.pumpWidget(
      _wrap(
        const AssignRiderDialog(orderId: 'o2', code: 'BY-2'),
        repo: busy,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('assign-BYAHE-R00001')));
    await tester.enterText(find.byKey(const Key('assign-reason')), 'Late');
    await tester.tap(find.byKey(const Key('assign-save')));
    await tester.pumpAndSettle();
    expect(find.text('That rider already has a job.'), findsOneWidget);
    expect(busy.assigns, isEmpty);
  });

  testWidgets('Rider cash: record cash handed in, with checks', (
    tester,
  ) async {
    final repo = _FakeAdminRepo();
    await tester.pumpWidget(
      _wrap(const RiderCashAdmin(canEditLimit: false), repo: repo),
    );
    await tester.pumpAndSettle();
    expect(find.text('Cash limit per rider: ₱5,000'), findsOneWidget);
    expect(find.text('At limit'), findsOneWidget);
    expect(find.byKey(const Key('cash-limit-edit')), findsNothing);

    await tester.tap(find.byKey(const Key('cash-record-BYAHE-R00001')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('remit-amount')), '6000');
    await tester.tap(find.byKey(const Key('remit-save')));
    await tester.pumpAndSettle();
    expect(find.textContaining('more than the rider owes'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('remit-amount')), '3000');
    await tester.enterText(find.byKey(const Key('remit-note')), 'OR 1001');
    await tester.tap(find.byKey(const Key('remit-save')));
    await tester.pumpAndSettle();
    expect(repo.remits.single, ('r1', 300000, 'OR 1001'));
    expect(find.byKey(const Key('remit-save')), findsNothing);
  });

  testWidgets('Store fees: record a payment, not more than owed', (
    tester,
  ) async {
    final repo = _FakeAdminRepo();
    await tester.pumpWidget(_wrap(const StoreFeesAdmin(), repo: repo));
    await tester.pumpAndSettle();
    expect(find.text(const Money(3000).format()), findsOneWidget);
    await tester.tap(find.byKey(const Key('fees-record-s1')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('remit-amount')), '31');
    await tester.tap(find.byKey(const Key('remit-save')));
    await tester.pumpAndSettle();
    expect(find.textContaining('more than the store owes'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('remit-amount')), '20');
    await tester.tap(find.byKey(const Key('remit-save')));
    await tester.pumpAndSettle();
    expect(repo.feesPaid.single, ('s1', 2000));
  });

  testWidgets('Rider cash: executives change the limit within range', (
    tester,
  ) async {
    final repo = _FakeAdminRepo();
    await tester.pumpWidget(
      _wrap(const RiderCashAdmin(canEditLimit: true), repo: repo),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('cash-limit-edit')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('cash-limit-value')), '100');
    await tester.tap(find.byKey(const Key('cash-limit-save')));
    await tester.pumpAndSettle();
    expect(find.text('Use ₱500 to ₱50,000.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('cash-limit-value')), '3000');
    await tester.tap(find.byKey(const Key('cash-limit-save')));
    await tester.pumpAndSettle();
    expect(repo.limits.single, 300000);
  });
}
