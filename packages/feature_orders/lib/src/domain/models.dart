import 'dart:math' as math;

import 'package:byahe_core/byahe_core.dart';
import 'package:meta/meta.dart';

enum StoreKind {
  restaurant,
  pasalubong;

  static StoreKind fromWire(String v) =>
      v == 'pasalubong' ? StoreKind.pasalubong : StoreKind.restaurant;

  ServiceKind get service =>
      this == StoreKind.pasalubong ? ServiceKind.pasalubong : ServiceKind.food;
}

enum StoreStatus { draft, pendingReview, live, paused }

StoreStatus _storeStatus(String v) => switch (v) {
  'pending_review' => StoreStatus.pendingReview,
  'live' => StoreStatus.live,
  'paused' => StoreStatus.paused,
  _ => StoreStatus.draft,
};

@immutable
class Store {
  const Store({
    required this.id,
    required this.kind,
    required this.status,
    required this.name,
    required this.street,
    required this.lat,
    required this.lng,
    required this.acceptingOrders,
    required this.prepMinutes,
    this.autoAccept = false,
    this.deliveryLimitM = 7000,
    this.description,
    this.phone,
    this.logoUrl,
    this.coverUrl,
    this.ratingAvg,
    this.ratingCount = 0,
    this.depositThreshold,
    this.depositPercent,
    this.depositFixed,
    this.categories = const [],
  });

  factory Store.fromRow(
    Map<String, dynamic> r, {
    String Function(String)? url,
  }) {
    String? link(Object? p) => p is String && url != null ? url(p) : null;
    final kind = r['deposit_kind'] as String?;
    final value = r['deposit_value'] as int?;
    final threshold = r['deposit_threshold_centavos'] as int?;
    return Store(
      id: r['id'] as String,
      kind: StoreKind.fromWire(r['kind'] as String),
      status: _storeStatus(r['status'] as String),
      name: r['name'] as String,
      description: r['description'] as String?,
      phone: r['phone'] as String?,
      street: r['street'] as String,
      lat: (r['lat'] as num).toDouble(),
      lng: (r['lng'] as num).toDouble(),
      acceptingOrders: r['accepting_orders'] as bool? ?? true,
      prepMinutes: r['prep_minutes'] as int? ?? 20,
      autoAccept: r['auto_accept'] as bool? ?? false,
      deliveryLimitM: r['delivery_limit_m'] as int? ?? 7000,
      logoUrl: link(r['logo_path']),
      coverUrl: link(r['cover_path']),
      ratingAvg: (r['rating_avg'] as num?)?.toDouble(),
      ratingCount: r['rating_count'] as int? ?? 0,
      depositThreshold: threshold == null ? null : Money(threshold),
      depositPercent: kind == 'percent' ? value : null,
      depositFixed: kind == 'fixed' && value != null ? Money(value) : null,
      categories: _categoryNames(r['store_category_links']),
    );
  }

  /// Names from the embedded `store_category_links(store_categories(name))`.
  static List<String> _categoryNames(Object? links) => [
    if (links is List)
      for (final l in links)
        if (l is Map && l['store_categories'] is Map)
          if ((l['store_categories'] as Map)['name'] case final String name)
            name,
  ];

