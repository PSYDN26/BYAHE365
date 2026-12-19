import 'package:material_ui/material_ui.dart';
import 'package:latlong2/latlong.dart';

import '../core/theme.dart';
import '../geo/geo.dart';
import '../geo/roads.dart';

// All data here is SAMPLE data for the prototype.

class MenuItem {
  final String name, desc, category;
  final double price;
  bool available;
  MenuItem(this.name, this.desc, this.price, this.category, {this.available = true});
}

/// The three live services. Food and Pasalubong use the same shop / cart / order flow;
/// Express is a parcel booking (no shop).
enum ShopKind { food, pasalubong, express }

extension ShopKindX on ShopKind {
  String get label => const {ShopKind.food: 'Food', ShopKind.pasalubong: 'Pasalubong', ShopKind.express: 'Express'}[this]!;

  /// What the customer sees for the seller ("restaurant" / "shop").
  String get seller => this == ShopKind.food ? 'restaurant' : 'shop';
}

class Restaurant {
  final String id, name, cuisine, eta;
  final double rating;
  final Color tint;
  final IconData icon;
  final LatLng location;
  final List<MenuItem> menu;
  final ShopKind kind;
  final String? photo;
  final String street, blurb;

  /// Number of customer reviews behind [rating].
  final int reviews;

  /// Share of customers who said they would recommend this merchant (0..1).
  final double recommend;
  final String? categoryName;
  bool open;
  String get category => categoryName ?? const {'r1': 'Casual', 'r2': 'BBQ', 'r3': 'Fastfood', 'r4': 'Cafe'}[id] ?? 'Other';

  /// Store categories (1 to 3), picked by the merchant from the admin list.
  late List<String> categories = id == 'r1' ? ['Filipino', 'Casual'] : [category];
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
    this.kind = ShopKind.food,
    this.photo,
    this.reviews = 0,
    this.recommend = 0,
    this.street = 'J.P. Rizal St., Calapan',
    this.blurb = 'Home-style Filipino meals in Calapan.',
    this.categoryName,
  });
}

LatLng _node(int i, int j) => RoadNet.I.nodes[RoadNet.I.id(i, j)];

final homeAddress = SavedAddress('Home', 'Brgy. Lalud, Calapan City, Oriental Mindoro', _node(7, 1));
final addresses = <SavedAddress>[homeAddress, SavedAddress('Office', 'Brgy. Sto. Niño, Calapan City, Oriental Mindoro', _node(5, 6))];

class SavedAddress {
  final String label, line;
  final LatLng pin;
  SavedAddress(this.label, this.line, this.pin);
}

/// Drop-off / pick-up places for Express besides the saved addresses.
final expressPlaces = <SavedAddress>[
  SavedAddress('Calapan Port', 'Calapan Port Terminal, Brgy. San Antonio, Calapan City', _node(8, 0)),
  SavedAddress('Public Market', 'Calapan Public Market, Brgy. Ibaba East, Calapan City', _node(4, 3)),
  SavedAddress('City Hall', 'Calapan City Hall, Brgy. Guinobatan, Calapan City', _node(6, 0)),
  SavedAddress('Provincial Hospital', 'Oriental Mindoro Provincial Hospital, Brgy. Sto. Niño, Calapan City', _node(2, 6)),
];

