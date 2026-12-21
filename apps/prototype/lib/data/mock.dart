import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:latlong2/latlong.dart';

import '../core/theme.dart';
import '../geo/geo.dart';
import '../geo/roads.dart';

// All data here is SAMPLE data for the prototype.

class MenuItem {
  String name, desc, category;
  double price;
  bool available;
  Uint8List? photo; // uploaded WebP bytes (no links)
  MenuItem(
    this.name,
    this.desc,
    this.price,
    this.category, {
    this.available = true,
    this.photo,
  });
}

/// Opening and closing time for one day (merchant sets each day).
class DayHours {
  final String day;
  bool open;
  TimeOfDay from, to;
  DayHours(this.day, this.from, this.to, {this.open = true});
}

List<DayHours> defaultHours() => [
  for (final d in const [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ])
    DayHours(
      d,
      const TimeOfDay(hour: 8, minute: 0),
      TimeOfDay(hour: d == 'Sunday' ? 18 : 21, minute: 0),
      open: true,
    ),
];

enum QrStatus { none, pending, approved, rejected }

/// Admin-managed store categories (D26). A store picks up to 3.
final storeCategories = <String>[
  'Filipino',
  'Casual',
  'Fastfood',
  'BBQ',
  'Cafe',
  'Seafood',
  'Bakery',
  'Delicacies',
  'Coffee & Drinks',
  'Crafts',
  'Other',
];

/// MVP services (D20): Food, Express (parcel) and Pasalubong only.
enum StoreKind { food, pasalubong, parcel }

class Restaurant {
  final String id, name, cuisine, eta;
  final double rating;
  final Color tint;
  final IconData icon;
  final LatLng location;
  final List<MenuItem> menu;
  final StoreKind kind;
  final int reviews; // number of merchant reviews
  final double recommend; // share of customers who recommend (0..1)
  final String? photo;
  final String area;
  bool open;
  // Merchant-managed (prototype keeps them in memory).
  final hours = defaultHours();
  Uint8List? cover, logo; // uploaded WebP banner and logo
  /// Store categories (admin list, store picks up to 3).
  late final List<String> cats = [
    ...(const {
          'r1': ['Filipino', 'Casual'],
          'r2': ['BBQ', 'Filipino'],
          'r3': ['Fastfood'],
          'r4': ['Cafe'],
          'p1': ['Delicacies'],
          'p2': ['Coffee & Drinks'],
          'p3': ['Crafts'],
        }[id] ??
        const ['Other']),
  ];
  String get category => cats.isEmpty ? 'Other' : cats.join(' · ');
  // Large order deposit (merchant setting). Paid to the merchant's own account, not through Byahe365.
  bool depositOn = false;
  double depositMin = 1000; // order total that counts as a large order
  bool depositPct = true; // true = percent of total, false = fixed peso amount
  double depositValue = 30;
  Uint8List? depositQr; // uploaded WebP
  String? depositQrAsset; // sample QR
  String qrAccount = '';
  QrStatus qrStatus = QrStatus.none;
  bool get depositReady => depositOn && qrStatus == QrStatus.approved;
  double depositFor(double total) => !depositReady || total < depositMin
      ? 0
      : (depositPct
            ? (total * depositValue / 100).roundToDouble()
            : depositValue);
  String get depositRuleText => depositPct
      ? '${depositValue.toStringAsFixed(0)}%'
      : '₱${depositValue.toStringAsFixed(0)}';
  String get slug => name.toLowerCase().replaceAll(' ', '-');
  Restaurant(
    this.id,
    this.name,
    this.cuisine,
    this.rating,
    this.eta,
    this.tint,
    this.icon,
    this.location,
    this.menu, {
    this.open = true,
    this.kind = StoreKind.food,
    this.reviews = 0,
    this.recommend = 0.8,
    this.photo,
    this.area = 'Calapan City',
  });
}

