import 'dart:typed_data';

import 'package:feature_profile/src/domain/models.dart';

abstract interface class ProfileRepository {
  Future<Profile> myProfile();
  Future<void> updateName(String name);
}

abstract interface class PlaceRepository {
  /// Cities and municipalities we serve, A to Z.
  Future<List<Place>> serviceCities();

  /// Barangays of a city, A to Z.
  Future<List<Place>> barangays(String cityCode);
}

abstract interface class AddressRepository {
  Future<List<SavedAddress>> list();
  Future<void> add(AddressDraft draft);
  Future<void> update(String id, AddressDraft draft);
  Future<void> delete(String id);
}

abstract interface class KycRepository {
  Future<List<KycDocument>> mine();

  /// Uploads a WebP (or JPEG fallback) picture and records it for review.
  Future<void> submit(
    KycDocType type,
    Uint8List bytes, {
    required String mimeType,
  });
}
