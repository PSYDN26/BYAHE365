import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_maps/byahe_maps.dart';
import 'package:feature_orders/src/data/supabase_order_repository.dart';
import 'package:feature_orders/src/data/supabase_store_repository.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:feature_orders/src/domain/repositories.dart';
import 'package:feature_orders/src/domain/store_move.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final storeRepositoryProvider = Provider<StoreRepository>(
  (ref) => SupabaseStoreRepository(ref.watch(supabaseClientProvider)),
);
final orderRepositoryProvider = Provider<OrderRepository>(
  (ref) => SupabaseOrderRepository(ref.watch(supabaseClientProvider)),
);

// ignore: specify_nonobvious_property_types, Riverpod 3 has no public family type name.
final liveStoresProvider = FutureProvider.family<List<Store>, StoreKind>(
  (ref, kind) => ref.watch(storeRepositoryProvider).liveStores(kind),
);
// ignore: specify_nonobvious_property_types, Riverpod 3 has no public family type name.
final storeProvider = FutureProvider.family<Store, String>(
  (ref, id) => ref.watch(storeRepositoryProvider).store(id),
);
// ignore: specify_nonobvious_property_types, Riverpod 3 has no public family type name.
final menuProvider = FutureProvider.family<Menu, String>(
  (ref, storeId) => ref.watch(storeRepositoryProvider).menu(storeId),
);

/// Loads again when another person signs in, so one account never works with
/// the store of the account before it in the same browser.
final myStoreProvider = FutureProvider<Store?>((ref) {
  ref.watch(authSessionProvider.select((s) => s.value?.userId));
  return ref.watch(storeRepositoryProvider).myStore();
});

/// The signed-in merchant's store id while the store is live, else null.
/// An old value kept while another account loads (or fails to) does not count.
final myLiveStoreIdProvider = Provider<String?>((ref) {
  final s = ref.watch(myStoreProvider);
  if (s.isReloading || s.hasError) return null;
  final store = s.value;
  return store?.status == StoreStatus.live ? store!.id : null;
});
// ignore: specify_nonobvious_property_types, Riverpod 3 has no public family type name.
final storeHoursProvider = FutureProvider.family<List<StoreHours>, String>(
  (ref, storeId) => ref.watch(storeRepositoryProvider).hours(storeId),
);

/// Loads again when another person signs in: the root of the rider app watches
/// this before sign-in.
final myOrdersProvider = StreamProvider<List<Order>>((ref) {
  ref.watch(authSessionProvider.select((s) => s.value?.userId));
  return ref.watch(orderRepositoryProvider).watchMine();
});
// ignore: specify_nonobvious_property_types, Riverpod 3 has no public family type name.
final orderProvider = StreamProvider.family<Order, String>(
  (ref, id) => ref.watch(orderRepositoryProvider).watch(id),
);
// ignore: specify_nonobvious_property_types, Riverpod 3 has no public family type name.
final storeOrdersProvider = StreamProvider.family<List<Order>, String>(
  (ref, storeId) => ref.watch(orderRepositoryProvider).watchStore(storeId),
);

/// Periods on the merchant History page.
enum HistoryRange {
  today('Today'),
  week('Last 7 days'),
  month('Last 30 days');

  const HistoryRange(this.label);
  final String label;

  /// Local midnight based, so "Today" matches the merchant's day.
  ({DateTime from, DateTime to}) span(DateTime now) {
    final start = DateTime(now.year, now.month, now.day);
    final to = start.add(const Duration(days: 1));
    return switch (this) {
      HistoryRange.today => (from: start, to: to),
      HistoryRange.week => (
        from: start.subtract(const Duration(days: 6)),
        to: to,
      ),
      HistoryRange.month => (
        from: start.subtract(const Duration(days: 29)),
        to: to,
      ),
    };
  }
}

// ignore: specify_nonobvious_property_types, Riverpod 3 has no public family type name.
final storeHistoryProvider = FutureProvider.autoDispose
    .family<List<Order>, ({String storeId, HistoryRange range})>((ref, k) {
      final s = k.range.span(DateTime.now());
      return ref
          .watch(orderRepositoryProvider)
          .storeHistory(k.storeId, from: s.from, to: s.to);
    });

final riderPoolProvider = FutureProvider<List<PoolJob>>(
  (ref) => ref.watch(orderRepositoryProvider).riderPool(),
);

/// The free job a rider opened from an alert. The Jobs tab shows it on top, or
/// says that it is gone.
class WantedJob extends Notifier<String?> {
  @override
  String? build() => null;

  /// Opening the same alert again must still go to the Jobs tab.
  @override
  bool updateShouldNotify(String? previous, String? next) => true;

