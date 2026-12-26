import 'package:byahe_core/byahe_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meta/meta.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The suggested road route of an order (the cheapest route the fee was
/// quoted on) and whether the rider confirmed it (B365-034, D17, D22).
@immutable
class OrderRoute {
  const OrderRoute({
    required this.polyline6,
    required this.distanceM,
    this.confirmedAt,
    this.offRouteSince,
  });

  factory OrderRoute.fromRow(Map<String, dynamic> r) => OrderRoute(
    polyline6: (r['polyline6'] as String?) ?? '',
    distanceM: (r['distance_m'] as num).toInt(),
    confirmedAt: r['confirmed_at'] == null
        ? null
        : DateTime.parse(r['confirmed_at'] as String),
    offRouteSince: r['off_route_since'] == null
        ? null
        : DateTime.parse(r['off_route_since'] as String),
  );

  final String polyline6;
  final int distanceM;
  final DateTime? confirmedAt;
  final DateTime? offRouteSince;

  bool get confirmed => confirmedAt != null;
}

/// Distance from the rider's last shared position to the route.
/// `off` is null when there is nothing to compare yet.
typedef RouteCheck = ({bool? off, int? meters});

abstract interface class OrderRouteRepository {
  Future<OrderRoute?> route(String orderId);
  Future<void> confirm(String orderId);
  Future<RouteCheck> check(String orderId);
}

class SupabaseOrderRouteRepository implements OrderRouteRepository {
  SupabaseOrderRouteRepository(this._client);
  final SupabaseClient _client;

  SupabaseQuerySchema get _food => _client.schema('food');

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on PostgrestException catch (e) {
      throw switch (e.message) {
        'not_your_job' => const RejectedFailure('This is not your job.'),
        'job_not_active' => const RejectedFailure(
          'The route can only be confirmed before pick-up.',
        ),
        _ => const UnexpectedFailure('Could not load the route.'),
      };
    } on AuthException {
      throw const AuthFailure();
    } on Exception {
      throw const NetworkFailure();
    }
  }

  @override
  Future<OrderRoute?> route(String orderId) => _guard(() async {
    final rows = await _food.rpc<List<dynamic>>(
      'order_route',
      params: {'p_order': orderId},
    );
    if (rows.isEmpty) return null;
    return OrderRoute.fromRow(Map<String, dynamic>.from(rows.first as Map));
  });

  @override
  Future<void> confirm(String orderId) => _guard(
    () => _food.rpc<void>('rider_confirm_route', params: {'p_order': orderId}),
  );

  @override
  Future<RouteCheck> check(String orderId) => _guard(() async {
    final r = await _food.rpc<Map<String, dynamic>>(
      'rider_route_check',
      params: {'p_order': orderId},
    );
    return (off: r['off'] as bool?, meters: (r['meters'] as num?)?.toInt());
  });
}

final orderRouteRepositoryProvider = Provider<OrderRouteRepository>(
  (ref) => SupabaseOrderRouteRepository(ref.watch(supabaseClientProvider)),
);

// ignore: specify_nonobvious_property_types, Riverpod 3 has no public family type name.
final orderRouteProvider = FutureProvider.family<OrderRoute?, String>(
  (ref, orderId) => ref.watch(orderRouteRepositoryProvider).route(orderId),
);
