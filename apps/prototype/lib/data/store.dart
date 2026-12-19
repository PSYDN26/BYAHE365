import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import 'mock.dart';

// Store categories (admin-managed) and merchant store settings. SAMPLE data.

/// Admin keeps one list per store kind. A store picks 1 to [maxPerStore].
class StoreCategories extends ChangeNotifier {
  static const maxPerStore = 3;
  final food = <String>['Filipino', 'Fastfood', 'Cafe', 'Casual', 'BBQ', 'Seafood', 'Other'];
  final gift = <String>['Delicacies', 'Handicrafts', 'Sweets'];

  List<String> of(ShopKind k) => k == ShopKind.pasalubong ? gift : food;

  String? add(ShopKind k, String name) {
    final n = name.trim();
    final list = of(k);
    if (n.isEmpty) return 'Type a name.';
    if (list.any((c) => c.toLowerCase() == n.toLowerCase())) return '"$n" is already in the list.';
    list.add(n);
    notifyListeners();
    return null;
  }

  String? rename(ShopKind k, String old, String name) {
    final n = name.trim();
    final list = of(k);
    if (n.isEmpty) return 'Type a name.';
    if (n != old && list.any((c) => c.toLowerCase() == n.toLowerCase())) return '"$n" is already in the list.';
    list[list.indexOf(old)] = n;
    for (final r in restaurants.where((r) => r.kind == k)) {
      r.categories = [for (final c in r.categories) c == old ? n : c];
    }
    notifyListeners();
    return null;
  }

  /// Removes the category from the list and from every store that used it.
  void remove(ShopKind k, String name) {
    of(k).remove(name);
    for (final r in restaurants.where((r) => r.kind == k)) {
      r.categories = r.categories.where((c) => c != name).toList();
    }
    notifyListeners();
  }

  int storesUsing(ShopKind k, String name) => restaurants.where((r) => r.kind == k && r.categories.contains(name)).length;

  /// Merchant side: tick or untick one category. Returns an error text when the store is at the limit.
  String? toggle(Restaurant r, String name) {
    if (r.categories.contains(name)) {
      if (r.categories.length == 1) return 'Keep at least 1 category.';
      r.categories = r.categories.where((c) => c != name).toList();
    } else {
      if (r.categories.length >= maxPerStore) return 'Up to $maxPerStore categories only.';
      r.categories = [...r.categories, name];
    }
    notifyListeners();
    return null;
  }
}

final storeCategories = StoreCategories();

enum DepositType { percent, fixed }

enum PayChannel { gcash, maya, bank }

extension PayChannelX on PayChannel {
  String get label => const {PayChannel.gcash: 'GCash', PayChannel.maya: 'Maya', PayChannel.bank: 'Bank (InstaPay)'}[this]!;
}

/// Merchant settings for large cash orders and the official deposit account.
class StoreSettings extends ChangeNotifier {
  bool largeOrderOn;
  double largeOrderAmount;
  DepositType depositType;
  double depositValue;
  String accountName;
  PayChannel channel;

  /// The merchant uploaded the QR of its official payment account (sample QR in the prototype).
  bool qrUploaded;

  StoreSettings({
    this.largeOrderOn = false,
    this.largeOrderAmount = 1500,
    this.depositType = DepositType.percent,
    this.depositValue = 30,
    this.accountName = '',
    this.channel = PayChannel.gcash,
    this.qrUploaded = false,
  });

  /// The deposit can only be asked for when the QR is up.
  bool get active => largeOrderOn && qrUploaded && depositValue > 0;

  bool isLarge(double itemsTotal) => active && itemsTotal >= largeOrderAmount;

  /// Deposit for an order with this items total. Rounded to whole pesos, never more than the total.
  double depositFor(double itemsTotal) {
    final d = depositType == DepositType.percent ? (itemsTotal * depositValue / 100).roundToDouble() : depositValue;
    return d.clamp(0, itemsTotal).toDouble();
  }

  String get depositText => depositType == DepositType.percent ? '${depositValue.toStringAsFixed(0)}%' : peso(depositValue);

  void changed() => notifyListeners();
}

final _settings = <String, StoreSettings>{
  // Kusina ni Aling Nena: the sample merchant has the deposit rule on.
  'r1': StoreSettings(largeOrderOn: true, largeOrderAmount: 1500, depositValue: 30, accountName: 'NENA R. RAMOS', qrUploaded: true),
};

StoreSettings settingsOf(Restaurant r) => _settings.putIfAbsent(r.id, StoreSettings.new);

/// Sets the deposit on a new cash order when its items total reaches the store's large-order amount.
/// The rule uses the items total only (the delivery fee goes to the rider, not the store).
void applyLargeOrderRule(Order o) {
  if (o.isParcel) return;
  final s = settingsOf(o.restaurant);
  if (!s.isLarge(o.subtotal)) return;
  o.deposit = s.depositFor(o.subtotal);
}

/// The prototype runs the deposit timers faster so they can be tried: 1 minute here is [demoMinute].
const demoMinute = Duration(seconds: 6);
const depositReminderEvery = 5; // minutes
const depositCancelAfter = 30; // minutes

/// One merchant account; each device picks a mode after login.
/// POS: tablet or computer, split screen. FOH: phone for chat, calls and deposits.
/// Phone: a merchant with only one phone does everything on it.
enum MerchantMode { pos, foh, phone }

extension MerchantModeX on MerchantMode {
  String get label => const {MerchantMode.pos: 'POS mode', MerchantMode.foh: 'FOH mode', MerchantMode.phone: 'Phone only'}[this]!;

  /// Only FOH (and a phone-only merchant) makes and receives calls and sends chat messages.
  bool get talks => this != MerchantMode.pos;
}

final merchantMode = ValueNotifier<MerchantMode>(MerchantMode.phone);