/// Sample: Kusina ni Aling Nena asks a 30% deposit on orders of ₱1,000 or more.
List<Restaurant> _seedDeposit(List<Restaurant> rs) {
  rs.first
    ..depositOn = true
    ..depositMin = 1000
    ..depositPct = true
    ..depositValue = 30
    ..depositQrAsset = 'assets/brand/sample_qr.png'
    ..qrAccount = 'GCash · Nena R. · 0917 *** 4521'
    ..qrStatus = QrStatus.approved;
  return rs;
}

LatLng _node(int i, int j) => RoadNet.I.nodes[RoadNet.I.id(i, j)];

final homeAddress = SavedAddress(
  'Home',
  'Brgy. Lalud, Calapan City, Oriental Mindoro',
  _node(7, 1),
);
final addresses = <SavedAddress>[
  homeAddress,
  SavedAddress(
    'Office',
    'Brgy. Sto. Niño, Calapan City, Oriental Mindoro',
    _node(5, 6),
  ),
];

/// Extra places for Express pickup and drop-off (sample).
final expressPlaces = <SavedAddress>[
  ...addresses,
  SavedAddress(
    'Calapan Port',
    'Calapan Pier, Brgy. San Antonio, Calapan City',
    _node(0, 7),
  ),
  SavedAddress(
    'City Market',
    'Calapan Public Market, Brgy. Ibaba East',
    _node(3, 3),
  ),
  SavedAddress('Lito (friend)', 'Brgy. Tawiran, Calapan City', _node(8, 6)),
];

class SavedAddress {
  final String label, line;
  final LatLng pin;
  SavedAddress(this.label, this.line, this.pin);
}

