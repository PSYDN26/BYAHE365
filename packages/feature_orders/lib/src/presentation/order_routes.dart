import 'package:feature_orders/src/data/support.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:feature_orders/src/presentation/calls_screen.dart';
import 'package:feature_orders/src/presentation/chat_screen.dart';
import 'package:feature_orders/src/presentation/customer/checkout_screen.dart';
import 'package:feature_orders/src/presentation/customer/express_screen.dart';
import 'package:feature_orders/src/presentation/customer/item_change.dart';
import 'package:feature_orders/src/presentation/customer/order_screen.dart';
import 'package:feature_orders/src/presentation/customer/store_list_screen.dart';
import 'package:feature_orders/src/presentation/customer/store_screen.dart';
import 'package:feature_orders/src/presentation/merchant/menu_editor_screen.dart';
import 'package:feature_orders/src/presentation/merchant/store_setup_screen.dart';
import 'package:feature_orders/src/presentation/notifications_screen.dart';
import 'package:feature_orders/src/presentation/support_screens.dart';
import 'package:go_router/go_router.dart';

abstract final class OrderPaths {
  static const food = '/stores/restaurant';
  static const pasalubong = '/stores/pasalubong';
  static const search = '/search';
  static String store(String id) => '/store/$id';
  static const checkout = '/checkout';
  static const express = '/express';
  static String order(String id) => '/orders/$id';
  static String chat(String id) => '/orders/$id/chat';
  static String changeItems(String id) => '/orders/$id/change';
  static const menuEditor = '/merchant/menu';
  static const storeSetup = '/merchant/store';
}

/// Customer routes (customer app).
List<RouteBase> customerOrderRoutes() => [
  GoRoute(
    path: '/stores/:kind',
    builder: (context, state) => StoreListScreen(
      kind: StoreKind.fromWire(state.pathParameters['kind']!),
    ),
  ),
  GoRoute(
    path: OrderPaths.search,
    builder: (context, state) =>
        StoreSearchScreen(initial: state.uri.queryParameters['q'] ?? ''),
  ),
  GoRoute(
    path: '/store/:id',
    builder: (context, state) =>
        StoreScreen(storeId: state.pathParameters['id']!),
  ),
  GoRoute(
    path: OrderPaths.checkout,
    builder: (context, state) => const CheckoutScreen(),
  ),
  GoRoute(
    path: OrderPaths.express,
    builder: (context, state) => const ExpressScreen(),
  ),
  GoRoute(
    path: SupportPaths.list,
    builder: (context, state) => const MyTicketsScreen(),
    routes: [
      GoRoute(
        path: ':ticket',
        builder: (context, state) =>
            TicketScreen(ticketId: state.pathParameters['ticket']!),
      ),
    ],
  ),
  ..._orderDetail(help: true),
];

/// Rider routes (Partner app).
List<RouteBase> riderOrderRoutes() => _orderDetail();

/// Merchant routes (Partners web).
List<RouteBase> merchantOrderRoutes() => [
  GoRoute(
    path: OrderPaths.menuEditor,
    builder: (context, state) => const MenuEditorScreen(),
  ),
  GoRoute(
    path: OrderPaths.storeSetup,
    builder: (context, state) => const StoreSetupScreen(),
  ),
  ..._orderDetail(),
];

List<RouteBase> _orderDetail({bool help = false}) => [
  GoRoute(
    path: '/calls/:id',
    builder: (context, state) => CallScreen(
      callId: state.pathParameters['id']!,
      incoming: state.uri.queryParameters['in'] == '1',
      answer: state.uri.queryParameters['answer'] == '1',
    ),
  ),
  GoRoute(
    path: NotificationPaths.list,
    builder: (context, state) => const NotificationsScreen(),
  ),
  GoRoute(
    path: '/orders/:id',
    builder: (context, state) =>
        OrderScreen(orderId: state.pathParameters['id']!),
    routes: [
      GoRoute(
        path: 'chat',
        builder: (context, state) =>
            ChatScreen(orderId: state.pathParameters['id']!),
      ),
      if (help)
        GoRoute(
          path: 'change',
          builder: (context, state) =>
              ItemChangeScreen(orderId: state.pathParameters['id']!),
        ),
      if (help)
        GoRoute(
          path: 'help',
          builder: (context, state) => NewTicketScreen(
            orderId: state.pathParameters['id'],
            topic: state.uri.queryParameters['topic'] == null
                ? null
                : SupportTopic.fromWire(state.uri.queryParameters['topic']),
          ),
        ),
    ],
  ),
];