  /// Search match for the customer search: name, categories, street and
  /// description, case-insensitive. An empty query matches everything.
  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return name.toLowerCase().contains(q) ||
        street.toLowerCase().contains(q) ||
        (description?.toLowerCase().contains(q) ?? false) ||
        categories.any((c) => c.toLowerCase().contains(q));
  }

  final String id;
  final StoreKind kind;
  final StoreStatus status;
  final String name;
  final String? description;
  final String? phone;
  final String street;
  final double lat;
  final double lng;
  final bool acceptingOrders;
  final int prepMinutes;

  /// New orders accept themselves while an order page is open (B365-118).
  final bool autoAccept;

  /// Farthest delivery by ROAD distance, in meters (smart service areas).
  final int deliveryLimitM;

  /// True when [lat]/[lng] is surely beyond the delivery limit. Straight-line
  /// distance is never longer than the road, so this only hides stores that
  /// are certainly too far; the server checks the real road distance.
  bool surelyTooFar(double lat, double lng) =>
      straightLineMeters(this.lat, this.lng, lat, lng) > deliveryLimitM;

  final String? logoUrl;
  final String? coverUrl;
  final double? ratingAvg;
  final int ratingCount;
  final Money? depositThreshold;
  final int? depositPercent;
  final Money? depositFixed;

  /// Admin-managed store categories (up to 3), for the list filter.
  final List<String> categories;

  /// Same rule as `food.place_order` (D27): shown before checkout.
  Money depositFor(Money itemsTotal) {
    final t = depositThreshold;
    if (t == null || itemsTotal < t) return Money.zero;
    if (depositPercent != null) {
      return itemsTotal.percent(depositPercent! * 100);
    }
    final fixed = depositFixed ?? Money.zero;
    return fixed > itemsTotal ? itemsTotal : fixed;
  }
}

extension on Money {
  bool operator <(Money o) => compareTo(o) < 0;
  bool operator >(Money o) => compareTo(o) > 0;
}

@immutable
class MenuCategory {
  const MenuCategory({required this.id, required this.name, this.sort = 0});

  factory MenuCategory.fromRow(Map<String, dynamic> r) => MenuCategory(
    id: r['id'] as String,
    name: r['name'] as String,
    sort: r['sort'] as int? ?? 0,
  );

  final String id;
  final String name;
  final int sort;
}

@immutable
class MenuItem {
  const MenuItem({
    required this.id,
    required this.storeId,
    required this.name,
    required this.price,
    required this.isAvailable,
    this.categoryId,
    this.description,
    this.photoPath,
    this.photoUrl,
    this.sort = 0,
  });

  factory MenuItem.fromRow(
    Map<String, dynamic> r, {
    String Function(String)? url,
  }) {
    final path = r['photo_path'] as String?;
    return MenuItem(
      id: r['id'] as String,
      storeId: r['store_id'] as String,
      categoryId: r['category_id'] as String?,
      name: r['name'] as String,
      description: r['description'] as String?,
      price: Money(r['price_centavos'] as int),
      isAvailable: r['is_available'] as bool? ?? true,
      photoPath: path,
      photoUrl: path != null && url != null ? url(path) : null,
      sort: r['sort'] as int? ?? 0,
    );
  }

  final String id;
  final String storeId;
  final String? categoryId;
  final String name;
  final String? description;
  final Money price;
  final bool isAvailable;
  final String? photoPath;
  final String? photoUrl;
  final int sort;
}

@immutable
class Menu {
  const Menu({required this.categories, required this.items});

  final List<MenuCategory> categories;
  final List<MenuItem> items;

  /// Items grouped by category in sort order; uncategorised items last.
  List<(String, List<MenuItem>)> get sections {
    final out = <(String, List<MenuItem>)>[];
    for (final c in categories) {
      final list = items.where((i) => i.categoryId == c.id).toList();
      if (list.isNotEmpty) out.add((c.name, list));
    }
    final known = categories.map((c) => c.id).toSet();
    final rest = items
        .where((i) => i.categoryId == null || !known.contains(i.categoryId))
        .toList();
    if (rest.isNotEmpty) out.add(('More', rest));
    return out;
  }
}

enum OrderStatus {
  awaitingDeposit('awaiting_deposit', 'Waiting for deposit'),
  placed('placed', 'Waiting for the store'),
  accepted('accepted', 'Accepted'),
  preparing('preparing', 'Preparing'),
  ready('ready', 'Ready for pick-up'),
  pickedUp('picked_up', 'On the way'),
  delivered('delivered', 'Delivered'),
  declined('declined', 'Declined'),
  cancelled('cancelled', 'Cancelled');

  const OrderStatus(this.wire, this.label);

  final String wire;
  final String label;

  static OrderStatus fromWire(String v) =>
      values.firstWhere((s) => s.wire == v, orElse: () => OrderStatus.placed);

