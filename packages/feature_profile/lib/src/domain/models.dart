import 'package:byahe_core/byahe_core.dart';
import 'package:meta/meta.dart';

/// The signed-in user's own profile.
@immutable
class Profile {
  const Profile({
    required this.publicId,
    required this.role,
    required this.status,
    this.displayName,
    this.phone,
  });

  final String publicId;

  /// The first role of the number, NOT the role of the open app (one number,
  /// several roles). Screens use the session's role, and `myRoles` for
  /// the others.
  final AppRole role;
  final AccountStatus status;
  final String? displayName;
  final PhoneNumber? phone;
}

/// A PSGC place (city, municipality or barangay).
@immutable
class Place {
  const Place({
    required this.code,
    required this.name,
    required this.inService,
  });

  final String code;
  final String name;
  final bool inService;

  @override
  bool operator ==(Object other) => other is Place && other.code == code;

  @override
  int get hashCode => code.hashCode;
}

enum AddressLabel {
  home('Home'),
  work('Work'),
  other('Other');

  const AddressLabel(this.text);
  final String text;
}

/// A saved address. The map pin comes with the map step.
@immutable
class SavedAddress {
  const SavedAddress({
    required this.id,
    required this.label,
    required this.barangayCode,
    required this.barangayName,
    required this.cityName,
    required this.street,
    required this.isDefault,
    this.landmark,
    this.lat,
    this.lng,
  });

  final String id;
  final AddressLabel label;
  final String barangayCode;
  final String barangayName;
  final String cityName;
  final String street;
  final String? landmark;
  final bool isDefault;
  final double? lat;
  final double? lng;

  bool get hasPin => lat != null && lng != null;

  String get oneLine => '$street, $barangayName, $cityName';
}

/// The server refused a pin that is not in the chosen barangay.
const pinMismatchMessage =
    'The pin is not in the barangay you chose. Move the pin or change the '
    'barangay.';

/// Draft used by the add/edit form.
@immutable
class AddressDraft {
  const AddressDraft({
    required this.label,
    required this.barangayCode,
    required this.street,
    required this.isDefault,
    this.landmark,
    this.lat,
    this.lng,
  });

  final AddressLabel label;
  final String barangayCode;
  final String street;
  final String? landmark;
  final bool isDefault;
  final double? lat;
  final double? lng;
}

/// Limits on cash orders while only the automatic check passed. Set by staff.
@immutable
class CodLimits {
  const CodLimits({
    required this.maxOrderCentavos,
    required this.maxOpenOrders,
  });

  final int maxOrderCentavos;
  final int maxOpenOrders;

  String get text =>
      'Until our staff check your ID: up to '
      '${Money(maxOrderCentavos).format()} per order, '
      '$maxOpenOrders open order${maxOpenOrders == 1 ? '' : 's'} at a time.';
}

/// Consent text version saved with each KYC upload (kycConsentText in
/// kyc_screen.dart). kyc-v2 added the free photo checks, kyc-v3 the live
/// selfie and the automatic pass, kyc-v4 the face match (B365-082),
/// kyc-v5 the phone check (B365-089).
const kycNoticeVersion = 'kyc-v5';

/// Where a person is in step 1 (ID and live selfie). Same names as the
/// `state` of `core.my_identity`.
enum IdentityState {
  /// Send the ID or the selfie, for the first time or again.
  todo,

  /// Both are sent; the face check did not run yet.
  checking,

  /// Our staff look at it.
  staff,

  /// The automatic check is enough to go on.
  passed,

  /// Staff approved it.
  approved;

  /// Step 1 is done: the papers of a rider or store open.
  bool get done => this == passed || this == approved;
}

/// Identity and partner document types. Same names as `core.kyc_doc_type`.
enum KycDocType {
  governmentId('government_id', 'Valid government ID'),
  selfie('selfie', 'Live selfie'),
  driversLicense('drivers_license', "Driver's license"),
  vehicleOrCr('vehicle_or_cr', 'Vehicle OR/CR'),
  nbiClearance('nbi_clearance', 'NBI clearance'),
  businessPermit('business_permit', "Mayor's / business permit"),
  dtiOrSec('dti_or_sec', 'DTI or SEC registration'),
  bir2303('bir_2303', 'BIR Form 2303'),
  storefrontPhoto('storefront_photo', 'Photo of the store front');

  const KycDocType(this.wire, this.text);
  final String wire;
  final String text;

  static KycDocType? fromWire(Object? v) {
    for (final t in values) {
      if (t.wire == v) return t;
    }
    return null;
  }

  /// Step 1, for every person. The other papers are step 2.
  bool get isIdentity => this == governmentId || this == selfie;

  /// Papers each role needs. ID and selfie are the same for every role: the
  /// person is verified once (D52), then a role adds only its own papers.
  static List<KycDocType> requiredFor(AppRole role) => switch (role) {
    AppRole.customer => const [governmentId, selfie],
    AppRole.deliveryRider => const [
      governmentId,
      selfie,
      driversLicense,
      vehicleOrCr,
      nbiClearance,
    ],
    AppRole.merchant => const [
      governmentId,
      selfie,
      businessPermit,
      dtiOrSec,
      bir2303,
    ],
    _ => const [],
  };
}

enum KycStatus { submitted, approved, rejected }

@immutable
class KycDocument {
  const KycDocument({
    required this.type,
    required this.status,
    required this.createdAt,
    this.reviewNote,
  });

  final KycDocType type;
  final KycStatus status;
  final DateTime createdAt;
  final String? reviewNote;
}
