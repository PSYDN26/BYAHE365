import 'dart:typed_data';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_admin/feature_admin.dart';
import 'package:feature_orders/feature_orders.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeAdminRepo implements AdminRepository {
  @override
  Future<Map<String, int>> counts() async => const {
    'partners_pending': 3,
    'kyc_pending': 5,
    'stores_pending': 2,
    'reports_open': 1,
    'orders_active': 4,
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
  Future<List<KycRow>> kyc(String userId) async => const [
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
    ),
  ];

  @override
  Future<void> setStatus(
    String userId,
    AccountStatus status, {
    String? note,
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
    },
  ];

  @override
  Future<void> setStoreStatus(
    String id,
    String status, {
    String? note,
  }) async {}

  @override
  Future<List<Map<String, dynamic>>> orders({String? code}) async => [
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
  Future<HomeContent> load() async =>
      const HomeContent(banners: [], featured: []);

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

Widget _wrap(Widget child, {List<dynamic> extraOverrides = const []}) =>
    ProviderScope(
      overrides: [
        adminRepositoryProvider.overrideWithValue(_FakeAdminRepo()),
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
    expect(find.text('Suspend account'), findsOneWidget);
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
    expect(find.text('Customer'), findsWidgets);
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
}
