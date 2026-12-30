import 'package:byahe_core/src/backend/backend.dart';
import 'package:byahe_core/src/errors/app_failure.dart';
import 'package:byahe_core/src/money/money.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meta/meta.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum ServiceKind { food, pasalubong, express }

enum ParcelSize { small, medium, large }

/// A server-made delivery fee. Orders send [id]; the app never sends a fee.
@immutable
class FeeQuote {
  const FeeQuote({
    required this.id,
    required this.fee,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.expiresAt,
    required this.polyline6,
    this.bookingFee = Money.zero,
    this.convenienceFee = Money.zero,
    DateTime? receivedAt,
  }) : _receivedAt = receivedAt; // ignore: prefer_initializing_formals, a private named parameter is not allowed.

  /// [receivedAt] is the phone's time when the answer came (default now).
  factory FeeQuote.fromJson(Map<String, dynamic> j, {DateTime? receivedAt}) =>
      FeeQuote(
        id: j['quote_id'] as String,
        fee: Money(j['fee_centavos'] as int),
        distanceMeters: j['distance_m'] as int,
        durationSeconds: j['duration_s'] as int,
        expiresAt: DateTime.parse(j['expires_at'] as String),
        polyline6: j['polyline6'] as String,
        bookingFee: Money(j['booking_fee_centavos'] as int? ?? 0),
        convenienceFee: Money(j['convenience_fee_centavos'] as int? ?? 0),
        receivedAt: receivedAt ?? DateTime.now(),
      );

  final String id;

  /// The delivery fee. All of it goes to the rider.
  final Money fee;

  /// Byahe365's two fixed fees on every delivery (B365-097).
  final Money bookingFee;
  final Money convenienceFee;

  /// Everything the customer pays for the trip.
  Money get total => fee + bookingFee + convenienceFee;
  final int distanceMeters;
  final int durationSeconds;
  final DateTime expiresAt;
  final String polyline6;
  final DateTime? _receivedAt;

  /// Quotes last 10 minutes on the server. The phone keeps a quote for 9
  /// minutes from when it ARRIVED, so a phone clock that is wrong cannot
  /// make every quote look expired (Sherwin, Dec 22: checkout kept saying
  /// the fee changed). The server still has the last word.
  static const localLife = Duration(minutes: 9);

  double get km => distanceMeters / 1000;
  bool isExpired(DateTime now) {
    final got = _receivedAt;
    return got == null
        ? !now.isBefore(expiresAt)
        : !now.isBefore(got.add(localLife));
  }
}

abstract interface class QuoteRepository {
  Future<FeeQuote> create({
    required ServiceKind service,
    required ({double lat, double lng}) pickup,
    required ({double lat, double lng}) dropoff,
    ParcelSize size = ParcelSize.small,
  });
}

class SupabaseQuoteRepository implements QuoteRepository {
  SupabaseQuoteRepository(this._client);
  final SupabaseClient _client;

  @override
  Future<FeeQuote> create({
    required ServiceKind service,
    required ({double lat, double lng}) pickup,
    required ({double lat, double lng}) dropoff,
    ParcelSize size = ParcelSize.small,
  }) async {
    try {
      final res = await _client.functions.invoke(
        'quote-create',
        body: {
          'service': service.name,
          'size': size.name,
          'pickup': {'lat': pickup.lat, 'lng': pickup.lng},
          'dropoff': {'lat': dropoff.lat, 'lng': dropoff.lng},
        },
      );
      return FeeQuote.fromJson(res.data as Map<String, dynamic>);
    } on FunctionException catch (e) {
      if (e.status == 401) throw const AuthFailure();
      final details = e.details;
      final error = details is Map ? details['error'] : null;
      final message = error is Map ? error['message'] : null;
      final code = error is Map ? error['code'] : null;
      if (message is String &&
          (e.status < 500 || code == 'routing_not_configured')) {
        // routing_not_configured: road maps (OSRM) are not live yet. Say so
        // plainly; never guess a fare from straight-line distance.
        throw RejectedFailure(message, code: code is String ? code : null);
      }
      throw const NetworkFailure(
        'Delivery fee check is busy. Try again in a minute.',
      );
    }
  }
}

final quoteRepositoryProvider = Provider<QuoteRepository>(
  (ref) => SupabaseQuoteRepository(ref.watch(supabaseClientProvider)),
);
