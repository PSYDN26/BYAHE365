import 'package:byahe_core/byahe_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Store ratings (B365-036): one per delivered store order.
abstract interface class RatingRepository {
  /// Stars the signed-in customer gave this order, or null.
  Future<int?> myStars(String orderId);

  Future<void> rate(String orderId, int stars, {String? note});
}

class SupabaseRatingRepository implements RatingRepository {
  SupabaseRatingRepository(this._client);
  final SupabaseClient _client;

  SupabaseQuerySchema get _food => _client.schema('food');

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on PostgrestException catch (e) {
      throw switch (e.message) {
        'already_rated' => const RejectedFailure(
          'You already rated this order.',
        ),
        'too_late' => const RejectedFailure(
          'Ratings close 7 days after delivery.',
        ),
        'own_store' => const RejectedFailure(
          'You cannot rate your own store.',
        ),
        'cannot_rate' => const RejectedFailure(
          'You can rate a store order after it is delivered.',
        ),
        _ => const UnexpectedFailure('Could not save your rating.'),
      };
    } on AuthException {
      throw const AuthFailure();
    } on Exception {
      throw const NetworkFailure();
    }
  }

  @override
  Future<int?> myStars(String orderId) => _guard(() async {
    final r = await _food
        .from('store_ratings')
        .select('stars')
        .eq('order_id', orderId)
        .maybeSingle();
    return (r?['stars'] as num?)?.toInt();
  });

  @override
  Future<void> rate(String orderId, int stars, {String? note}) => _guard(
    () => _food.rpc<void>(
      'rate_order',
      params: {'p_order': orderId, 'p_stars': stars, 'p_note': note},
    ),
  );
}

final ratingRepositoryProvider = Provider<RatingRepository>(
  (ref) => SupabaseRatingRepository(ref.watch(supabaseClientProvider)),
);

// ignore: specify_nonobvious_property_types, Riverpod 3 has no public family type name.
final myRatingProvider = FutureProvider.family<int?, String>(
  (ref, orderId) => ref.watch(ratingRepositoryProvider).myStars(orderId),
);
