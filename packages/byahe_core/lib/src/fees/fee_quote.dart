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
  });

  factory FeeQuote.fromJson(Map<String, dynamic> j) => FeeQuote(
    id: j['quote_id'] as String,
    fee: Money(j['fee_centavos'] as int),
    distanceMeters: j['distance_m'] as int,
    durationSeconds: j['duration_s'] as int,
    expiresAt: DateTime.parse(j['expires_at'] as String),
    polyline6: j['polyline6'] as String,
  );

  final String id;
  final Money fee;
  final int distanceMeters;
  final int durationSeconds;
  final DateTime expiresAt;
  final String polyline6;

  double get km => distanceMeters / 1000;
  bool isExpired(DateTime now) => !now.isBefore(expiresAt);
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