final restaurants = _seedDeposit(<Restaurant>[
  Restaurant(
    'r1',
    'Kusina ni Aling Nena',
    'Filipino · Silog',
    4.8,
    '20–30 min',
    const Color(0xFFFFE2C2),
    Icons.rice_bowl,
    _node(1, 1),
    reviews: 214,
    recommend: 0.94,
    photo: 'assets/photos/food_lutong.jpg',
    [
      MenuItem('Tapsilog', 'Beef tapa, garlic rice, egg', 125, 'Silog Meals'),
      MenuItem('Longsilog', 'Sweet longganisa, rice, egg', 110, 'Silog Meals'),
      MenuItem('Bangsilog', 'Fried bangus, rice, egg', 135, 'Silog Meals'),
      MenuItem('Sinigang na Baboy', 'Pork in sour tamarind soup', 220, 'Ulam'),
      MenuItem('Pancit Canton', 'Good for 2', 160, 'Ulam'),
      MenuItem('Halo-halo', 'Shaved ice, leche flan, ube', 95, 'Dessert'),
    ],
  ),
  Restaurant(
    'r2',
    'Mindoro Grill House',
    'Ihaw-ihaw · BBQ',
    4.6,
    '25–35 min',
    const Color(0xFFDDF1EA),
    Icons.outdoor_grill,
    _node(2, 4),
    reviews: 132,
    recommend: 0.88,
    photo: 'assets/photos/food_inasal.jpg',
    [
      MenuItem('Pork BBQ (3 sticks)', 'With java rice', 150, 'Grill'),
      MenuItem('Chicken Inasal', 'Leg quarter, rice', 165, 'Grill'),
      MenuItem('Liempo', 'Grilled pork belly', 190, 'Grill'),
      MenuItem('Iced Tea', '16 oz', 45, 'Drinks'),
    ],
  ),
  Restaurant(
    'r3',
    'Calapan Pares Hub',
    'Pares · Mami',
    4.7,
    '15–25 min',
    const Color(0xFFFFF1DF),
    Icons.ramen_dining,
    _node(4, 2),
    reviews: 167,
    recommend: 0.91,
    photo: 'assets/photos/food_shawarma.jpg',
    [
      MenuItem('Beef Pares', 'With rice and soup', 120, 'Pares'),
      MenuItem('Pares Mami', 'Noodle soup', 130, 'Pares'),
      MenuItem('Lumpiang Shanghai', '10 pcs', 90, 'Sides'),
    ],
  ),
  Restaurant(
    'r4',
    'Bayside Coffee',
    'Coffee · Pastry',
    4.5,
    '20–30 min',
    const Color(0xFFE8F6F2),
    Icons.local_cafe,
    _node(3, 6),
    reviews: 58,
    recommend: 0.85,
    photo: 'assets/photos/food_jollibee.jpg',
    [
      MenuItem('Spanish Latte', '16 oz iced', 140, 'Coffee'),
      MenuItem('Ube Cheese Pandesal', '6 pcs', 120, 'Bread'),
      MenuItem('Ensaymada', 'Classic', 65, 'Bread'),
    ],
    open: false,
  ),
  Restaurant(
    'r5',
    'Lomi ni Kuya Ben',
    'Lomi · Silog',
    4.4,
    '20–30 min',
    const Color(0xFFFFE2C2),
    Icons.ramen_dining,
    _node(6, 3),
    reviews: 41,
    recommend: 0.82,
    photo: 'assets/photos/hero_food.jpg',
    [
      MenuItem('Special Lomi', 'Good for 2', 150, 'Lomi'),
      MenuItem('Chami', 'Sweet-style noodles', 120, 'Lomi'),
      MenuItem('Tosilog', 'Tocino, rice, egg', 110, 'Silog Meals'),
    ],
  ),
  // Pasalubong (souvenir) shops: same store flow as Food.
  Restaurant(
    'p1',
    'Mindoro Pasalubong Center',
    'Delicacies · Kakanin',
    4.8,
    '30–40 min',
    const Color(0xFFFFF1DF),
    Icons.cake,
    _node(2, 2),
    kind: StoreKind.pasalubong,
    reviews: 96,
    recommend: 0.93,
    [
      MenuItem('Suman sa Lihiya', 'Pack of 10, with latik', 120, 'Kakanin'),
      MenuItem('Bukayo', 'Coconut candy, 12 pcs', 85, 'Kakanin'),
      MenuItem('Uraro Cookies', 'Arrowroot cookies, 200 g', 110, 'Cookies'),
      MenuItem('Banana Chips', 'Sweet, 250 g', 75, 'Cookies'),
      MenuItem(
        'Pasalubong Box',
        'Suman, bukayo, uraro, chips',
        380,
        'Gift Boxes',
      ),
    ],
  ),
  Restaurant(
    'p2',
    'Kape at Kalamansi',
    'Coffee · Kalamansi',
    4.7,
    '30–40 min',
    const Color(0xFFE8F6F2),
    Icons.coffee,
    _node(5, 4),
    kind: StoreKind.pasalubong,
    reviews: 73,
    recommend: 0.9,
    [
      MenuItem('Mindoro Robusta Beans', 'Whole bean, 250 g', 260, 'Coffee'),
      MenuItem('Ground Barako Blend', 'Medium roast, 250 g', 220, 'Coffee'),
      MenuItem(
        'Kalamansi Juice Concentrate',
        '750 ml bottle',
        150,
        'Kalamansi',
      ),
      MenuItem('Kalamansi Muffins', 'Box of 6', 180, 'Kalamansi'),
    ],
  ),
  Restaurant(
    'p3',
    'Habi Calapan Crafts',
    'Woven crafts · Souvenirs',
    4.6,
    '35–45 min',
    const Color(0xFFFDE7D3),
    Icons.shopping_basket,
    _node(1, 5),
    kind: StoreKind.pasalubong,
    reviews: 38,
    recommend: 0.89,
    [
      MenuItem('Nito Woven Basket', 'Small, handmade', 350, 'Woven'),
      MenuItem('Buri Bag', 'Handwoven tote', 420, 'Woven'),
      MenuItem(
        'Ref Magnet Set',
        'Calapan and Puerto Galera, 4 pcs',
        120,
        'Souvenirs',
      ),
      MenuItem('Keychain', 'Wooden, laser-cut', 60, 'Souvenirs'),
    ],
  ),
]);

List<Restaurant> storesOf(StoreKind k) =>
    restaurants.where((r) => r.kind == k).toList();

class CartLine {
  final MenuItem item;
  int qty;
  bool unavailable = false; // merchant marked it "not available"
  CartLine(this.item, this.qty);
}