  bool get isActive => !isFinished;
  bool get isFinished =>
      this == delivered || this == declined || this == cancelled;
}

DateTime? _time(Object? v) => v is String ? DateTime.parse(v) : null;

enum IfMissing { remove, callMe }

/// Whose turn it is in the one-time item change (B365-069), while the order
/// waits for the store. `done` = the one change is used or was not needed.
enum ChangeTurn {
  customer,
  store,
  done;

  static ChangeTurn? fromWire(Object? v) {
    for (final t in values) {
      if (t.name == v) return t;
    }
    return null;
  }
}

enum ExpressPayer { sender, recipient }

@immutable
class OrderItem {
  const OrderItem({
    required this.id,
    required this.name,
    required this.unitPrice,
    required this.qty,
    required this.isAvailable,
    this.menuItemId,
    this.listPrice,
    this.discountPercent = 0,
    this.addedLater = false,
  });

  factory OrderItem.fromRow(Map<String, dynamic> r) => OrderItem(
    id: r['id'] as String,
    menuItemId: r['menu_item_id'] as String?,
    name: r['name'] as String,
    unitPrice: Money(r['unit_price_centavos'] as int),
    qty: r['qty'] as int,
    isAvailable: r['is_available'] as bool? ?? true,
    listPrice: switch (r['list_price_centavos']) {
      final int c => Money(c),
      _ => null,
    },
    discountPercent: r['discount_percent'] as int? ?? 0,
    addedLater: r['added_later'] as bool? ?? false,
  );

  final String id;
  final String? menuItemId;
  final String name;
  final Money unitPrice;
  final int qty;
  final bool isAvailable;

  /// Base price before a promotion (B365-050); null on older orders.
  final Money? listPrice;
  final int discountPercent;

  /// The customer added it in the one-time item change (B365-069).
  final bool addedLater;

  Money get total => unitPrice * qty;
}

@immutable
class Order {
  const Order({
    required this.id,
    required this.code,
    required this.service,
    required this.status,
    required this.customerId,
    required this.itemsTotal,
    required this.deliveryFee,
    required this.riderPay,
    required this.deposit,
    required this.cashDue,
    required this.pickupText,
    required this.dropoffText,
    required this.placedAt,
    required this.version,
    this.storeId,
    this.riderId,
    this.ifMissing = IfMissing.remove,
    this.note,
    this.dropoffLandmark,
    this.parcelSize,
    this.parcelDescription,
    this.payer,
    this.recipientName,
    this.recipientPhone,
    this.senderName,
    this.senderPhone,
    this.items = const [],
    this.discount = Money.zero,
    this.customerPaidStore = false,
    this.changeTurn,
    this.changeUntil,
    this.prepMinutes,
    this.readyDueAt,
    this.etaAt,
    this.isPickup = false,
    this.bookingFee = Money.zero,
    this.convenienceFee = Money.zero,
    this.customerName,
    this.autoAccepted = false,
  });

