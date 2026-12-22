import 'dart:typed_data';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_maps/byahe_maps.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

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

/// Categories people can suggest (same list as `core.place_category_ok`).
const placeCategories = <String, String>{
  'restaurant': 'Restaurant',
  'fast_food': 'Fast food',
  'cafe': 'Café',
  'bakery': 'Bakery',
  'eatery': 'Carinderia / eatery',
  'sari_sari': 'Sari-sari store',
  'convenience': 'Convenience store',
  'market': 'Market',
  'supermarket': 'Supermarket',
  'pharmacy': 'Pharmacy',
  'hospital': 'Hospital',
  'clinic': 'Clinic',
  'school': 'School',
  'church': 'Church',
  'mosque': 'Mosque',
  'government': 'Government office',
  'barangay_hall': 'Barangay hall',
  'police': 'Police station',
  'bank': 'Bank',
  'atm': 'ATM',
  'fuel': 'Gas station',
  'terminal': 'Terminal',
  'port': 'Port',
  'hotel': 'Hotel',
  'resort': 'Resort',
  'tourist_spot': 'Tourist spot',
  'park': 'Park',
  'landmark': 'Landmark',
  'shop': 'Shop',
  'office': 'Office',
  'other': 'Other',
};

/// Reasons for reporting a place (same list as `core.place_reports`).
const placeReportReasons = <String, String>{
  'closed': 'Closed for good',
  'wrong_location': 'Wrong location',
  'wrong_name': 'Wrong name',
  'duplicate': 'Listed twice',
  'private_home': 'It is a private home',
  'other': 'Something else',
};

/// Community places (ENH-004): suggestions and reports.
class PlaceSuggestionRepository {
  PlaceSuggestionRepository(this._client);
  final SupabaseClient _client;

  static AppFailure _map(PostgrestException e) => switch (e.message) {
    'private_details' => const RejectedFailure(
      'Please remove phone numbers, house or lot numbers and names of '
      'private homes. Only public places can be suggested.',
    ),
    'bad_name' => const RejectedFailure('Please type the place name.'),
    'bad_category' => const RejectedFailure('Please pick a type of place.'),
    'outside_service_area' => const RejectedFailure(
      'This spot is outside our service area.',
    ),
    'daily_limit' => const RejectedFailure(
      'You reached 10 suggestions today. Please try again tomorrow.',
    ),
    'bad_photo' => const RejectedFailure(
      'The photo did not upload. Please try again.',
    ),
    'not_active' => const RejectedFailure(
      'Your account must be active to do this.',
    ),
    'not_found' => const RejectedFailure('This place is no longer listed.'),
    _ => const NetworkFailure(),
  };

  /// Sends a suggestion. [photo] is uploaded first (private bucket).
  Future<void> suggest({
    required String name,
    required String category,
    required LatLng at,
    String? landmark,
    ({Uint8List bytes, String mimeType})? photo,
    LatLng? gps,
  }) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw const AuthFailure();
    try {
      String? path;
      if (photo != null) {
        final ext = photo.mimeType == 'image/jpeg' ? 'jpg' : 'webp';
        path = '$uid/place-${const Uuid().v4()}.$ext';
        await _client.storage
            .from('place-photos')
            .uploadBinary(
              path,
              photo.bytes,
              fileOptions: FileOptions(contentType: photo.mimeType),
            );
      }
      await _client
          .schema('core')
          .rpc<void>(
            'suggest_place',
            params: {
              'p_name': name.trim(),
              'p_category': category,
              'p_lat': at.latitude,
              'p_lng': at.longitude,
              'p_landmark': landmark?.trim(),
              'p_photo_path': path,
              'p_gps_lat': gps?.latitude,
              'p_gps_lng': gps?.longitude,
            },
          );
    } on PostgrestException catch (e) {
      throw _map(e);
    } on StorageException catch (_) {
      throw const RejectedFailure(
        'The photo did not upload. Please try again.',
      );
    } on Exception catch (_) {
      throw const NetworkFailure();
    }
  }

  Future<void> report(PlaceHit hit, String reason, {String? note}) async {
    try {
      await _client
          .schema('core')
          .rpc<void>(
            'report_place',
            params: {
              'p_source': hit.source,
              'p_place_id': hit.id,
              'p_reason': reason,
              'p_note': note,
            },
          );
    } on PostgrestException catch (e) {
      throw _map(e);
    } on Exception catch (_) {
      throw const NetworkFailure();
    }
  }
}

final placeSuggestionRepositoryProvider = Provider<PlaceSuggestionRepository>(
  (ref) => PlaceSuggestionRepository(ref.watch(supabaseClientProvider)),
);
