import 'package:meta/meta.dart';

enum StoreMoveStatus { pending, approved, rejected, cancelled }

/// An address with its map pin.
typedef StoreSpot = ({String street, String place, double lat, double lng});

/// The merchant's latest request to move the store (B365-070).
@immutable
class StoreMove {
  const StoreMove({
    required this.id,
    required this.status,
    required this.to,
    required this.reason,
    this.reviewNote,
  });

  factory StoreMove.fromJson(Map<String, dynamic> r) => StoreMove(
    id: r['id'] as String,
    status: StoreMoveStatus.values.byName(r['status'] as String),
    to: _spot(r),
    reason: r['reason'] as String,
    reviewNote: r['review_note'] as String?,
  );

  final String id;
  final StoreMoveStatus status;
  final StoreSpot to;
  final String reason;
  final String? reviewNote;
}

/// The store's address now, and the latest move request if there is one.
@immutable
class StoreAddress {
  const StoreAddress({
    required this.now,
    required this.barangayCode,
    this.cityCode,
    this.move,
  });

  factory StoreAddress.fromJson(Map<String, dynamic> r) => StoreAddress(
    now: _spot(r),
    barangayCode: r['barangay_code'] as String,
    cityCode: r['city_code'] as String?,
    move: r['move'] == null
        ? null
        : StoreMove.fromJson((r['move'] as Map).cast<String, dynamic>()),
  );

  final StoreSpot now;
  final String barangayCode;
  final String? cityCode;
  final StoreMove? move;
}

StoreSpot _spot(Map<String, dynamic> r) => (
  street: r['street'] as String,
  place: r['place'] as String? ?? '',
  lat: (r['lat'] as num).toDouble(),
  lng: (r['lng'] as num).toDouble(),
);
