import 'dart:typed_data';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_device/byahe_device.dart';
import 'package:feature_profile/src/domain/models.dart';
import 'package:feature_profile/src/domain/repositories.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

/// Wraps Supabase errors into user-safe failures.
Future<T> _guard<T>(Future<T> Function() action) async {
  try {
    return await action();
  } on PostgrestException catch (e) {
    if (e.message.contains('address_limit')) {
      throw const RejectedFailure('You can save up to 10 addresses.');
    }
    if (e.message.contains('pin_address_mismatch')) {
      throw const RejectedFailure(pinMismatchMessage);
    }
    if (e.code == '42501') {
      throw const RejectedFailure('You are not allowed to do that.');
    }
    throw const UnexpectedFailure();
  } on StorageException catch (e) {
    if (e.statusCode == '413') {
      throw const RejectedFailure('The picture is too big. Please try again.');
    }
    throw const UnexpectedFailure('Upload failed. Please try again.');
  } on AuthException {
    throw const AuthFailure();
  } on AppFailure {
    rethrow;
  } on Exception {
    // No connection or a timeout (B365-100: this was silent before).
    throw const NetworkFailure();
  }
}

class SupabaseProfileRepository implements ProfileRepository {
  SupabaseProfileRepository(this._db);
  final SupabaseClient _db;

  @override
  Future<Profile> myProfile() => _guard(() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) throw const AuthFailure();
    final row = await _db
        .schema('core')
        .from('profiles')
        .select('public_id, role, status, display_name, phone')
        .eq('id', uid)
        .single();
    return Profile(
      publicId: row['public_id'] as String,
      role: AppRole.fromWire(row['role']) ?? AppRole.customer,
      status: AccountStatus.fromWire(row['status']),
      displayName: row['display_name'] as String?,
      phone: PhoneNumber.tryParse((row['phone'] as String?) ?? ''),
    );
  });

  @override
  Future<Map<AppRole, AccountStatus>> myRoles() => _guard(() async {
    final roles = await _db
        .schema('core')
        .rpc<Map<String, dynamic>>('my_roles');
    return {
      for (final e in roles.entries)
        ?AppRole.fromWire(e.key): AccountStatus.fromWire(e.value),
    };
  });

  @override
  Future<void> updateName(String name) => _guard(
    () => _db
        .schema('core')
        .rpc<void>(
          'update_my_profile',
          params: {'p_display_name': name},
        ),
  );
}

class SupabasePlaceRepository implements PlaceRepository {
  SupabasePlaceRepository(this._db);
  final SupabaseClient _db;

  Place _place(Map<String, dynamic> r) => Place(
    code: r['code'] as String,
    name: r['name'] as String,
    inService: r['in_service'] as bool,
  );

  @override
  Future<List<Place>> serviceCities() => _guard(() async {
    final rows = await _db
        .schema('core')
        .from('psgc')
        .select('code, name, in_service')
        .inFilter('level', ['city', 'municipality'])
        .eq('in_service', true)
        .order('name', ascending: true);
    return rows.map(_place).toList();
  });

  @override
  Future<List<Place>> barangays(String cityCode) => _guard(() async {
    final rows = await _db
        .schema('core')
        .from('psgc')
        .select('code, name, in_service')
        .eq('parent_code', cityCode)
        .eq('level', 'barangay')
        .order('name', ascending: true);
    return rows.map(_place).toList();
  });
}

class SupabaseAddressRepository implements AddressRepository {
  SupabaseAddressRepository(this._db);
  final SupabaseClient _db;

  static const _select =
      'id, label, barangay_code, street, landmark, is_default, lat, lng, '
      'barangay:psgc!addresses_barangay_code_fkey(name, city:parent_code(name))';

  Map<String, Object?> _row(AddressDraft d) => {
    'label': d.label.name,
    'barangay_code': d.barangayCode,
    'street': d.street.trim(),
    'landmark': (d.landmark?.trim().isEmpty ?? true)
        ? null
        : d.landmark!.trim(),
    'is_default': d.isDefault,
    if (d.lat != null && d.lng != null)
      'location': 'SRID=4326;POINT(${d.lng} ${d.lat})',
  };