/// Customer's choice at checkout: what to do if an item is not available (Sherwin, Dec 18).
enum IfMissing { remove, call }

extension IfMissingX on IfMissing {
  String get label => this == IfMissing.remove ? 'Remove the item' : 'Call me';
  String get sub => this == IfMissing.remove
      ? 'Deliver the rest. The total goes down.'
      : 'The store calls you to agree on a swap or to remove it.';
}

class Cart extends ChangeNotifier {
  Restaurant? restaurant;
  final lines = <CartLine>[];
  SavedAddress address = homeAddress;
  String notes = '';
  IfMissing ifMissing = IfMissing.remove;

  int get count => lines.fold(0, (a, l) => a + l.qty);
  int qtyOf(MenuItem m) =>
      lines.where((l) => l.item == m).fold(0, (a, l) => a + l.qty);
  double get subtotal => lines.fold(0, (a, l) => a + l.qty * l.item.price);

  void add(Restaurant r, MenuItem m) {
    if (restaurant != null && restaurant!.id != r.id) lines.clear();
    restaurant = r;
    final i = lines.indexWhere((l) => l.item == m);
    i >= 0 ? lines[i].qty++ : lines.add(CartLine(m, 1));
    notifyListeners();
  }

  void dec(MenuItem m) {
    final i = lines.indexWhere((l) => l.item == m);
    if (i < 0) return;
    lines[i].qty--;
    if (lines[i].qty <= 0) lines.removeAt(i);
    if (lines.isEmpty) restaurant = null;
    notifyListeners();
  }

  void clear() {
    lines.clear();
    restaurant = null;
    notifyListeners();
  }

  void setAddress(SavedAddress a) {
    address = a;
    notifyListeners();
  }
}

final cart = Cart();

/// Order status names are the same as the current backend.
enum OrderStatus {
  pending,
  accepted,
  preparing,
  ready,
  assigned,
  pickedUp,
  delivered,
  cancelled,
}

extension OrderStatusX on OrderStatus {
  String get label => const {
    OrderStatus.pending: 'Waiting for restaurant',
    OrderStatus.accepted: 'Confirmed',
    OrderStatus.preparing: 'Preparing',
    OrderStatus.ready: 'Ready for pickup',
    OrderStatus.assigned: 'Rider assigned',
    OrderStatus.pickedUp: 'On the way',
    OrderStatus.delivered: 'Delivered',
    OrderStatus.cancelled: 'Cancelled',
  }[this]!;
}

/// Express (parcel) booking details.
class ParcelInfo {
  final SavedAddress pickup;
  final String size, description, recipient, phone, payer;
  final double sizeFee;
  ParcelInfo(
    this.pickup,
    this.size,
    this.sizeFee,
    this.description,
    this.recipient,
    this.phone,
    this.payer,
  );
}

class Order {
  final String code, customer;
  final Restaurant restaurant;
  final SavedAddress dropoff;
  final List<CartLine> lines;
  final RouteOption route;
  final double fee;
  final DateTime placed;
  OrderStatus status;
  String? rider;
  final ParcelInfo? parcel;
  IfMissing ifMissing = IfMissing.remove;
  // Large order deposit (D27).
  double deposit = 0; // 0 = not a large order
  Uint8List? depositProof;
  bool depositOk = false;
  DateTime? depositAsked;
  bool get needsDeposit => deposit > 0 && !depositOk;
  bool get proofWaiting => needsDeposit && depositProof != null;
  double get cashDue => total - (depositOk ? deposit : 0);

