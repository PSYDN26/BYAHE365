import 'package:meta/meta.dart';

/// Philippine mobile number in E.164 form, `+639XXXXXXXXX`.
///
/// Accepts `09XXXXXXXXX`, `9XXXXXXXXX`, `639XXXXXXXXX` and `+63 9XX XXX XXXX`.
@immutable
class PhoneNumber {
  const PhoneNumber._(this.e164);

  /// Returns null when the text is not a PH mobile number.
  static PhoneNumber? tryParse(String input) {
    final digits = input.replaceAll(RegExp(r'\D'), '');
    final national = switch (digits.length) {
      12 when digits.startsWith('639') => digits.substring(2),
      11 when digits.startsWith('09') => digits.substring(1),
      10 when digits.startsWith('9') => digits,
      _ => null,
    };
    return national == null ? null : PhoneNumber._('+63$national');
  }

  final String e164;

  /// Shown to users: `0917 123 4567`.
  String get display {
    final n = '0${e164.substring(3)}';
    return '${n.substring(0, 4)} ${n.substring(4, 7)} ${n.substring(7)}';
  }

  @override
  bool operator ==(Object other) => other is PhoneNumber && other.e164 == e164;

  @override
  int get hashCode => e164.hashCode;

  @override
  String toString() => e164;
}
