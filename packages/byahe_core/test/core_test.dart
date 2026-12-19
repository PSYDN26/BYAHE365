import 'package:byahe_core/byahe_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Money', () {
    test('formats pesos and centavos', () {
      expect(const Money(123450).format(), '₱1,234.50');
      expect(const Money.pesos(1000000).format(), '₱1,000,000');
      expect(const Money(-5).format(), '-₱0.05');
    });

    test('percent rounds half up in basis points', () {
      expect(const Money(1000).percent(1250), const Money(125));
      expect(const Money(5).percent(1000), const Money(1)); // 0.5 -> 1
      expect(const Money(-5).percent(1000), const Money(-1));
    });

    test('adds and compares', () {
      expect(const Money(100) + const Money(50), const Money(150));
      expect(const Money(1).compareTo(const Money(2)), lessThan(0));
    });
  });

  group('IdempotencyKey', () {
    test('generates unique UUIDv7 keys', () {
      final a = IdempotencyKey.generate();
      final b = IdempotencyKey.generate();
      expect(a, isNot(b));
      expect(a.value[14], '7');
      expect(a.toHeader().keys.single, 'Idempotency-Key');
    });

    test('parse round-trips and rejects junk', () {
      final a = IdempotencyKey.generate();
      expect(IdempotencyKey.parse(a.value.toUpperCase()), a);
      expect(() => IdempotencyKey.parse('nope'), throwsFormatException);
    });
  });

  test('AppEnv without values has no backend', () {
    const env = AppEnv(
      stage: Stage.dev,
      supabaseUrl: '',
      supabasePublishableKey: '',
    );
    expect(env.hasBackend, isFalse);
  });
}