  /// Hand-off: the rider has the order. Chat moves from store↔customer to rider↔customer.
  bool get handedOff =>
      isParcel ||
      status == OrderStatus.pickedUp ||
      status == OrderStatus.delivered;
  bool get active =>
      status != OrderStatus.delivered && status != OrderStatus.cancelled;
  Order(
    this.code,
    this.customer,
    this.restaurant,
    this.dropoff,
    this.lines,
    this.route,
    this.fee,
    this.placed,
    this.status, {
    this.rider,
    this.parcel,
  });
  StoreKind get kind => restaurant.kind;
  bool get isParcel => parcel != null;
  String get title =>
      isParcel ? 'Express to ${dropoff.label}' : restaurant.name;
  String get pickupName => isParcel ? parcel!.pickup.label : restaurant.name;
  String get pickupLine =>
      isParcel ? parcel!.pickup.line : 'J.P. Rizal St., Calapan';
  double get subtotal =>
      lines.fold(0, (a, l) => l.unavailable ? a : a + l.qty * l.item.price);
  double get total => subtotal + fee;
  List<CartLine> get missing => lines.where((l) => l.unavailable).toList();
  int get ageMin => DateTime.now().difference(placed).inMinutes;
  bool get late => ageMin > 45 && status != OrderStatus.delivered;
  String get itemsText => isParcel
      ? '${parcel!.size} parcel · ${parcel!.description}'
      : lines
            .where((l) => !l.unavailable)
            .map((l) => '${l.qty}× ${l.item.name}')
            .join(', ');
}

Order makeOrder(
  String code,
  String customer,
  Restaurant r,
  SavedAddress to,
  List<CartLine> lines,
  int minAgo,
  OrderStatus s, {
  String? rider,
}) {
  final route = RoadNet.I.routes(r.location, to.pin).first;
  return Order(
    code,
    customer,
    r,
    to,
    lines,
    route,
    FareConfig.deliveryFee(route.km),
    DateTime.now().subtract(Duration(minutes: minAgo)),
    s,
    rider: rider,
  );
}

/// Builds an Express order. Pickup is a plain address, not a store.
Order makeParcel(
  String code,
  ParcelInfo p,
  SavedAddress to,
  RouteOption route,
  double fee, {
  int minAgo = 0,
  OrderStatus s = OrderStatus.pending,
  String customer = 'You',
}) {
  final from = Restaurant(
    'px',
    'Express pickup',
    'Parcel',
    0,
    '',
    BColors.mint,
    Icons.inventory_2,
    p.pickup.pin,
    const [],
    kind: StoreKind.parcel,
  );
  return Order(
    code,
    customer,
    from,
    to,
    const [],
    route,
    fee,
    DateTime.now().subtract(Duration(minutes: minAgo)),
    s,
    parcel: p,
  );
}

final _o2 = SavedAddress('Home', 'Brgy. Camilmil, Calapan City', _node(5, 5));
final _o3 = SavedAddress('Home', 'Brgy. Bayanan I, Calapan City', _node(0, 5));
final _o4 = SavedAddress('Work', 'Brgy. Ilaya, Calapan City', _node(8, 3));
final _o5 = SavedAddress('Home', 'Brgy. Guinobatan, Calapan City', _node(6, 0));

final liveOrders = <Order>[
  makeOrder(
    'BYH-24081',
    'Maria S.',
    restaurants[0],
    _o2,
    [CartLine(restaurants[0].menu[0], 2), CartLine(restaurants[0].menu[5], 1)],
    2,
    OrderStatus.pending,
  )..ifMissing = IfMissing.call,
  makeOrder(
    'BYH-24080',
    'Jose R.',
    restaurants[2],
    _o3,
    [CartLine(restaurants[2].menu[0], 1)],
    9,
    OrderStatus.preparing,
  ),
  makeOrder(
    'BYH-24079',
    'Ana L.',
    restaurants[1],
    _o4,
    [CartLine(restaurants[1].menu[1], 2)],
    18,
    OrderStatus.ready,
  ),
  makeOrder(
    'BYH-24078',
    'Paolo D.',
    restaurants[0],
    _o5,
    [CartLine(restaurants[0].menu[3], 1)],
    51,
    OrderStatus.pickedUp,
    rider: 'Ramon C.',
  ),
  makeOrder(
    'BYH-24077',
    'Liza M.',
    restaurants[2],
    _o2,
    [CartLine(restaurants[2].menu[1], 2)],
    27,
    OrderStatus.pickedUp,
    rider: 'Jun P.',
  ),
  makeOrder(
    'BYH-24076',
    'Grace T.',
    restaurants[5],
    _o3,
    [CartLine(restaurants[5].menu[4], 1)],
    12,
    OrderStatus.ready,
  ),
  _parcel(
    'EXP-5091',
    'Nico F.',
    expressPlaces[3],
    _o4,
    'Medium',
    20,
    'Box of clothes',
    'Joy F.',
    4,
    OrderStatus.pending,
  ),
];

