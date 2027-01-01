import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/feature_orders.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class _Repo implements NotificationRepository {
  _Repo(this.items, {this.fail = false});
  final List<AppNotification> items;
  final bool fail;
  final marks = <int?>[];

  @override
  Future<List<AppNotification>> list() async {
    if (fail) throw const NetworkFailure();
    return items;
  }

  @override
  Future<int> unread() async => items.where((n) => n.unread).length;

  @override
  Future<void> markRead({int? upTo}) async => marks.add(upTo);
}

AppNotification _n(int id, {bool read = false, Map<String, String>? data}) =>
    AppNotification(
      id: id,
      title: 'Alert $id',
      body: 'Body $id',
      at: DateTime.now().subtract(Duration(minutes: id)),
      data: data ?? const {},
      readAt: read ? DateTime.now() : null,
    );

Widget _app(_Repo repo, {List<String>? opened}) {
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const NotificationsScreen()),
      GoRoute(
        path: '/orders/:id',
        builder: (_, s) {
          opened?.add(s.uri.path);
          return const Text('order page');
        },
      ),
    ],
  );
  return ProviderScope(
    overrides: [notificationRepositoryProvider.overrideWithValue(repo)],
    child: MaterialApp.router(
      theme: buildByaheTheme(),
      routerConfig: router,
    ),
  );
}

void main() {
  test('only the newest step of an order stays in the list', () {
    final list = latestAlerts([
      _n(5, data: {'collapse': 'order-A'}),
      _n(4, data: {'type': 'chat'}),
      _n(3, data: {'collapse': 'order-B'}),
      _n(2, data: {'collapse': 'order-A'}),
      _n(1, data: {'type': 'chat'}),
    ]);
    expect([for (final n in list) n.id], [5, 4, 3, 1]);
  });

  test('row parses data as strings', () {
    final n = AppNotification.fromRow(const {
      'id': 5,
      'title': 'T',
      'body': 'B',
      'data': {'type': 'chat', 'order_id': 'o1'},
      'created_at': '2026-12-25T01:00:00Z',
      'read_at': null,
    });
    expect(n.unread, isTrue);
    expect(n.isChat, isTrue);
    expect(n.orderId, 'o1');
  });

  testWidgets('shows alerts, marks unread ones, then marks them read', (
    tester,
  ) async {
    final repo = _Repo([_n(3), _n(2, read: true)]);
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();
    expect(find.text('Alert 3'), findsOneWidget);
    expect(
      find.byWidgetPredicate((w) => w is Icon && w.semanticLabel == 'Unread'),
      findsOneWidget,
    );
    expect(repo.marks, [3]);
  });

  testWidgets('tapping an order alert opens the order', (tester) async {
    final opened = <String>[];
    final repo = _Repo([
      _n(1, read: true, data: const {'order_id': 'o9'}),
    ]);
    await tester.pumpWidget(_app(repo, opened: opened));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('notification-1')));
    await tester.pumpAndSettle();
    expect(opened, ['/orders/o9']);
    expect(repo.marks, isEmpty, reason: 'nothing unread');
  });

  testWidgets('empty and error states', (tester) async {
    await tester.pumpWidget(_app(_Repo(const [])));
    await tester.pumpAndSettle();
    expect(find.text('No notifications'), findsOneWidget);
    await tester.pumpWidget(_app(_Repo(const [], fail: true)));
    await tester.pumpAndSettle();
    expect(find.text('No connection. Please try again.'), findsOneWidget);
  });
}
