import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_maps/byahe_maps.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Place search for the pin picker (ENH-003): `core.search_places`, our own
/// index from OpenStreetMap. No paid map API. Private saved addresses are
/// never part of it.
final placeSearchProvider = Provider<PlaceSearcher>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return (query, near) async {
    try {
      final rows = await client
          .schema('core')
          .rpc<List<dynamic>>(
            'search_places',
            params: {
              'p_query': query,
              'p_lat': near.latitude,
              'p_lng': near.longitude,
              'p_limit': 8,
            },
          );
      return [
        for (final r in rows.whereType<Map<String, dynamic>>())
          PlaceHit.fromRow(r),
      ];
    } on Exception catch (_) {
      throw const NetworkFailure();
    }
  };
});