final restaurants = <Restaurant>[
  Restaurant(
    'r1',
    'Kusina ni Aling Nena',
    'Filipino · Silog',
    4.8,
    '20–30 min',
    const Color(0xFFFFE2C2),
    Icons.rice_bowl,
    _node(1, 1),
    [
      MenuItem('Tapsilog', 'Beef tapa, garlic rice, egg', 125, 'Silog Meals'),
      MenuItem('Longsilog', 'Sweet longganisa, rice, egg', 110, 'Silog Meals'),
      MenuItem('Bangsilog', 'Fried bangus, rice, egg', 135, 'Silog Meals'),
      MenuItem('Sinigang na Baboy', 'Pork in sour tamarind soup', 220, 'Ulam'),
      MenuItem('Pancit Canton', 'Good for 2', 160, 'Ulam'),
      MenuItem('Halo-halo', 'Shaved ice, leche flan, ube', 95, 'Dessert'),
    ],
    photo: 'assets/photos/food_lutong.jpg',
    reviews: 412,
    recommend: 0.94,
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
    [
      MenuItem('Pork BBQ (3 sticks)', 'With java rice', 150, 'Grill'),
      MenuItem('Chicken Inasal', 'Leg quarter, rice', 165, 'Grill'),
      MenuItem('Liempo', 'Grilled pork belly', 190, 'Grill'),
      MenuItem('Iced Tea', '16 oz', 45, 'Drinks'),
    ],
    photo: 'assets/photos/food_inasal.jpg',
    reviews: 236,
    recommend: 0.88,
    blurb: 'Charcoal-grilled ihaw-ihaw, cooked to order.',
  ),
  Restaurant(
    'r3',
    'Calapan Pares Hub',
    'Pares · Mami',
    4.7,
    '15–25 min',
    BColors.cream,
    Icons.ramen_dining,
    _node(4, 2),
    [
      MenuItem('Beef Pares', 'With rice and soup', 120, 'Pares'),
      MenuItem('Pares Mami', 'Noodle soup', 130, 'Pares'),
      MenuItem('Lumpiang Shanghai', '10 pcs', 90, 'Sides'),
    ],
    reviews: 298,
    recommend: 0.91,
    blurb: 'Beef pares and mami, open late.',
  ),
  Restaurant(
    'r4',
    'Bayside Coffee',
    'Coffee · Pastry',
    4.5,
    '20–30 min',
    BColors.mint,
    Icons.local_cafe,
    _node(3, 6),
    [
      MenuItem('Spanish Latte', '16 oz iced', 140, 'Coffee'),
      MenuItem('Ube Cheese Pandesal', '6 pcs', 120, 'Bread'),
      MenuItem('Ensaymada', 'Classic', 65, 'Bread'),
    ],
    open: false,
    photo: 'assets/photos/hero_food.jpg',
    reviews: 87,
    recommend: 0.82,
    blurb: 'Coffee and fresh bread by the bay.',
  ),
  Restaurant(
    'r5',
    'Lalud Shawarma Corner',
    'Middle East · Wraps',
    4.4,
    '15–20 min',
    const Color(0xFFFFF4E5),
    Icons.kebab_dining,
    _node(6, 1),
    [
      MenuItem('Beef Shawarma Wrap', 'Garlic sauce, pickles', 99, 'Wraps'),
      MenuItem('Shawarma Rice', 'With java rice and salad', 129, 'Rice Meals'),
      MenuItem('Fries', 'Regular', 55, 'Sides'),
    ],
    categoryName: 'Other',
    photo: 'assets/photos/food_shawarma.jpg',
    reviews: 154,
    recommend: 0.79,
    blurb: 'Quick wraps and rice meals near Lalud.',
  ),
  Restaurant(
    'r6',
    'Baybayin Seafood Grill',
    'Seafood · Grill',
    4.9,
    '30–40 min',
    const Color(0xFFE3F2FD),
    Icons.set_meal,
    _node(8, 2),
    [
      MenuItem('Grilled Pusit', 'Squid, soy-calamansi', 240, 'Seafood'),
      MenuItem('Sinigang na Hipon', 'Shrimp in tamarind soup', 260, 'Seafood'),
      MenuItem('Garlic Rice', 'Cup', 30, 'Rice'),
    ],
    categoryName: 'Seafood',
    reviews: 61,
    recommend: 0.96,
    blurb: 'Fresh catch from Calapan Bay.',
  ),
  // Pasalubong (souvenir) shops. Same order flow as food.
  Restaurant(
    'p1',
    'Mindoro Pasalubong Center',
    'Delicacies · Snacks',
    4.8,
    'Same day',
    BColors.cream,
    Icons.card_giftcard,
    _node(4, 4),
    [
      MenuItem('Calamansi Concentrate', '500 ml bottle, Oriental Mindoro calamansi', 160, 'Calamansi'),
      MenuItem('Calamansi Muffins', 'Box of 6', 180, 'Calamansi'),
      MenuItem('Suman sa Lihiya', '10 pcs, with latik', 150, 'Kakanin'),
      MenuItem('Kalamay', 'Coconut and brown sugar, 1 tub', 120, 'Kakanin'),
      MenuItem('Banana Chips', '250 g', 85, 'Snacks'),
      MenuItem('Dried Mangoes', '200 g', 140, 'Snacks'),
    ],
    kind: ShopKind.pasalubong,
    categoryName: 'Delicacies',
    reviews: 203,
    recommend: 0.93,
    street: 'Brgy. Ibaba East, Calapan',
    blurb: 'Mindoro favorites, packed for travel.',
  ),
  Restaurant(
    'p2',
    'Mangyan Crafts Store',
    'Handicrafts · Souvenirs',
    4.9,
    'Same day',
    const Color(0xFFEDE7DD),
    Icons.shopping_basket,
    _node(5, 6),
    [
      MenuItem('Handwoven Nito Basket', 'Small, made by Mangyan weavers', 450, 'Weaves'),
      MenuItem('Buri Placemats', 'Set of 4', 320, 'Weaves'),
      MenuItem('Beaded Bracelet', 'Traditional pattern', 120, 'Accessories'),
      MenuItem('Ambahan Bamboo Keychain', 'Carved script', 90, 'Accessories'),
      MenuItem('Mindoro Ref Magnet', 'Tamaraw design', 60, 'Souvenirs'),
    ],
    kind: ShopKind.pasalubong,
    categoryName: 'Handicrafts',
    reviews: 118,
    recommend: 0.97,
    street: 'Brgy. Sto. Niño, Calapan',
    blurb: 'Handmade crafts. Part of each sale goes to the weavers.',
  ),
  Restaurant(
    'p3',
    'Lola Pilar Bakeshop',
    'Breads · Sweets',
    4.6,
    'Same day',
    const Color(0xFFFFE8D6),
    Icons.bakery_dining,
    _node(2, 2),
    [
      MenuItem('Uraro Cookies', 'Arrowroot cookies, 1 pack', 110, 'Cookies'),
      MenuItem('Pianono', 'Rolled sponge cake', 95, 'Cakes'),
      MenuItem('Tablea Tsokolate', '10 tablets', 130, 'Sweets'),
      MenuItem('Yema Spread', '1 jar', 120, 'Sweets'),
    ],
    kind: ShopKind.pasalubong,
    categoryName: 'Sweets',
    reviews: 76,
    recommend: 0.89,
    street: 'Brgy. Lumangbayan, Calapan',
    blurb: 'Old family recipes, baked every morning.',
  ),
];