  factory Order.fromRow(Map<String, dynamic> r) {
    final items = r['order_items'];
    return Order(
      id: r['id'] as String,
      code: r['code'] as String,
      service: ServiceKind.values.byName(r['service'] as String),
      status: OrderStatus.fromWire(r['status'] as String),
      customerId: r['customer_id'] as String,
      storeId: r['store_id'] as String?,
      riderId: r['rider_id'] as String?,
      itemsTotal: Money(r['items_total_centavos'] as int),
      deliveryFee: Money(r['delivery_fee_centavos'] as int),
      riderPay: Money(r['rider_pay_centavos'] as int),
      deposit: Money(r['deposit_centavos'] as int),
      cashDue: Money(r['cash_due_centavos'] as int),
      ifMissing: r['if_missing'] == 'call_me'
          ? IfMissing.callMe
          : IfMissing.remove,
      pickupText: r['pickup_text'] as String,
      dropoffText: r['dropoff_text'] as String,
      dropoffLandmark: r['dropoff_landmark'] as String?,
      note: r['note'] as String?,
      parcelSize: switch (r['parcel_size']) {
        final String s => ParcelSize.values.byName(s),
        _ => null,
      },
      parcelDescription: r['parcel_description'] as String?,
      payer: switch (r['payer']) {
        final String s => ExpressPayer.values.byName(s),
        _ => null,
      },
      recipientName: r['recipient_name'] as String?,
      recipientPhone: r['recipient_phone'] as String?,
      senderName: r['sender_name'] as String?,
      senderPhone: r['sender_phone'] as String?,
      placedAt: DateTime.parse(r['placed_at'] as String),
      version: r['version'] as int? ?? 1,
      discount: Money(r['discount_centavos'] as int? ?? 0),
      customerPaidStore: r['store_paid_by'] == 'customer',
      changeTurn: ChangeTurn.fromWire(r['change_turn']),
      changeUntil: _time(r['change_until']),
      prepMinutes: r['prep_minutes'] as int?,
      readyDueAt: _time(r['ready_due_at']),
      etaAt: _time(r['eta_at']),
      isPickup: r['fulfilment'] == 'pickup',
      bookingFee: Money(r['booking_fee_centavos'] as int? ?? 0),
      convenienceFee: Money(r['convenience_fee_centavos'] as int? ?? 0),
      customerName: r['customer_name'] as String?,
      autoAccepted: r['auto_accepted'] as bool? ?? false,
      items: items is List
          ? [
              for (final i in items)
                OrderItem.fromRow(Map<String, dynamic>.from(i as Map)),
            ]
          : const [],
    );
  }

  final String id;
  final String code;
  final ServiceKind service;
  final OrderStatus status;
  final String customerId;

  /// First name and last initial, only on the store's order history (B365-111).
  final String? customerName;
  final String? storeId;
  final String? riderId;
  final Money itemsTotal;
  final Money deliveryFee;
  final Money riderPay;
  final Money deposit;
  final Money cashDue;

  /// Promotion discount the store gave (B365-050), already taken off
  /// [itemsTotal].
  final Money discount;

  /// B365-051: the customer paid the store directly for the items.
  final bool customerPaidStore;

  /// One-time item change (B365-069); null = no item was marked.
  final ChangeTurn? changeTurn;

  /// The customer can choose until this time.
  final DateTime? changeUntil;

  /// Restaurant food (B365-072): the minutes the store gave at Accept. The
  /// three times are null on other services and on older orders.
  final int? prepMinutes;
  final DateTime? readyDueAt;

  /// Start of the 10-minute arrival window.
  final DateTime? etaAt;

  /// The customer collects it at the store: no rider, no delivery fee, and
  /// these two flat fees instead (B365-073).
  final bool isPickup;
  final Money bookingFee;
  final Money convenienceFee;

  /// The system accepted it for the store (B365-118).
  final bool autoAccepted;

  /// Everything the customer pays on top of the items.
  Money get fees => deliveryFee + bookingFee + convenienceFee;

  /// Accepting this order needs a preparation time.
  bool get needsPrepTime => service == ServiceKind.food;

  /// The kitchen works on it and the store gave a time.
  bool get isCooking =>
      readyDueAt != null &&
      (status == OrderStatus.accepted || status == OrderStatus.preparing);

  /// Show the customer when the order arrives.
  bool get hasArrival =>
      etaAt != null && (isCooking || status == OrderStatus.ready || isOnTheWay);
  bool get isOnTheWay => status == OrderStatus.pickedUp;

  /// The store marked an item and the customer chooses what to do.
  bool get customerChoosing =>
      status == OrderStatus.placed && changeTurn == ChangeTurn.customer;

  /// The customer sent new items and the store checks them.
  bool get storeChecking =>
      status == OrderStatus.placed && changeTurn == ChangeTurn.store;

  /// What this order still has (missing items left out).
  List<OrderItem> get availableItems => [
    for (final i in items)
      if (i.isAvailable) i,
  ];
  List<OrderItem> get missingItems => [
    for (final i in items)
      if (!i.isAvailable) i,
  ];