  void open(String? orderId) {
    state = orderId;
    ref.invalidate(riderPoolProvider);
  }

  void clear() => state = null;
}

final wantedJobProvider = NotifierProvider<WantedJob, String?>(WantedJob.new);

/// One cart line. Prices shown here are a preview; the server prices the
/// order from the menu.
class CartLine {
  const CartLine(this.item, this.qty);
  final MenuItem item;
  final int qty;
  Money get total => item.price * qty;
}

/// One cart for one store at a time (switching store asks to clear it).
class Cart {
  const Cart({this.store, this.lines = const []});

  final Store? store;
  final List<CartLine> lines;

  bool get isEmpty => lines.isEmpty;
  int get count => lines.fold(0, (n, l) => n + l.qty);
  Money get itemsTotal => lines.fold(Money.zero, (m, l) => m + l.total);
  int qtyOf(String itemId) =>
      lines.where((l) => l.item.id == itemId).fold(0, (n, l) => n + l.qty);
}

class CartNotifier extends Notifier<Cart> {
  static const maxQty = 50;

  @override
  Cart build() => const Cart();

  /// Returns false if the cart holds items from another store.
  bool add(Store store, MenuItem item) {
    final current = state;
    if (current.store != null && current.store!.id != store.id) return false;
    final lines = [...current.lines];
    final i = lines.indexWhere((l) => l.item.id == item.id);
    if (i == -1) {
      lines.add(CartLine(item, 1));
    } else if (lines[i].qty < maxQty) {
      lines[i] = CartLine(item, lines[i].qty + 1);
    }
    state = Cart(store: store, lines: lines);
    return true;
  }

  void remove(String itemId) {
    final lines = <CartLine>[];
    for (final l in state.lines) {
      if (l.item.id != itemId) {
        lines.add(l);
      } else if (l.qty > 1) {
        lines.add(CartLine(l.item, l.qty - 1));
      }
    }
    state = lines.isEmpty
        ? const Cart()
        : Cart(store: state.store, lines: lines);
  }

  void clear() => state = const Cart();

  void startWith(Store store, MenuItem item) {
    state = Cart(store: store, lines: [CartLine(item, 1)]);
  }
}

final cartProvider = NotifierProvider<CartNotifier, Cart>(CartNotifier.new);

/// Active delivery areas for early pin checks (ENH-002). Null when they cannot
/// be loaded: the app then skips the early check and the server still refuses
/// points outside the area.
final serviceAreaProvider = FutureProvider<ServiceAreaMap?>((ref) async {
  try {
    final rows = await ref
        .watch(supabaseClientProvider)
        .schema('core')
        .rpc<List<dynamic>>('service_area_shapes');
    final map = ServiceAreaMap.fromRows(
      rows.whereType<Map<String, dynamic>>().toList(),
    );
    return map.isEmpty ? null : map;
  } on Object {
    return null;
  }
});

/// Map data for an order, refreshed every 10 s while the screen is open.
// ignore: specify_nonobvious_property_types, Riverpod 3 has no public family type name.
final orderTrackingProvider = StreamProvider.autoDispose
    .family<OrderTracking, String>((ref, orderId) async* {
      final repo = ref.watch(orderRepositoryProvider);
      yield await repo.tracking(orderId);
      while (true) {
        await Future<void>.delayed(const Duration(seconds: 10));
        try {
          yield await repo.tracking(orderId);
        } on NetworkFailure {
          // Keep the last map; try again on the next tick.
        }
      }
    });

/// The approved deposit QR for an order waiting for a deposit (D27).
// ignore: specify_nonobvious_property_types, Riverpod 3 has no public family type name.
final depositQrForOrderProvider = FutureProvider.autoDispose
    .family<({String accountName, String url})?, String>(
      (ref, orderId) =>
          ref.watch(orderRepositoryProvider).depositQrForOrder(orderId),
    );

/// The signed-in merchant's deposit QR for a store.
// ignore: specify_nonobvious_property_types, Riverpod 3 has no public family type name.
final myDepositQrProvider = FutureProvider.autoDispose
    .family<DepositQr?, String>(
      (ref, storeId) => ref.watch(storeRepositoryProvider).depositQr(storeId),
    );

/// The merchant's own store address with the latest move request (B365-070).
// ignore: specify_nonobvious_property_types, Riverpod 3 has no public family type name.
final myStoreAddressProvider = FutureProvider.autoDispose
    .family<StoreAddress, String>(
      (ref, storeId) =>
          ref.watch(storeRepositoryProvider).storeAddress(storeId),
    );