List<Restaurant> shopsOf(ShopKind k) => restaurants.where((r) => r.kind == k).toList();

class CartLine {
  final MenuItem item;
  int qty;

  /// Set by the merchant when the item is out. Not charged.
  bool unavailable = false;
  CartLine(this.item, this.qty);
}

enum DepositState { none, waiting, proofSent, confirmed, expired }

/// What the customer wants if the merchant is out of an item (ticked at checkout).
enum IfUnavailable { remove, call }

extension IfUnavailableX on IfUnavailable {
  String get label => this == IfUnavailable.remove ? 'Remove the item and continue' : 'Call me first';
  String get sub => this == IfUnavailable.remove
      ? 'The shop removes it and you pay only for the rest.'
      : 'The shop calls you through the app (number hidden) before changing your order.';
}

class Cart extends ChangeNotifier {
  Restaurant? restaurant;
  final lines = <CartLine>[];
  SavedAddress address = homeAddress;
  String notes = '';
  IfUnavailable ifUnavailable = IfUnavailable.remove;

  void setIfUnavailable(IfUnavailable v) {
    ifUnavailable = v;
    notifyListeners();
  }

  int get count => lines.fold(0, (a, l) => a + l.qty);
  int qtyOf(MenuItem m) => lines.where((l) => l.item == m).fold(0, (a, l) => a + l.qty);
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
enum OrderStatus { pending, accepted, preparing, ready, assigned, pickedUp, delivered, cancelled }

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

/// Express parcel details. Cash only: the sender pays at pickup or the recipient pays on delivery.
class ParcelDetails {
  final SavedAddress pickup;
  final ParcelSize size;
  final String item, recipient, phone, note;
  final bool recipientPays;
  ParcelDetails(this.pickup, this.size, this.item, this.recipient, this.phone, {this.recipientPays = false, this.note = ''});
}

enum ParcelSize { small, medium, large }

extension ParcelSizeX on ParcelSize {
  String get label => const {ParcelSize.small: 'Small', ParcelSize.medium: 'Medium', ParcelSize.large: 'Large'}[this]!;
  String get hint => const {
    ParcelSize.small: 'Fits in a pouch · up to 3 kg',
    ParcelSize.medium: 'Shoebox size · up to 8 kg',
    ParcelSize.large: 'Fits on the rider\'s rack · up to 20 kg',
  }[this]!;
}

class Order {
  final String code, customer;

  /// The seller. For Express this is a stand-in for the pickup point.
  final Restaurant restaurant;
  final SavedAddress dropoff;
  final List<CartLine> lines;
  final RouteOption route;
  final double fee;
  final DateTime placed;
  final ParcelDetails? parcel;
  OrderStatus status;
  String? rider;
  IfUnavailable ifUnavailable = IfUnavailable.remove;

  /// Large-order deposit the customer must send to the merchant's QR before the shop prepares. 0 = none.
  double deposit = 0;
  DepositState depositState = DepositState.none;
  DateTime? depositAskedAt;