  /// The customer already paid the store more than the items now cost. The
  /// store gives it back itself, outside the app.
  Money get storeRefund {
    if (status == OrderStatus.cancelled || status == OrderStatus.declined) {
      return Money.zero;
    }
    final c = deposit.centavos - itemsTotal.centavos;
    return c > 0 ? Money(c) : Money.zero;
  }

  /// Status in words, with whose turn it is during an item change.
  String statusText({bool forCustomer = false}) => customerChoosing
      ? (forCustomer ? 'Your turn to choose' : 'Customer is choosing')
      : storeChecking
      ? (forCustomer ? 'Store is checking' : 'Check new items')
      : switch (status) {
          OrderStatus.ready when isPickup =>
            forCustomer ? 'Ready to collect' : 'Waiting for the customer',
          OrderStatus.delivered when isPickup => 'Collected',
          _ => status.label,
        };

  /// Cash the rider hands to the store at pick-up (store orders only).
  Money get storeCash {
    if (isExpress || isPickup || storeId == null) return Money.zero;
    final c = itemsTotal.centavos - deposit.centavos;
    return c > 0 ? Money(c) : Money.zero;
  }

  final IfMissing ifMissing;
  final String pickupText;
  final String dropoffText;
  final String? dropoffLandmark;
  final String? note;
  final ParcelSize? parcelSize;
  final String? parcelDescription;
  final ExpressPayer? payer;
  final String? recipientName;
  final String? recipientPhone;

  /// Express: who hands the parcel over at the pick-up (optional, B365-075).
  final String? senderName;
  final String? senderPhone;
  final DateTime placedAt;
  final int version;
  final List<OrderItem> items;

  bool get isExpress => service == ServiceKind.express;

  Order withItems(List<OrderItem> list) => Order(
    id: id,
    code: code,
    service: service,
    status: status,
    customerName: customerName,
    customerId: customerId,
    storeId: storeId,
    riderId: riderId,
    itemsTotal: itemsTotal,
    deliveryFee: deliveryFee,
    riderPay: riderPay,
    deposit: deposit,
    cashDue: cashDue,
    ifMissing: ifMissing,
    pickupText: pickupText,
    dropoffText: dropoffText,
    dropoffLandmark: dropoffLandmark,
    note: note,
    parcelSize: parcelSize,
    parcelDescription: parcelDescription,
    payer: payer,
    recipientName: recipientName,
    recipientPhone: recipientPhone,
    senderName: senderName,
    senderPhone: senderPhone,
    placedAt: placedAt,
    version: version,
    items: list,
    discount: discount,
    customerPaidStore: customerPaidStore,
    changeTurn: changeTurn,
    changeUntil: changeUntil,
    prepMinutes: prepMinutes,
    readyDueAt: readyDueAt,
    etaAt: etaAt,
    isPickup: isPickup,
    bookingFee: bookingFee,
    convenienceFee: convenienceFee,
  );
}

/// What an order costs with the new items (from `food.preview_item_change`).
@immutable
class ItemChangePrice {
  const ItemChangePrice({
    required this.itemsTotal,
    required this.cashDue,
    this.storeRefund = Money.zero,
  });

  factory ItemChangePrice.fromJson(Map<String, dynamic> j) => ItemChangePrice(
    itemsTotal: Money(j['items_total_centavos'] as int),
    cashDue: Money(j['cash_due_centavos'] as int),
    storeRefund: Money(j['store_refund_centavos'] as int? ?? 0),
  );

  final Money itemsTotal;
  final Money cashDue;
  final Money storeRefund;
}

/// Express parcel details sent with the quote id.
@immutable
class ExpressDetails {
  const ExpressDetails({
    required this.pickupText,
    required this.dropoffText,
    required this.payer,
    required this.recipientName,
    required this.recipientPhone,
    this.senderName,
    this.senderPhone,
    this.dropoffLandmark,
    this.parcelDescription,
    this.note,
  });

  final String pickupText;
  final String dropoffText;
  final String? dropoffLandmark;
  final String? parcelDescription;
  final ExpressPayer payer;
  final String recipientName;

