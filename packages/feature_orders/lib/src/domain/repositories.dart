import 'package:byahe_core/byahe_core.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:feature_orders/src/domain/store_move.dart';

abstract interface class StoreRepository {
  Future<List<Store>> liveStores(StoreKind kind);
  Future<Store> store(String id);
  Future<Menu> menu(String storeId);

  /// Available menu items whose name has [query] in it, by store id
  /// (B365-099). Also of stores that are not live: match with [liveStores].
  Future<Map<String, List<String>>> findDishes(String query);

  /// The signed-in merchant's store, or null if not set up yet.
  Future<Store?> myStore();
  Future<String> createMyStore({
    required String name,
    required StoreKind kind,
    required String barangayCode,
    required String street,
    required double lat,
    required double lng,
    String? phone,
  });
  Future<void> updateMyStore(String storeId, Map<String, Object?> changes);
  Future<List<StoreHours>> hours(String storeId);
  Future<void> saveHours(String storeId, List<StoreHours> hours);

  Future<MenuCategory> addCategory(String storeId, String name, int sort);
  Future<void> renameCategory(String id, String name);
  Future<void> deleteCategory(String id);
  Future<void> saveItem(MenuItemDraft draft);
  Future<void> setItemAvailable(String id, {required bool available});
  Future<void> deleteItem(String id);

  /// Uploads a WebP photo to the public media bucket.
  /// Returns the storage path.
  Future<String> uploadPhoto(
    String storeId,
    List<int> bytes, {
    required String contentType,
  });

  /// The store's deposit QR (D27), or null if none yet.
  Future<DepositQr?> depositQr(String storeId);

  /// Uploads the QR picture (private bucket) and sends it for review with
  /// [accountName]. A change always goes back to "waiting for review".
  Future<void> submitDepositQr(
    String storeId,
    List<int> bytes, {
    required String contentType,
    required String accountName,
  });

  /// Short-lived link to a QR picture the caller may see.
  Future<String> depositQrUrl(String path);

  /// The own store's full address and the latest move request (B365-070).
  Future<StoreAddress> storeAddress(String storeId);

  /// Asks to move the store. True when it waits for staff approval, false
  /// when it was saved at once (the store was never live).
  Future<bool> requestStoreMove(
    String storeId, {
    required String barangayCode,
    required String street,
    required double lat,
    required double lng,
    String? reason,
  });

  Future<void> cancelStoreMove(String moveId);
}

typedef PickupFees = ({Money booking, Money convenience});

/// [RejectedFailure.code] when row security hides an order from this person.
const orderHiddenCode = 'order_hidden';

abstract interface class OrderRepository {
  Future<PlacedOrder> placeStoreOrder({
    required IdempotencyKey key,
    required String storeId,
    required List<({String menuItemId, int qty})> items,
    required IfMissing ifMissing,

    /// Delivery needs both. Null for a pick-up at the store (B365-073).
    String? quoteId,
    String? addressId,
    bool pickup = false,
    String? note,

    /// A claimed voucher (B365-050). The server checks it and prices items.
    String? voucherId,

    /// B365-051: the customer pays the store directly (outside the app)
    /// instead of the rider paying cash at pick-up.
    bool customerPaysStore = false,
  });

  /// The flat fees of a pick-up order. The server sets them on the order.
  Future<PickupFees> pickupFees();

  Future<PlacedOrder> placeExpressOrder({
    required IdempotencyKey key,
    required String quoteId,
    required ExpressDetails details,
  });

  /// Moves an order from the status the user saw to the next one.
  /// [prepMinutes] is needed when a restaurant accepts (B365-072).
  Future<OrderStatus> move({
    required IdempotencyKey key,
    required String orderId,
    required OrderStatus from,
    required OrderStatus to,
    String? note,
    int? prepMinutes,
  });

  Future<Money> markItemsUnavailable({
    required IdempotencyKey key,
    required String orderId,
    required List<String> orderItemIds,
  });

  /// Customer: the price with these new items. Nothing is saved (B365-069).
  Future<ItemChangePrice> previewItemChange(
    String orderId,
    List<({String menuItemId, int qty})> items,
  );

  /// Customer: the one change of this order. No items = continue without the
  /// missing ones. [expected] is the items total the customer saw.
  Future<void> sendItemChange({
    required IdempotencyKey key,
    required String orderId,
    List<({String menuItemId, int qty})> items = const [],
    Money? expected,
  });

  /// Store: the new items are checked. Takes out [missingItemIds] and accepts
  /// the order.
  Future<void> confirmNewItems({
    required IdempotencyKey key,
    required String orderId,
    List<String> missingItemIds = const [],
    int? prepMinutes,
  });

  Future<void> grab({required IdempotencyKey key, required String orderId});

  Future<List<PoolJob>> riderPool();

  /// The store's approved deposit QR for my order waiting for a deposit, with
  /// a short-lived picture link. Null when there is none to show.
  Future<({String accountName, String url})?> depositQrForOrder(
    String orderId,
  );

  /// Pick-up, drop-off and the rider's last point for one order.
  Future<OrderTracking> tracking(String orderId);

  /// Rider: send my position for my active job. False = ignored (too soon).
  Future<bool> sendRiderPing({
    required String orderId,
    required double lat,
    required double lng,
    double? accuracyM,
    double? heading,
  });

  /// Rider: I am online here (send about every 60 s while online).
  Future<void> riderHeartbeat({required double lat, required double lng});

  /// Rider: stop getting jobs.
  Future<void> riderGoOffline();

  /// Rider: is my last heartbeat fresh?
  Future<bool> riderIsOnline();

  /// Can [service] run at this point right now (area, hours, riders)?
  Future<ServiceStatus> serviceStatus(
    ServiceKind service, {
    required double lat,
    required double lng,
  });

  /// Live list for the signed-in person (RLS decides which orders).
  Stream<List<Order>> watchMine();

  /// Live list for a store's active orders.
  Stream<List<Order>> watchStore(String storeId);

  /// Finished orders of a store (delivered, cancelled, declined) placed in
  /// [from]..[to], newest first, at most 500.
  Future<List<Order>> storeHistory(
    String storeId, {
    required DateTime from,
    required DateTime to,
  });

  /// One order with its items, refreshed on every change.
  Stream<Order> watch(String orderId);
}

class StoreHours {
  const StoreHours({
    required this.weekday,
    required this.opens,
    required this.closes,
  });

  /// 0 = Sunday … 6 = Saturday (Postgres `dow`).
  final int weekday;

  /// "HH:MM".
  final String opens;
  final String closes;
}

class MenuItemDraft {
  const MenuItemDraft({
    required this.storeId,
    required this.name,
    required this.price,
    this.id,
    this.categoryId,
    this.description,
    this.photoPath,
    this.isAvailable = true,
  });

  final String? id;
  final String storeId;
  final String? categoryId;
  final String name;
  final String? description;
  final Money price;
  final String? photoPath;
  final bool isAvailable;
}
