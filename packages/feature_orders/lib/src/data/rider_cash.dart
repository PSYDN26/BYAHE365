import 'package:byahe_core/byahe_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meta/meta.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Cash a rider holds for Byahe365 (B365-031): collected at the door minus
/// the rider's own pay, minus what staff recorded as handed in.
@immutable
class RiderCash {
  const RiderCash({required this.owed, required this.limit, this.lastRemitAt});

  factory RiderCash.fromJson(Map<String, dynamic> j) => RiderCash(
    owed: Money((j['owed_centavos'] as num).toInt()),
    limit: Money((j['limit_centavos'] as num).toInt()),
    lastRemitAt: j['last_remit_at'] == null
        ? null
        : DateTime.parse(j['last_remit_at'] as String),
  );

  final Money owed;
  final Money limit;
  final DateTime? lastRemitAt;

  /// At or above the limit: no new job with cash to collect.
  bool get overLimit => owed.centavos >= limit.centavos;

  /// 0..1 share of the limit used, for the progress bar.
  double get used =>
      limit.centavos == 0 ? 1 : (owed.centavos / limit.centavos).clamp(0, 1);
}

abstract interface class RiderCashRepository {
  Future<RiderCash> mine();
}

class SupabaseRiderCashRepository implements RiderCashRepository {
  SupabaseRiderCashRepository(this._client);
  final SupabaseClient _client;

  @override
  Future<RiderCash> mine() async {
    try {
      final r = await _client
          .schema('food')
          .rpc<Map<String, dynamic>>('my_cash');
      return RiderCash.fromJson(r);
    } on PostgrestException {
      throw const UnexpectedFailure('Could not load your cash.');
    } on AuthException {
      throw const AuthFailure();
    } on Exception {
      throw const NetworkFailure();
    }
  }
}

final riderCashRepositoryProvider = Provider<RiderCashRepository>(
  (ref) => SupabaseRiderCashRepository(ref.watch(supabaseClientProvider)),
);

final riderCashProvider = FutureProvider<RiderCash>(
  (ref) => ref.watch(riderCashRepositoryProvider).mine(),
);