  @override
  Future<List<SavedAddress>> list() => _guard(() async {
    final rows = await _db
        .schema('core')
        .from('addresses')
        .select(_select)
        .order('is_default', ascending: false)
        .order('created_at', ascending: true);
    return rows.map((r) {
      final brgy = r['barangay'] as Map<String, dynamic>?;
      final city = brgy?['city'] as Map<String, dynamic>?;
      return SavedAddress(
        id: r['id'] as String,
        label: AddressLabel.values.byName(r['label'] as String),
        barangayCode: r['barangay_code'] as String,
        barangayName: (brgy?['name'] as String?) ?? '',
        cityName: (city?['name'] as String?) ?? '',
        street: r['street'] as String,
        landmark: r['landmark'] as String?,
        isDefault: r['is_default'] as bool,
        lat: (r['lat'] as num?)?.toDouble(),
        lng: (r['lng'] as num?)?.toDouble(),
      );
    }).toList();
  });

  @override
  Future<void> add(AddressDraft draft) => _guard(
    () => _db.schema('core').from('addresses').insert(_row(draft)),
  );

  @override
  Future<void> update(String id, AddressDraft draft) => _guard(
    () => _db.schema('core').from('addresses').update(_row(draft)).eq('id', id),
  );

  @override
  Future<void> delete(String id) => _guard(
    () => _db.schema('core').from('addresses').delete().eq('id', id),
  );
}

class SupabaseKycRepository implements KycRepository {
  SupabaseKycRepository(this._db);
  final SupabaseClient _db;

  @override
  Future<List<KycDocument>> mine() => _guard(() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) throw const AuthFailure();
    final rows = await _db
        .schema('core')
        .from('kyc_documents')
        .select('doc_type, status, review_note, created_at')
        .eq('user_id', uid)
        .order('created_at', ascending: false);
    return [
      for (final r in rows)
        if (KycDocType.fromWire(r['doc_type']) case final type?)
          KycDocument(
            type: type,
            status: KycStatus.values.byName(r['status'] as String),
            reviewNote: r['review_note'] as String?,
            createdAt: DateTime.parse(r['created_at'] as String),
          ),
    ];
  });

  @override
  Future<String> submit(
    KycDocType type,
    Uint8List bytes, {
    required String mimeType,
  }) => _guard(() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) throw const AuthFailure();
    final path = '$uid/${type.wire}-${const Uuid().v7()}.webp';
    await _db.storage
        .from('kyc')
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: mimeType),
        );
    final row = await _db
        .schema('core')
        .from('kyc_documents')
        .insert({
          'doc_type': type.wire,
          'storage_path': path,
          'notice_version': kycNoticeVersion,
        })
        .select('id')
        .single();
    return row['id'] as String;
  });

  @override
  Future<void> saveChecks(
    String docId,
    Map<String, Object?> hints, {
    String? idNumber,
  }) => _guard(
    () => _db
        .schema('core')
        .rpc<void>(
          'kyc_save_checks',
          params: {'p_doc': docId, 'p_hints': hints, 'p_id_number': idNumber},
        ),
  );

  @override
  Future<IdentityState> identity() => _guard(() async {
    final r = await _db.schema('core').rpc<Map<String, dynamic>>('my_identity');
    return IdentityState.values.asNameMap()[r['state']] ?? IdentityState.staff;
  });

  /// A real phone with our app? Signed by Google or Apple for the newest
  /// selfie only. No answer is fine: the server decides what to do.
  Future<Map<String, Object?>?> _phone() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return null;
    final selfie = await _db
        .schema('core')
        .from('kyc_documents')
        .select('id')
        .eq('user_id', uid)
        .eq('doc_type', KycDocType.selfie.wire)
        .order('created_at', ascending: false)
        .limit(1)
        .maybeSingle();
    return selfie == null ? null : await phoneProof(selfie['id'] as String);
  }

  @override
  Future<String> checkFaces() async {
    try {
      final r = await _db.functions.invoke(
        'kyc-face-check',
        body: {'device': await _phone()},
      );
      return (r.data as Map<String, dynamic>)['result'] as String;
    } on FunctionException catch (_) {
      throw const UnexpectedFailure(
        'We could not run the face check now. Our staff will check your '
        'papers.',
      );
    } on Object catch (_) {
      throw const NetworkFailure();
    }
  }
}
