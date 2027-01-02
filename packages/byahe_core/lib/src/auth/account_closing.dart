import 'package:byahe_core/src/auth/app_role.dart';
import 'package:meta/meta.dart';

/// What a person deletes: one partner role, or everything.
enum ClosingScope {
  account('account'),
  rider('delivery_rider'),
  merchant('merchant');

  const ClosingScope(this.wire);

  final String wire;

  static ClosingScope fromWire(Object? value) =>
      values.firstWhere((s) => s.wire == value, orElse: () => account);

  /// The scope that closes only [role], or null (customer, staff).
  static ClosingScope? ofRole(AppRole? role) => switch (role) {
    AppRole.deliveryRider => rider,
    AppRole.merchant => merchant,
    _ => null,
  };
}

/// A deletion that waits for its erase date. Until then it can be undone.
@immutable
class AccountClosing {
  const AccountClosing({
    required this.scope,
    required this.eraseOn,
    this.cashOwedCentavos = 0,
  });

  factory AccountClosing.fromJson(Map<String, dynamic> j) => AccountClosing(
    scope: ClosingScope.fromWire(j['scope']),
    eraseOn: DateTime.parse(j['erase_on'] as String),
    cashOwedCentavos: (j['cash_owed_centavos'] as num?)?.toInt() ?? 0,
  );

  final ClosingScope scope;
  final DateTime eraseOn;

  /// Company cash a rider still holds; erasing waits for it.
  final int cashOwedCentavos;

  /// "Jan 28, 2027" in Manila time.
  String get eraseDate {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final d = eraseOn.toUtc().add(const Duration(hours: 8));
    return '${months[d.month - 1]} ${d.day}, ${d.year}';
  }
}