  /// POS: someone opened this order. New orders blink until then.
  /// A new order counts as acknowledged only when the shop accepts it (Sherwin, 2026-12-18).
  /// Until then it blinks in the merchant order list.
  bool get merchantSeen => status != OrderStatus.pending;

  /// Paid deposits are taken off the cash due at delivery.
  double get depositPaid => depositState == DepositState.confirmed ? deposit : 0;
  bool get waitingDeposit => depositState == DepositState.waiting || depositState == DepositState.proofSent;
  Order(this.code, this.customer, this.restaurant, this.dropoff, this.lines, this.route, this.fee, this.placed, this.status, {this.rider, this.parcel});
  ShopKind get kind => restaurant.kind;
  bool get isParcel => parcel != null;
  /// Only items the shop has; unavailable ones are not charged.
  double get subtotal => lines.where((l) => !l.unavailable).fold(0, (a, l) => a + l.qty * l.item.price);
  List<CartLine> get removed => lines.where((l) => l.unavailable).toList();
  double get total => subtotal + fee;
  int get ageMin => DateTime.now().difference(placed).inMinutes;
  bool get late => ageMin > 45 && status != OrderStatus.delivered;
  String get itemsText => isParcel ? '${parcel!.size.label} parcel · ${parcel!.item}' : lines.map((l) => '${l.qty}× ${l.item.name}').join(', ');
  String get pickupLine => isParcel ? parcel!.pickup.line : restaurant.street;
  String get title => isParcel ? 'Express to ${parcel!.recipient}' : restaurant.name;

  /// Cash the rider collects at drop-off. Zero when the sender paid at pickup.
  double get cashAtDrop => isParcel && !parcel!.recipientPays ? 0 : total - depositPaid;

  /// Rider earning for a road route of [km].
  double riderFee(double km) => isParcel ? FareConfig.parcelFee(km, parcel!.size.index) : FareConfig.deliveryFee(km);