  /// E.164 (+639…).
  final String recipientPhone;

  /// The person at the pick-up, when the booker gives one (B365-075).
  final String? senderName;

  /// E.164 (+639…).
  final String? senderPhone;
  final String? note;

  Map<String, Object?> toJson() => {
    'pickup_text': pickupText,
    'dropoff_text': dropoffText,
    'dropoff_landmark': dropoffLandmark,
    'parcel_description': parcelDescription,
    'payer': payer.name,
    'recipient_name': recipientName,
    'recipient_phone': recipientPhone,
    'sender_name': senderName,
    'sender_phone': senderPhone,
    'note': note,
  };
}

/// The server's answer to a placed order.
@immutable
class PlacedOrder {
  const PlacedOrder({
    required this.orderId,
    required this.code,
    required this.status,
    required this.cashDue,
    required this.deposit,
  });

  factory PlacedOrder.fromJson(Map<String, dynamic> j) => PlacedOrder(
    orderId: j['order_id'] as String,
    code: j['code'] as String,
    status: OrderStatus.fromWire(j['status'] as String),
    cashDue: Money(j['cash_due_centavos'] as int),
    deposit: Money(j['deposit_centavos'] as int? ?? 0),
  );

  final String orderId;
  final String code;
  final OrderStatus status;
  final Money cashDue;
  final Money deposit;
}

/// One open job in the rider pool (limited columns, from `food.rider_pool()`).
@immutable
class PoolJob {
  const PoolJob({
    required this.orderId,
    required this.code,
    required this.service,
    required this.status,
    required this.pickupText,
    required this.pickupLat,
    required this.pickupLng,
    required this.dropoffLat,
    required this.dropoffLng,
    required this.riderPay,
    required this.cashDue,
    required this.distanceMeters,
    required this.placedAt,
    this.storeCash = Money.zero,
    this.readyDueAt,
  });

  factory PoolJob.fromRow(Map<String, dynamic> r) => PoolJob(
    orderId: r['order_id'] as String,
    code: r['code'] as String,
    service: ServiceKind.values.byName(r['service'] as String),
    status: OrderStatus.fromWire(r['status'] as String),
    pickupText: r['pickup_text'] as String,
    pickupLat: (r['pickup_lat'] as num).toDouble(),
    pickupLng: (r['pickup_lng'] as num).toDouble(),
    dropoffLat: (r['dropoff_lat'] as num).toDouble(),
    dropoffLng: (r['dropoff_lng'] as num).toDouble(),
    riderPay: Money(r['rider_pay_centavos'] as int),
    cashDue: Money(r['cash_due_centavos'] as int),
    distanceMeters: r['distance_m'] as int? ?? 0,
    placedAt: DateTime.parse(r['placed_at'] as String),
    storeCash: Money(r['store_cash_centavos'] as int? ?? 0),
    readyDueAt: _time(r['ready_due_at']),
  );

  final String orderId;

  /// When the food is ready; null when it is ready or has no time.
  final DateTime? readyDueAt;

  /// B365-051: cash the rider pays the store at pick-up.
  final Money storeCash;
  final String code;
  final ServiceKind service;
  final OrderStatus status;
  final String pickupText;
  final double pickupLat;
  final double pickupLng;

  /// The drop-off address text is shown only after the rider grabs the job.
  final double dropoffLat;
  final double dropoffLng;
  final Money riderPay;
  final Money cashDue;
  final int distanceMeters;
  final DateTime placedAt;
}

/// Map data for one order (from `food.order_tracking`). The rider point is
/// there only while the job is active and the last ping is under 10 minutes.
@immutable
class OrderTracking {
  const OrderTracking({
    required this.status,
    required this.pickup,
    required this.dropoff,
    this.rider,
    this.riderAccuracyM,
    this.riderUpdatedAt,
  });

