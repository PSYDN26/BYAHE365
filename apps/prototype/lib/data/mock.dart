import 'package:material_ui/material_ui.dart';
import 'package:latlong2/latlong.dart';

import '../geo/geo.dart';
import '../geo/roads.dart';

// All data here is SAMPLE data for the prototype.

class MenuItem {
  final String name, desc, category;
  final double price;
  bool available;
  MenuItem(this.name, this.desc, this.price, this.category, {this.available = true});
}

class Restaurant {
  final String id, name, cuisine, eta;
  final double rating;
  final Color tint;
  final IconData icon;
  final LatLng location;
  final List<MenuItem> menu;
  bool open;
  String get category => const {'r1': 'Casual', 'r2': 'Bbq', 'r3': 'Fastfood', 'r4': 'Cafe'}[id] ?? 'Other';
  String get slug => name.toLowerCase().replaceAll(' ', '-');
  Restaurant(this.id, this.name, this.cuisine, this.rating, this.eta, this.tint, this.icon, this.location, this.menu, {this.open = true});
}

LatLng _node(int i, int j) => RoadNet.I.nodes[RoadNet.I.id(i, j)];

final homeAddress = SavedAddress('Home', 'Brgy. Lalud, Calapan City, Oriental Mindoro', _node(7, 1));
final addresses = <SavedAddress>[homeAddress, SavedAddress('Office', 'Brgy. Sto. Niño, Calapan City, Oriental Mindoro', _node(5, 6))];

class SavedAddress {
  final String label, line;
  final LatLng pin;
  SavedAddress(this.label, this.line, this.pin);
}

final restaurants = <Restaurant>[
  Restaurant('r1', 'Kusina ni Aling Nena', 'Filipino · Silog', 4.8, '20–30 min', const Color(0xFFFFE2C2), Icons.rice_bowl, _node(1, 1), [
    MenuItem('Tapsilog', 'Beef tapa, garlic rice, egg', 125, 'Silog Meals'),
    MenuItem('Longsilog', 'Sweet longganisa, rice, egg', 110, 'Silog Meals'),
    MenuItem('Bangsilog', 'Fried bangus, rice, egg', 135, 'Silog Meals'),
    MenuItem('Sinigang na Baboy', 'Pork in sour tamarind soup', 220, 'Ulam'),
    MenuItem('Pancit Canton', 'Good for 2', 160, 'Ulam'),
    MenuItem('Halo-halo', 'Shaved ice, leche flan, ube', 95, 'Dessert'),
  ]),
  Restaurant('r2', 'Mindoro Grill House', 'Ihaw-ihaw · BBQ', 4.6, '25–35 min', const Color(0xFFDDF1EA), Icons.outdoor_grill, _node(2, 4), [
    MenuItem('Pork BBQ (3 sticks)', 'With java rice', 150, 'Grill'),
    MenuItem('Chicken Inasal', 'Leg quarter, rice', 165, 'Grill'),
    MenuItem('Liempo', 'Grilled pork belly', 190, 'Grill'),
    MenuItem('Iced Tea', '16 oz', 45, 'Drinks'),
  ]),
  Restaurant('r3', 'Calapan Pares Hub', 'Pares · Mami', 4.7, '15–25 min', const Color(0xFFFFF1DF), Icons.ramen_dining, _node(4, 2), [
    MenuItem('Beef Pares', 'With rice and soup', 120, 'Pares'),
    MenuItem('Pares Mami', 'Noodle soup', 130, 'Pares'),
    MenuItem('Lumpiang Shanghai', '10 pcs', 90, 'Sides'),
  ]),
  Restaurant('r4', 'Bayside Coffee', 'Coffee · Pastry', 4.5, '20–30 min', const Color(0xFFE8F6F2), Icons.local_cafe, _node(3, 6), [
    MenuItem('Spanish Latte', '16 oz iced', 140, 'Coffee'),
    MenuItem('Ube Cheese Pandesal', '6 pcs', 120, 'Bread'),
    MenuItem('Ensaymada', 'Classic', 65, 'Bread'),
  ], open: false),
];

class CartLine {
  final MenuItem item;
  int qty;
  CartLine(this.item, this.qty);
}

class Cart extends ChangeNotifier {
  Restaurant? restaurant;
  final lines = <CartLine>[];
  SavedAddress address = homeAddress;
  String notes = '';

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
  Order(this.code, this.customer, this.restaurant, this.dropoff, this.lines, this.route, this.fee, this.placed, this.status, {this.rider});
  double get subtotal => lines.fold(0, (a, l) => a + l.qty * l.item.price);
  double get total => subtotal + fee;
  int get ageMin => DateTime.now().difference(placed).inMinutes;
  bool get late => ageMin > 45 && status != OrderStatus.delivered;
  String get itemsText => lines.map((l) => '${l.qty}× ${l.item.name}').join(', ');
}

Order makeOrder(String code, String customer, Restaurant r, SavedAddress to, List<CartLine> lines, int minAgo, OrderStatus s, {String? rider}) {
  final route = RoadNet.I.routes(r.location, to.pin).first;
  return Order(code, customer, r, to, lines, route, FareConfig.deliveryFee(route.km), DateTime.now().subtract(Duration(minutes: minAgo)), s, rider: rider);
}

final _o2 = SavedAddress('Home', 'Brgy. Camilmil, Calapan City', _node(5, 5));
final _o3 = SavedAddress('Home', 'Brgy. Bayanan I, Calapan City', _node(0, 5));
final _o4 = SavedAddress('Work', 'Brgy. Ilaya, Calapan City', _node(8, 3));
final _o5 = SavedAddress('Home', 'Brgy. Guinobatan, Calapan City', _node(6, 0));

final liveOrders = <Order>[
  makeOrder('BYH-24081', 'Maria S.', restaurants[0], _o2, [CartLine(restaurants[0].menu[0], 2), CartLine(restaurants[0].menu[5], 1)], 2, OrderStatus.pending),
  makeOrder('BYH-24080', 'Jose R.', restaurants[2], _o3, [CartLine(restaurants[2].menu[0], 1)], 9, OrderStatus.preparing),
  makeOrder('BYH-24079', 'Ana L.', restaurants[1], _o4, [CartLine(restaurants[1].menu[1], 2)], 18, OrderStatus.ready),
  makeOrder('BYH-24078', 'Paolo D.', restaurants[0], _o5, [CartLine(restaurants[0].menu[3], 1)], 51, OrderStatus.pickedUp, rider: 'Ramon C.'),
  makeOrder('BYH-24077', 'Liza M.', restaurants[2], _o2, [CartLine(restaurants[2].menu[1], 2)], 27, OrderStatus.pickedUp, rider: 'Jun P.'),
];

final pastOrders = <Order>[
  makeOrder('BYH-23990', 'You', restaurants[0], homeAddress, [CartLine(restaurants[0].menu[0], 1)], 60 * 26, OrderStatus.delivered, rider: 'Ramon C.'),
  makeOrder('BYH-23871', 'You', restaurants[2], homeAddress, [CartLine(restaurants[2].menu[0], 2)], 60 * 72, OrderStatus.delivered, rider: 'Jun P.'),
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
