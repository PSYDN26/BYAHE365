import 'package:meta/meta.dart';

/// Philippine peso amount, stored as whole centavos (never double).
@immutable
class Money implements Comparable<Money> {
  const Money(this.centavos);

  /// From whole pesos, for constants and tests.
  const Money.pesos(int pesos) : centavos = pesos * 100;

  static const zero = Money(0);

  final int centavos;

  Money operator +(Money other) => Money(centavos + other.centavos);
  Money operator -(Money other) => Money(centavos - other.centavos);
  Money operator *(int times) => Money(centavos * times);
  bool get isNegative => centavos < 0;

  /// Percentage in basis points (1% = 100 bp), rounded half up.
  Money percent(int basisPoints) {
    final raw = centavos * basisPoints;
    final rounded = (raw.abs() + 5000) ~/ 10000;
    return Money(raw < 0 ? -rounded : rounded);
  }

  /// "₱1,234" or "₱1,234.50".
  String format() {
    final abs = centavos.abs();
    final whole = (abs ~/ 100).toString().replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+$)'),
      (m) => '${m[1]},',
    );
    final cents = abs % 100;
    final tail = cents == 0 ? '' : '.${cents.toString().padLeft(2, '0')}';
    return '${centavos < 0 ? '-' : ''}₱$whole$tail';
  }

  @override
  int compareTo(Money other) => centavos.compareTo(other.centavos);

  @override
  bool operator ==(Object other) =>
      other is Money && other.centavos == centavos;

  @override
  int get hashCode => centavos.hashCode;

  @override
  String toString() => format();
}