Order _parcel(
  String code,
  String who,
  SavedAddress from,
  SavedAddress to,
  String size,
  double add,
  String what,
  String rcpt,
  int minAgo,
  OrderStatus s,
) {
  final route = RoadNet.I.routes(from.pin, to.pin).first;
  final info = ParcelInfo(
    from,
    size,
    add,
    what,
    rcpt,
    '0917 555 0199',
    'Sender',
  );
  return makeParcel(
    code,
    info,
    to,
    route,
    FareConfig.deliveryFee(route.km) + add,
    minAgo: minAgo,
    s: s,
    customer: who,
  );
}

final pastOrders = <Order>[
  makeOrder(
    'BYH-23990',
    'You',
    restaurants[0],
    homeAddress,
    [CartLine(restaurants[0].menu[0], 1)],
    60 * 26,
    OrderStatus.delivered,
    rider: 'Ramon C.',
  ),
  makeOrder(
    'BYH-23871',
    'You',
    restaurants[2],
    homeAddress,
    [CartLine(restaurants[2].menu[0], 2)],
    60 * 72,
    OrderStatus.delivered,
    rider: 'Jun P.',
  ),
  makeOrder(
    'BYH-23702',
    'You',
    restaurants[0],
    homeAddress,
    [CartLine(restaurants[0].menu[1], 2)],
    60 * 120,
    OrderStatus.delivered,
    rider: 'Carlo B.',
  ),
  makeOrder(
    'BYH-23655',
    'You',
    restaurants[0],
    homeAddress,
    [CartLine(restaurants[0].menu[3], 1)],
    60 * 170,
    OrderStatus.delivered,
    rider: 'Ramon C.',
  ),
  makeOrder(
    'BYH-23590',
    'You',
    restaurants[1],
    homeAddress,
    [CartLine(restaurants[1].menu[1], 1)],
    60 * 200,
    OrderStatus.delivered,
    rider: 'Jun P.',
  ),
];

/// Notification kinds match the React filter tabs (no Bookings: no tickets this sprint).
enum NoticeType { order, kyc, system }

class Notice {
  final String title, body, when;
  final NoticeType type;
  final bool today;
  bool read;
  Notice(
    this.title,
    this.body,
    this.when,
    this.type, {
    this.read = false,
    this.today = true,
  });
}

class Inbox extends ChangeNotifier {
  final items = <Notice>[
    Notice(
      'Your order is on the way',
      'Ramon C. picked up your order from Kusina ni Aling Nena.',
      '5m ago',
      NoticeType.order,
    ),
    Notice(
      'Order accepted',
      'Kusina ni Aling Nena accepted your order.',
      '20m ago',
      NoticeType.order,
    ),
    Notice(
      'KYC approved',
      'Your ID was approved.',
      'Yesterday',
      NoticeType.kyc,
      read: true,
      today: false,
    ),
  ];
  int get unread => items.where((n) => !n.read).length;
  void add(Notice n) {
    items.insert(0, n);
    notifyListeners();
  }

  void readAll() {
    for (final n in items) {
      n.read = true;
    }
    notifyListeners();
  }

  void read(Notice n) {
    n.read = true;
    notifyListeners();
  }
}

final inbox = Inbox();

class Rider {
  final String name, plate, city;
  String status; // online, delivering, offline
  final int today;
  Rider(this.name, this.plate, this.city, this.status, this.today);
}

