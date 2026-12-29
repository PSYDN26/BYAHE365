import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_maps/byahe_maps.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/feature_orders.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeRepo implements OrderRepository {
  final beats = <({double lat, double lng})>[];
  int offline = 0;
  bool online = false;
  AppFailure? failWith;
  AppFailure? checkFails;
  Stream<List<Order>> Function() mine = () => Stream.value(const []);

  @override
  Future<void> riderHeartbeat({
    required double lat,
    required double lng,
  }) async {
    if (failWith != null) throw failWith!;
    beats.add((lat: lat, lng: lng));
  }

  @override
  Future<void> riderGoOffline() async => offline++;

  @override
  Future<bool> riderIsOnline() async {
    if (checkFails != null) throw checkFails!;
    return online;
  }

  @override
  Stream<List<Order>> watchMine() => mine();

  @override
  Future<List<PoolJob>> riderPool() async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSource implements LocationSource {
  LocationResult result = const LocationFix(
    LatLng(13.4120, 121.1810),
    accuracyM: 8,
  );

  @override
  Future<LocationResult> current() async => result;

  @override
  Future<bool> openSettings(LocationProblemKind kind) async => true;
}

Order _order({required String customer, String? rider}) => Order.fromRow({
  'id': 'o1',
  'code': 'BY-1',
  'service': 'food',
  'status': 'ready',
  'customer_id': customer,
  'store_id': 's1',
  'rider_id': rider,
  'items_total_centavos': 10000,
  'delivery_fee_centavos': 4900,
  'rider_pay_centavos': 3900,
  'deposit_centavos': 0,
  'cash_due_centavos': 14900,
  'if_missing': 'remove',
  'pickup_text': 'Kusina',
  'dropoff_text': 'Home',
  'placed_at': '2026-12-28T07:30:00Z',
});

void main() {
  late _FakeRepo repo;
  late _FakeSource source;
  setUp(() {
    repo = _FakeRepo();
    source = _FakeSource();
  });

  /// The rider app: the status is watched at the root, the switch is on a tab.
  Widget app(
    Widget tab, {
    AccountStatus status = AccountStatus.active,
  }) => ProviderScope(
    retry: (_, _) => null,
    overrides: [
      orderRepositoryProvider.overrideWithValue(repo),
      riderLocationSourceProvider.overrideWithValue(source),
      riderCashProvider.overrideWith(
        (ref) => throw const NetworkFailure(),
      ),
      authSessionProvider.overrideWithValue(
        AsyncData(
          AuthSession(
            userId: 'r1',
            role: AppRole.deliveryRider,
            status: status,
          ),
        ),
      ),
    ],
    child: Consumer(
      builder: (context, ref, child) {
        ref.listen(riderOnlineProvider, (_, _) {});
        return child!;
      },
      child: HeaderStatusScope(
        status: const RiderStatusPill(),
        child: MaterialApp(home: Scaffold(body: tab)),
      ),
    ),
  );

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
  }

  Future<void> toggle(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('rider-online-switch')));
    await settle(tester);
  }

  testWidgets('goes online with the location and back offline', (tester) async {
    await tester.pumpWidget(app(const RiderOnlineSwitch()));
    await settle(tester);
    expect(find.text('You are offline'), findsOneWidget);
    await toggle(tester);
    expect(find.text('You are online'), findsOneWidget);
    expect(repo.beats.single.lat, 13.4120);
    await toggle(tester);
    expect(find.text('You are offline'), findsOneWidget);
    expect(repo.offline, 1);
    await tester.pump(const Duration(minutes: 3));
    expect(repo.beats, hasLength(1), reason: 'nothing sent while offline');
  });

  testWidgets('another tab: stays online and keeps sending the location', (
    tester,
  ) async {
    await tester.pumpWidget(app(const RiderOnlineSwitch()));
    await settle(tester);
    await toggle(tester);

    await tester.pumpWidget(app(const Text('Earnings')));
    await tester.pump(RiderOnline.every);
    expect(repo.beats, hasLength(2));

    await tester.pumpWidget(app(const RiderOnlineSwitch()));
    expect(
      find.text('You are online'),
      findsOneWidget,
      reason: 'online on the very first frame, no flash of offline',
    );
  });

  testWidgets('app restart: online again without a tap, never "offline"', (
    tester,
  ) async {
    repo.online = true;
    await tester.pumpWidget(app(const RiderOnlineSwitch()));
    expect(find.text('Checking your status…'), findsOneWidget);
    expect(find.text('You are offline'), findsNothing);
    await settle(tester);
    expect(find.text('You are online'), findsOneWidget);
    expect(repo.beats, hasLength(1));
  });

  testWidgets('app restart with no signal: asks again, then online', (
    tester,
  ) async {
    repo
      ..online = true
      ..checkFails = const NetworkFailure();
    await tester.pumpWidget(app(const RiderOnlineSwitch()));
    await settle(tester);
    expect(find.text('Checking your status…'), findsOneWidget);
    repo.checkFails = null;
    await tester.pump(RiderOnline.recheck);
    await settle(tester);
    expect(find.text('You are online'), findsOneWidget);
  });

  testWidgets('weak signal while online: stays online and says why', (
    tester,
  ) async {
    await tester.pumpWidget(app(const RiderOnlineSwitch()));
    await settle(tester);
    await toggle(tester);
    repo.failWith = const NetworkFailure();
    await tester.pump(RiderOnline.every);
    await settle(tester);
    expect(find.text('You are online'), findsOneWidget);
    expect(find.byKey(const Key('rider-online-problem')), findsOneWidget);
    repo.failWith = null;
    await tester.pump(RiderOnline.every);
    await settle(tester);
    expect(find.byKey(const Key('rider-online-problem')), findsNothing);
  });

  testWidgets('no location permission: stays offline and says why', (
    tester,
  ) async {
    source.result = const LocationProblem(LocationProblemKind.deniedForever);
    await tester.pumpWidget(app(const RiderOnlineSwitch()));
    await settle(tester);
    await toggle(tester);
    expect(find.text('You are offline'), findsOneWidget);
    expect(find.byKey(const Key('rider-online-problem')), findsOneWidget);
    expect(find.text('Open settings'), findsOneWidget);
    expect(repo.beats, isEmpty);
  });

  testWidgets('server refuses (not a rider): message shown', (tester) async {
    repo.failWith = const RejectedFailure(
      'Only active rider accounts can go online.',
    );
    await tester.pumpWidget(app(const RiderOnlineSwitch()));
    await settle(tester);
    await toggle(tester);
    expect(find.text('You are offline'), findsOneWidget);
    expect(
      find.text('Only active rider accounts can go online.'),
      findsOneWidget,
    );
  });

  testWidgets('location stops while the app is hidden, resumes on return', (
    tester,
  ) async {
    await tester.pumpWidget(app(const RiderOnlineSwitch()));
    await settle(tester);
    await toggle(tester);
    expect(repo.beats, hasLength(1));

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(minutes: 5));
    expect(repo.beats, hasLength(1), reason: 'nothing sent in background');

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.text('You are online'), findsOneWidget);
    await settle(tester);
    expect(repo.beats, hasLength(2), reason: 'one at once on return');
    await tester.pump(RiderOnline.every);
    await settle(tester);
    expect(repo.beats, hasLength(3), reason: 'timer running again');
  });

  testWidgets('Jobs tab: the taken job shows', (tester) async {
    repo.mine = () => Stream.value([_order(customer: 'c1', rider: 'r1')]);
    await tester.pumpWidget(app(const JobsView()));
    await settle(tester);
    expect(find.byKey(const Key('rider-active-job')), findsOneWidget);
    expect(find.byKey(const Key('rider-own-orders')), findsNothing);
  });

  testWidgets('Jobs tab: says why your own order is not a job', (tester) async {
    repo.mine = () => Stream.value([_order(customer: 'r1')]);
    await tester.pumpWidget(app(const JobsView()));
    await settle(tester);
    await tester.scrollUntilVisible(
      find.byKey(const Key('rider-own-orders')),
      200,
    );
    expect(find.byKey(const Key('rider-active-job')), findsNothing);
  });

  testWidgets('Jobs tab: orders that did not load are not "no active job"', (
    tester,
  ) async {
    repo.mine = () => Stream.error(const NetworkFailure());
    await tester.pumpWidget(app(const JobsView()));
    await settle(tester);
    expect(find.byKey(const Key('rider-orders-error')), findsOneWidget);
  });

  Finder inPill(String text) => find.descendant(
    of: find.byKey(const Key('rider-status-pill')),
    matching: find.text(text),
  );

  Widget shell() => MobileShell(
    items: const [PillNavItem(FA.wallet, 'Earnings')],
    index: 0,
    onSelect: (_) {},
    badge: 'RIDER',
    actions: [AvatarButton(name: 'Cardo E', onTap: () {})],
    child: const Text('Earnings page'),
  );

  testWidgets('header: status on a tab with no switch, a tap opens it', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(320, 640)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    repo.online = true;
    await tester.pumpWidget(app(shell()));
    expect(inPill('Checking'), findsOneWidget);
    await settle(tester);
    expect(inPill('Online'), findsOneWidget);

    await tester.tap(find.byKey(const Key('rider-status-pill')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(repo.offline, 0, reason: 'one tap never goes offline');
    await toggle(tester);
    expect(repo.offline, 1);
    expect(inPill('Offline'), findsOneWidget);
  });

  testWidgets('header: status on pages opened over the tabs', (tester) async {
    repo.online = true;
    for (final page in const [
      PageHead('Order', trailing: Tag('On the way')),
      NotificationsScreen(),
      ChatScreen(orderId: 'o1'),
    ]) {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(app(page));
      await settle(tester);
      expect(inPill('Online'), findsOneWidget, reason: '$page');
    }
  });

  testWidgets('header: no status before the rider is approved', (tester) async {
    await tester.pumpWidget(app(shell(), status: AccountStatus.pendingReview));
    await settle(tester);
    expect(find.byKey(const Key('rider-status-pill')), findsNothing);
  });
}