  /// Status text for the customer, worded for the service.
  String get statusText => switch ((kind, status)) {
    (ShopKind.express, OrderStatus.pending) => 'Finding a rider',
    (ShopKind.express, OrderStatus.pickedUp) => 'Parcel on the way',
    (ShopKind.pasalubong, OrderStatus.pending) => 'Waiting for shop',
    (ShopKind.pasalubong, OrderStatus.preparing) => 'Packing',
    _ => status.label,
  };
}

Order makeOrder(String code, String customer, Restaurant r, SavedAddress to, List<CartLine> lines, int minAgo, OrderStatus s, {String? rider}) {
  final route = RoadNet.I.routes(r.location, to.pin).first;
  return Order(code, customer, r, to, lines, route, FareConfig.deliveryFee(route.km), DateTime.now().subtract(Duration(minutes: minAgo)), s, rider: rider);
}

Order makeParcelOrder(String code, String customer, ParcelDetails p, SavedAddress to, int minAgo, OrderStatus s, {String? rider}) {
  final pickup = Restaurant(
    'x-$code',
    'Pickup · ${p.pickup.label}',
    'Express',
    0,
    '',
    BColors.mint,
    Icons.inventory_2,
    p.pickup.pin,
    const [],
    kind: ShopKind.express,
    street: p.pickup.line,
  );
  final route = RoadNet.I.routes(p.pickup.pin, to.pin).first;
  return Order(
    code,
    customer,
    pickup,
    to,
    const [],
    route,
    FareConfig.parcelFee(route.km, p.size.index),
    DateTime.now().subtract(Duration(minutes: minAgo)),
    s,
    rider: rider,
    parcel: p,
  );
}

final _o2 = SavedAddress('Home', 'Brgy. Camilmil, Calapan City', _node(5, 5));
final _o3 = SavedAddress('Home', 'Brgy. Bayanan I, Calapan City', _node(0, 5));
final _o4 = SavedAddress('Work', 'Brgy. Ilaya, Calapan City', _node(8, 3));
final _o5 = SavedAddress('Home', 'Brgy. Guinobatan, Calapan City', _node(6, 0));

final liveOrders = <Order>[
  // Large cash order: the customer already sent proof of the 30% deposit (see ChatHub.seed).
  makeOrder('BYH-24083', 'Grace T.', restaurants[0], _o4, [CartLine(restaurants[0].menu[0], 12), CartLine(restaurants[0].menu[1], 4)], 4, OrderStatus.pending)
    ..deposit = 582,
  makeOrder('BYH-24081', 'Maria S.', restaurants[0], _o2, [CartLine(restaurants[0].menu[0], 2), CartLine(restaurants[0].menu[5], 1)], 2, OrderStatus.pending),
  makeOrder('BYH-24080', 'Jose R.', restaurants[2], _o3, [CartLine(restaurants[2].menu[0], 1)], 9, OrderStatus.preparing),
  makeOrder('BYH-24079', 'Ana L.', restaurants[1], _o4, [CartLine(restaurants[1].menu[1], 2)], 18, OrderStatus.ready),
  makeOrder('BYH-24078', 'Paolo D.', restaurants[0], _o5, [CartLine(restaurants[0].menu[3], 1)], 51, OrderStatus.pickedUp, rider: 'Ramon C.'),
  makeOrder('BYH-24077', 'Liza M.', restaurants[2], _o2, [CartLine(restaurants[2].menu[1], 2)], 27, OrderStatus.pickedUp, rider: 'Jun P.'),
  makeParcelOrder(
    'BYX-24076',
    'Carmen P.',
    ParcelDetails(_o3, ParcelSize.small, 'Documents', 'Rey P.', '0918 222 3344', recipientPays: true),
    expressPlaces[1],
    4,
    OrderStatus.ready,
  ),
  makeOrder('BYP-24075', 'Tess G.', _shop('p1'), _o5, [CartLine(_shop('p1').menu[0], 2), CartLine(_shop('p1').menu[2], 1)], 12, OrderStatus.preparing),
];

Restaurant _shop(String id) => restaurants.firstWhere((r) => r.id == id);

final pastOrders = <Order>[
  makeOrder('BYH-23990', 'You', restaurants[0], homeAddress, [CartLine(restaurants[0].menu[0], 1)], 60 * 26, OrderStatus.delivered, rider: 'Ramon C.'),
  makeParcelOrder(
    'BYX-23920',
    'You',
    ParcelDetails(homeAddress, ParcelSize.medium, 'Clothes', 'Lito D.', '0917 555 0101'),
    expressPlaces[0],
    60 * 50,
    OrderStatus.delivered,
    rider: 'Carlo B.',
  ),
  makeOrder('BYH-23871', 'You', restaurants[2], homeAddress, [CartLine(restaurants[2].menu[0], 2)], 60 * 72, OrderStatus.delivered, rider: 'Jun P.'),
  makeOrder('BYP-23802', 'You', _shop('p2'), homeAddress, [CartLine(_shop('p2').menu[0], 1)], 60 * 120, OrderStatus.delivered, rider: 'Dennis V.'),
  makeOrder('BYH-23760', 'You', restaurants[0], homeAddress, [CartLine(restaurants[0].menu[3], 1)], 60 * 150, OrderStatus.delivered, rider: 'Ramon C.'),
];

/// Notification kinds match the React filter tabs (no Bookings: no tickets this sprint).
enum NoticeType { order, kyc, system }

class Notice {
  final String title, body, when;
  final NoticeType type;
  final bool today;
  bool read;
  Notice(this.title, this.body, this.when, this.type, {this.read = false, this.today = true});
}

class Inbox extends ChangeNotifier {
  final items = <Notice>[
    Notice('Your order is on the way', 'Ramon C. picked up your order from Kusina ni Aling Nena.', '5m ago', NoticeType.order),
    Notice('Order accepted', 'Kusina ni Aling Nena accepted your order.', '20m ago', NoticeType.order),
    Notice('KYC approved', 'Your ID was approved.', 'Yesterday', NoticeType.kyc, read: true, today: false),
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
  KycCase('Maria Santos', 'customer', 'PhilSys National ID', '10 min ago', 'pending'),
  KycCase('Carlo Bautista', 'delivery_rider', "Driver's License", '1 hr ago', 'pending'),
  KycCase('Liza Mendoza', 'customer', 'UMID', '3 hr ago', 'pending'),
  KycCase('Jose Reyes', 'customer', 'Passport', 'Yesterday', 'approved'),
];

class Application {
  final String name, type, detail, submitted;
  String status;
  Application(this.name, this.type, this.detail, this.submitted, this.status);
}

final applications = <Application>[
  Application('Dennis Villanueva', 'Delivery rider', 'Motorcycle · MC 7744 · Calapan', 'Today', 'pending'),
  Application('Bayside Coffee', 'Merchant', 'Coffee shop · Brgy. Lalud', 'Today', 'pending'),
  Application('Kain Tayo Eatery', 'Merchant', 'Carinderia · Brgy. Ibaba', 'Yesterday', 'pending'),
];

final hexGrid = const HexGrid();