final riders = <Rider>[
  Rider('Ramon C.', 'MC 4512', 'Calapan', 'delivering', 6),
  Rider('Jun P.', 'MC 8831', 'Calapan', 'delivering', 4),
  Rider('Carlo B.', 'MC 1209', 'Calapan', 'online', 3),
  Rider('Dennis V.', 'MC 7744', 'Calapan', 'online', 5),
  Rider('Mark T.', 'MC 3020', 'Calapan', 'offline', 0),
];

class KycCase {
  final String name, role, idType, submitted;
  String status;
  KycCase(this.name, this.role, this.idType, this.submitted, this.status);
}

final kycQueue = <KycCase>[
  KycCase(
    'Maria Santos',
    'customer',
    'PhilSys National ID',
    '10 min ago',
    'pending',
  ),
  KycCase(
    'Carlo Bautista',
    'delivery_rider',
    "Driver's License",
    '1 hr ago',
    'pending',
  ),
  KycCase('Liza Mendoza', 'customer', 'UMID', '3 hr ago', 'pending'),
  KycCase('Jose Reyes', 'customer', 'Passport', 'Yesterday', 'approved'),
];

class Application {
  final String name, type, detail, submitted;
  String status;
  Application(this.name, this.type, this.detail, this.submitted, this.status);
}

final applications = <Application>[
  Application(
    'Dennis Villanueva',
    'Delivery rider',
    'Motorcycle · MC 7744 · Calapan',
    'Today',
    'pending',
  ),
  Application(
    'Bayside Coffee',
    'Merchant',
    'Coffee shop · Brgy. Lalud',
    'Today',
    'pending',
  ),
  Application(
    'Kain Tayo Eatery',
    'Merchant',
    'Carinderia · Brgy. Ibaba',
    'Yesterday',
    'pending',
  ),
];

final hexGrid = const HexGrid();

// ---------------------------------------------------------------------------
// Homepage content (admin manages it) and food suggestions (D21).

class HeroSlide {
  final String image, label; // image = sample asset path; empty when uploaded
  final Uint8List? bytes; // uploaded WebP
  bool on;
  HeroSlide(this.image, this.label, {this.on = true, this.bytes});
}

Widget heroImage(HeroSlide h, {double? height, double? width}) =>
    h.bytes != null
    ? Image.memory(
        h.bytes!,
        key: ValueKey(h),
        height: height,
        width: width,
        fit: BoxFit.cover,
      )
    : Image.asset(
        h.image,
        key: ValueKey(h),
        height: height,
        width: width,
        fit: BoxFit.cover,
      );

class Deal {
  String tag, title, sub;
  final String service; // food, express, pasalubong
  final List<Color> colors;
  final String? image;
  bool on;
  Deal(
    this.tag,
    this.title,
    this.sub,
    this.service,
    this.colors, {
    this.image,
    this.on = true,
  });
}

enum FeaturedMode { auto, manual }

/// One factor of the suggestion score. Weight is 0..1 (admin slider).
class Factor {
  final String key, label;
  double weight;
  Factor(this.key, this.label, this.weight);
}

class Suggestion {
  final Restaurant r;
  final double score;
  final Map<String, double> parts; // normalized 0..1 per factor
  final List<String> reasons;
  Suggestion(this.r, this.score, this.parts, this.reasons);
}

class HomeContent extends ChangeNotifier {
  final heroes = <HeroSlide>[
    HeroSlide('assets/photos/hero_beach.jpg', 'Calapan beaches'),
    HeroSlide('assets/photos/hero_mountain.jpg', 'Mt. Halcon view'),
    HeroSlide('assets/photos/hero_food.jpg', 'Local food'),
  ];
  final deals = <Deal>[
    Deal(
      'FOOD DEALS',
      'Free Delivery Today',
      'On food orders above P350',
      'food',
      const [Color(0xFFB45309), BColors.orange],
      image: 'assets/photos/promo_food.jpg',
    ),
    Deal(
      'EXPRESS',
      'Send a Parcel from P49',
      'Same-day delivery in Calapan',
      'express',
      const [BColors.green, BColors.greenLight],
    ),
    Deal(
      'PASALUBONG',
      'Taste of Mindoro',
      'Suman, kalamansi and Mindoro coffee',
      'pasalubong',
      const [BColors.greenDark, Color(0xFFB45309)],
      image: 'assets/photos/hero_beach.jpg',
    ),
    Deal(
      'WEEKEND',
      'Silog Sale',
      '10% off silog meals on Sunday',
      'food',
      const [Color(0xFFB45309), BColors.orange],
      on: false,
    ),
  ];
  FeaturedMode mode = FeaturedMode.auto;
  final manual = <String>['r2', 'r3'];
  int maxFeatured = 4;
  final factors = <Factor>[
    Factor('orders', 'Previous orders', 0.35),
    Factor('recommend', 'Recommendations', 0.20),
    Factor('distance', 'Distance', 0.25),
    Factor('reviews', 'Merchant reviews', 0.20),
  ];

