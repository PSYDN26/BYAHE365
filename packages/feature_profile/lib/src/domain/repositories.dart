import 'dart:typed_data';

import 'package:byahe_core/byahe_core.dart';
import 'package:feature_profile/src/domain/models.dart';

abstract interface class ProfileRepository {
  Future<Profile> myProfile();

  /// Every role of the signed-in number with its status now (the access
  /// token can be up to an hour old).
  Future<Map<AppRole, AccountStatus>> myRoles();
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
  /// Returns the new document id.
  Future<String> submit(
    KycDocType type,
    Uint8List bytes, {
    required String mimeType,
  });

  /// Saves the free photo checks for a document still waiting for review.
  /// [idNumber] goes only to the duplicate check (stored as a keyed hash).
  Future<void> saveChecks(
    String docId,
    Map<String, Object?> hints, {
    String? idNumber,
  });

  /// Where this person is in step 1.
  Future<IdentityState> identity();

  /// Asks the server to compare the ID with the live selfie. Returns `pass`,
  /// `staff`, `reject`, `none` or `changed`. The score never comes back.
  Future<String> checkFaces();
}