  factory OrderTracking.fromRow(Map<String, dynamic> r) {
    final lat = (r['rider_lat'] as num?)?.toDouble();
    final lng = (r['rider_lng'] as num?)?.toDouble();
    final at = r['rider_updated_at'] as String?;
    return OrderTracking(
      status: OrderStatus.fromWire(r['status'] as String),
      pickup: (
        lat: (r['pickup_lat'] as num).toDouble(),
        lng: (r['pickup_lng'] as num).toDouble(),
      ),
      dropoff: (
        lat: (r['dropoff_lat'] as num).toDouble(),
        lng: (r['dropoff_lng'] as num).toDouble(),
      ),
      rider: lat == null || lng == null ? null : (lat: lat, lng: lng),
      riderAccuracyM: (r['rider_accuracy_m'] as num?)?.toDouble(),
      riderUpdatedAt: at == null ? null : DateTime.parse(at),
    );
  }

  final OrderStatus status;
  final ({double lat, double lng}) pickup;
  final ({double lat, double lng}) dropoff;
  final ({double lat, double lng})? rider;
  final double? riderAccuracyM;
  final DateTime? riderUpdatedAt;
}

enum QrStatus { pending, approved, rejected }

/// A store's deposit QR (D27). Customers see it only when approved.
@immutable
class DepositQr {
  const DepositQr({
    required this.storeId,
    required this.photoPath,
    required this.accountName,
    required this.status,
    this.reviewNote,
    this.storeName,
  });

  factory DepositQr.fromRow(Map<String, dynamic> r) => DepositQr(
    storeId: r['store_id'] as String,
    photoPath: r['photo_path'] as String,
    accountName: r['account_name'] as String,
    status: QrStatus.values.byName(r['status'] as String),
    reviewNote: r['review_note'] as String?,
    storeName: (r['stores'] as Map?)?['name'] as String?,
  );

  final String storeId;
  final String photoPath;
  final String accountName;
  final QrStatus status;
  final String? reviewNote;

  /// Filled in admin lists only.
  final String? storeName;
}

/// Great-circle distance in meters. For filters only (who sees what), never
/// for fees or rider pay, which use the road route.
double straightLineMeters(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371000.0;
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(lat2 - lat1);
  final dLng = rad(lng2 - lng1);
  final a =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(rad(lat1)) *
          math.cos(rad(lat2)) *
          math.pow(math.sin(dLng / 2), 2);
  return 2 * r * math.asin(math.sqrt(a));
}

/// Why a service can or cannot run at a point now (`core.service_status`).
enum ServiceStatusCode {
  ok,
  outsideServiceArea,
  serviceNotOffered,
  areaClosed,
  noRiders;

  static ServiceStatusCode fromWire(String? v) => switch (v) {
    'ok' => ok,
    'service_not_offered' => serviceNotOffered,
    'area_closed' => areaClosed,
    'no_riders' => noRiders,
    _ => outsideServiceArea,
  };
}

@immutable
class ServiceStatus {
  const ServiceStatus({
    required this.code,
    this.area,
    this.opensAt,
    this.closesAt,
    this.ridersOnline,
  });

  factory ServiceStatus.fromJson(Map<String, dynamic> j) => ServiceStatus(
    code: ServiceStatusCode.fromWire(j['code'] as String?),
    area: j['area'] as String?,
    opensAt: j['opens_at'] as String?,
    closesAt: j['closes_at'] as String?,
    ridersOnline: j['riders_online'] as int?,
  );

  final ServiceStatusCode code;
  final String? area;
  final String? opensAt;
  final String? closesAt;
  final int? ridersOnline;

  bool get ok => code == ServiceStatusCode.ok;

  /// What to tell the customer, or null when all is fine.
  String? get message => switch (code) {
    ServiceStatusCode.ok => null,
    ServiceStatusCode.outsideServiceArea => 'We do not deliver there yet.',
    ServiceStatusCode.serviceNotOffered =>
      'This service is not available in ${area ?? 'this area'} yet.',
    ServiceStatusCode.areaClosed =>
      'Delivery in ${area ?? 'this area'} is open $opensAt to $closesAt '
          'only. Please order during those hours.',
    ServiceStatusCode.noRiders =>
      'No riders are online near you right now. Please try again in a few '
          'minutes.',
  };
}
