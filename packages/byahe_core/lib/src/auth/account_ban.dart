import 'package:byahe_core/src/auth/app_role.dart';
import 'package:meta/meta.dart';

/// What a ban closes: one partner role, or everything (B365-077).
enum BanScope {
  rider('delivery_rider', 'Rider'),
  merchant('merchant', 'Store owner'),
  account('account', 'Everything');

  const BanScope(this.wire, this.label);

  final String wire;
  final String label;

  static BanScope fromWire(Object? value) =>
      values.firstWhere((s) => s.wire == value, orElse: () => account);

  /// The scope that closes only [role], or null (customer, staff).
  static BanScope? ofRole(AppRole? role) => switch (role) {
    AppRole.deliveryRider => rider,
    AppRole.merchant => merchant,
    _ => null,
  };
}

/// Why. The banned person sees [label], so keep it plain and fair.
enum BanReason {
  fraud('fraud', 'Fraud or a scam'),
  fakeOrders('fake_orders', 'Fake orders or orders not paid'),
  fakeDocuments('fake_documents', 'Fake or wrong documents'),
  cash('cash_not_returned', 'Cash not handed in'),
  conduct('unsafe_conduct', 'Rude, threatening or unsafe behavior'),
  foodSafety('food_safety', 'Food safety problem'),
  repeated('repeated_violations', 'Broke the rules more than once'),
  other('other', 'Broke the Byahe365 rules');

  const BanReason(this.wire, this.label);

  final String wire;
  final String label;

  static BanReason fromWire(Object? value) =>
      values.firstWhere((r) => r.wire == value, orElse: () => other);
}

/// A running ban of the signed-in person (`core.my_bans`).
@immutable
class AccountBan {
  const AccountBan({
    required this.id,
    required this.scope,
    required this.reason,
    this.endsAt,
    this.appealed = false,
    this.cashOwedCentavos = 0,
  });

  factory AccountBan.fromJson(Map<String, dynamic> j) => AccountBan(
    id: (j['id'] as num).toInt(),
    scope: BanScope.fromWire(j['scope']),
    reason: BanReason.fromWire(j['reason']),
    endsAt: DateTime.tryParse(j['ends_at'] as String? ?? ''),
    appealed: j['appealed'] == true,
    cashOwedCentavos: (j['cash_owed_centavos'] as num?)?.toInt() ?? 0,
  );

  final int id;
  final BanScope scope;
  final BanReason reason;

  /// Null = no end date.
  final DateTime? endsAt;

  /// The person already asked for a review (once per ban).
  final bool appealed;

  /// Company cash a banned rider still holds.
  final int cashOwedCentavos;
}

/// "Jan 28, 2027, 3:05 PM" in Manila time.
String manilaDateTime(DateTime t) {
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  final d = t.toUtc().add(const Duration(hours: 8));
  final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final minute = d.minute.toString().padLeft(2, '0');
  return '${months[d.month - 1]} ${d.day}, ${d.year}, '
      '$hour:$minute ${d.hour < 12 ? 'AM' : 'PM'}';
}
