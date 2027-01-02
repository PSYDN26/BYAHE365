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

  test('AppEnv allows local http only outside prod', () {
    AppEnv env(Stage stage, String url) => AppEnv(
      stage: stage,
      supabaseUrl: url,
      supabasePublishableKey: 'sb_publishable_x',
    );
    expect(env(Stage.dev, 'http://127.0.0.1:54321').hasBackend, isTrue);
    expect(env(Stage.staging, 'http://localhost:54321').hasBackend, isTrue);
    expect(env(Stage.prod, 'http://127.0.0.1:54321').hasBackend, isFalse);
    expect(env(Stage.dev, 'http://example.com').hasBackend, isFalse);
    expect(env(Stage.dev, 'http://127.0.0.1.evil.com').hasBackend, isFalse);
    expect(env(Stage.prod, 'https://x.supabase.co').hasBackend, isTrue);
  });

  test('FeeQuote reads the server answer', () {
    final q = FeeQuote.fromJson(const {
      'quote_id': 'q1',
      'fee_centavos': 6300,
      'distance_m': 3100,
      'duration_s': 480,
      'expires_at': '2026-12-19T12:10:00Z',
      'polyline6': 'abc',
    });
    expect(q.fee.format(), '₱63');
    expect(q.total, q.fee, reason: 'an old quote has no fixed fees');
    final now = FeeQuote.fromJson(const {
      'quote_id': 'q2',
      'fee_centavos': 6300,
      'booking_fee_centavos': 500,
      'convenience_fee_centavos': 700,
      'distance_m': 3100,
      'duration_s': 480,
      'expires_at': '2026-12-19T12:10:00Z',
      'polyline6': 'abc',
    });
    expect(now.total, const Money(7500));
    expect(q.km, 3.1);
    expect(q.isExpired(DateTime.now()), isFalse);
  });

  test('FeeQuote age comes from the phone, not its clock vs the server', () {
    // Phone clock 2 hours ahead of the server: still a fresh quote.
    final got = DateTime.utc(2026, 12, 19, 14);
    final q = FeeQuote.fromJson(const {
      'quote_id': 'q1',
      'fee_centavos': 6300,
      'distance_m': 3100,
      'duration_s': 480,
      'expires_at': '2026-12-19T12:10:00Z',
      'polyline6': 'abc',
    }, receivedAt: got);
    expect(q.isExpired(got.add(const Duration(minutes: 5))), isFalse);
    expect(q.isExpired(got.add(const Duration(minutes: 9))), isTrue);
  });
}
