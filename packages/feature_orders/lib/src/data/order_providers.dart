import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:feature_orders/src/data/supabase_order_repository.dart';
import 'package:feature_orders/src/data/supabase_store_repository.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:feature_orders/src/domain/repositories.dart';
import 'package:feature_orders/src/domain/store_move.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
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

/// Stores that have a dish or souvenir with this name (B365-099): store id to
/// the names found. Waits until the person stops typing.
// ignore: specify_nonobvious_property_types, Riverpod 3 has no public family type name.
final dishSearchProvider = FutureProvider.autoDispose
    .family<Map<String, List<String>>, String>((ref, query) async {
      final q = query.trim();
      if (q.length < 2) return const {};
      var gone = false;
      ref.onDispose(() => gone = true);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      if (gone) return const {};
      return ref.watch(storeRepositoryProvider).findDishes(q);
    }, retry: (_, _) => null);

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

/// The flat fees of a pick-up order (B365-073).
final FutureProvider<PickupFees> pickupFeesProvider =
    FutureProvider.autoDispose(
      (ref) => ref.watch(orderRepositoryProvider).pickupFees(),
    );

/// How often an open order map asks for the newest positions.
const trackingEvery = Duration(seconds: 10);

/// Map data for an order, refreshed every [trackingEvery] while the screen is
/// open. It stops while the phone is locked or the app is hidden, and loads at
/// once when the person comes back. A failed load never ends it: the last map
/// stays and the next try follows (B365-117). Only "not your order" ends it.
// ignore: specify_nonobvious_property_types, Riverpod 3 has no public family type name.
final orderTrackingProvider = StreamProvider.autoDispose
    .family<OrderTracking, String>((ref, orderId) {
      final repo = ref.watch(orderRepositoryProvider);
      final out = StreamController<OrderTracking>();
      Timer? timer;
      var hidden = false;
      var ended = false;
      // Goes up with each load, so a slow older answer never wins.
      var turn = 0;

      Future<void> load() async {
        if (ended) return;
        timer?.cancel();
        final mine = ++turn;
        try {
          final t = await repo.tracking(orderId).timeout(trackingEvery);
          if (ended || mine != turn) return;
          out.add(t);
        } on RejectedFailure catch (e) {
          if (ended || mine != turn) return;
          ended = true;
          out.addError(e);
          return;
        } on Exception {
          // Any other failure, also a connection that the locked phone closed.
          if (ended || mine != turn) return;
          out.addError(const NetworkFailure());
        }
        if (!hidden) timer = Timer(trackingEvery, () => unawaited(load()));
      }

      final life = AppLifecycleListener(
        onHide: () {
          hidden = true;
          timer?.cancel();
        },
        onShow: () {
          hidden = false;
          unawaited(load());
        },
      );
      ref.onDispose(() {
        ended = true;
        timer?.cancel();
        life.dispose();
        unawaited(out.close());
      });
      unawaited(load());
      return out.stream;
    }, retry: (_, _) => null);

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