  List<HeroSlide> get liveHeroes => heroes.where((h) => h.on).toList();
  List<Deal> get liveDeals => deals.where((d) => d.on).toList();
  void changed() => notifyListeners();

  final _km = <String, double>{};
  double kmTo(Restaurant r, SavedAddress a) => _km.putIfAbsent(
    '${r.id}>${a.label}',
    () => RoadNet.I.routes(r.location, a.pin).first.km,
  );

  /// Scores open food stores for one customer.
  /// score = sum(weight x factor) / sum(weights). Each factor is 0..1:
  /// orders = past orders here / most past orders at one store,
  /// recommend = share of customers who recommend,
  /// distance = 1 - 0.9 x road km / farthest road km,
  /// reviews = Bayesian rating ((rating x n + 4.0 x 20) / (n + 20) - 3) / 2.
  List<Suggestion> ranked({SavedAddress? to}) {
    final at = to ?? homeAddress;
    final list = restaurants
        .where((r) => r.kind == StoreKind.food && r.open)
        .toList();
    final mine = <String, int>{};
    for (final o in pastOrders.where(
      (o) => o.customer == 'You' && !o.isParcel,
    )) {
      mine[o.restaurant.id] = (mine[o.restaurant.id] ?? 0) + 1;
    }
    final maxOrders = mine.values.fold(1, (a, b) => a > b ? a : b);
    final maxKm = list
        .map((r) => kmTo(r, at))
        .fold(0.1, (a, b) => a > b ? a : b);
    final wsum = factors.fold(0.0, (a, f) => a + f.weight);
    final out = <Suggestion>[];
    for (final r in list) {
      final n = mine[r.id] ?? 0;
      final km = kmTo(r, at);
      final bayes = (r.rating * r.reviews + 4.0 * 20) / (r.reviews + 20);
      final parts = {
        'orders': n / maxOrders,
        'recommend': r.recommend,
        'distance': 1 - km / maxKm * 0.9,
        'reviews': ((bayes - 3) / 2).clamp(0.0, 1.0),
      };
      final score = wsum == 0
          ? 0.0
          : factors.fold(0.0, (a, f) => a + f.weight * parts[f.key]!) / wsum;
      final text = {
        'orders': n > 0 ? 'You ordered $n×' : 'New for you',
        'recommend': '${(r.recommend * 100).round()}% recommend',
        'distance': '${km.toStringAsFixed(1)} km away',
        'reviews': '${r.rating} ★ (${r.reviews})',
      };
      final top = [...factors]
        ..sort(
          (a, b) =>
              (b.weight * parts[b.key]!).compareTo(a.weight * parts[a.key]!),
        );
      out.add(
        Suggestion(r, score, parts, [
          for (final f in top.take(2)) text[f.key]!,
        ]),
      );
    }
    out.sort((a, b) => b.score.compareTo(a.score));
    return out;
  }

  List<Suggestion> featured({SavedAddress? to}) {
    final all = ranked(to: to);
    if (mode == FeaturedMode.auto) return all.take(maxFeatured).toList();
    return [
      for (final id in manual)
        ...all
            .where((s) => s.r.id == id)
            .map(
              (s) => Suggestion(s.r, s.score, s.parts, [
                'Featured',
                s.reasons.first,
              ]),
            ),
    ];
  }
}

final homeContent = HomeContent();
