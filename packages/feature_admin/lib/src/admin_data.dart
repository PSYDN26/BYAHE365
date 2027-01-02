import 'package:byahe_core/byahe_core.dart';
import 'package:feature_orders/feature_orders.dart'
    show DepositQr, QrStatus, StoreMoveStatus, StoreSpot;
import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Staff level, same as `core.staff_level()`.
int staffLevel(AppRole? role) => switch (role) {
  AppRole.csr => 1,
  AppRole.adminManager => 2,
  AppRole.adminExecutive => 3,
  AppRole.superAdmin => 4,
  _ => 0,
};

class PartnerRow {
  const PartnerRow({
    required this.id,
    required this.publicId,
    required this.role,
    required this.status,
    required this.createdAt,
    this.name,
    this.phone,
    this.roles = const {},
  });

  factory PartnerRow.fromRow(Map<String, dynamic> r) => PartnerRow(
    id: r['id'] as String,
    publicId: r['public_id'] as String,
    role: AppRole.fromWire(r['role'] as String) ?? AppRole.customer,
    status: AccountStatus.fromWire(r['status']),
    name: r['display_name'] as String?,
    phone: r['phone'] as String?,
    createdAt: DateTime.parse(r['created_at'] as String),
    roles: {
      for (final e
          in ((r['account_roles'] as List?) ?? const [])
              .cast<Map<String, dynamic>>())
        ?AppRole.fromWire(e['role']): AccountStatus.fromWire(e['status']),
    },
  );

  /// A row of `core.account_roles` with its profile embedded. A held
  /// account shows as suspended whatever the role status is.
  factory PartnerRow.fromRoleRow(Map<String, dynamic> r) {
    final p = r['profiles'] as Map<String, dynamic>;
    final held = p['status'] == 'suspended' || p['status'] == 'deleted';
    return PartnerRow(
      id: p['id'] as String,
      publicId: p['public_id'] as String,
      role: AppRole.fromWire(r['role'] as String) ?? AppRole.customer,
      status: AccountStatus.fromWire(held ? p['status'] : r['status']),
      name: p['display_name'] as String?,
      phone: p['phone'] as String?,
      createdAt: DateTime.parse(r['created_at'] as String),
    );
  }

  final String id;
  final String publicId;
  final AppRole role;
  final AccountStatus status;
  final String? name;
  final String? phone;
  final DateTime createdAt;

  /// Every customer, rider and merchant role of the number (one number,
  /// several roles). Only `findPeople` fills it; empty for staff.
  final Map<AppRole, AccountStatus> roles;
}

class KycRow {
  const KycRow({
    required this.type,
    required this.status,
    this.id,
    this.path,
    this.note,
  });

  /// One document of `core.admin_application`: status only, no file.
  factory KycRow.fromApplication(Map<String, dynamic> d) => KycRow(
    type: d['type'] as String,
    status: d['status'] as String,
    note: d['note'] as String?,
  );

  factory KycRow.fromRow(Map<String, dynamic> r) => KycRow(
    id: r['id'] as String,
    type: r['doc_type'] as String,
    status: r['status'] as String,
    path: r['storage_path'] as String,
    note: r['review_note'] as String?,
  );

  final String? id;
  final String type;
  final String status;
  final String? path;
  final String? note;
}

class ReportRow {
  const ReportRow({
    required this.id,
    required this.orderId,
    required this.reason,
    required this.status,
    required this.createdAt,
    this.orderCode,
  });

  factory ReportRow.fromRow(Map<String, dynamic> r) => ReportRow(
    id: r['id'] as int,
    orderId: r['order_id'] as String,
    orderCode: (r['orders'] as Map?)?['code'] as String?,
    reason: r['reason'] as String,
    status: r['status'] as String,
    createdAt: DateTime.parse(r['created_at'] as String),
  );

  final int id;
  final String orderId;
  final String? orderCode;
  final String reason;
  final String status;
  final DateTime createdAt;
}

/// A merchant's request to move the store, with both pins (B365-070).
@immutable
class StoreMoveRow {
  const StoreMoveRow({
    required this.id,
    required this.storeName,
    required this.status,
    required this.reason,
    required this.from,
    required this.to,
    required this.movedM,
    this.inServiceArea = true,
    this.openOrders = 0,
    this.acceptingOrders = true,
    this.reviewNote,
  });

  factory StoreMoveRow.fromRow(Map<String, dynamic> r) {
    StoreSpot spot(String p) => (
      street: r['${p}_street'] as String,
      place: r['${p}_place'] as String? ?? '',
      lat: (r['${p}_lat'] as num).toDouble(),
      lng: (r['${p}_lng'] as num).toDouble(),
    );
    return StoreMoveRow(
      id: r['id'] as String,
      storeName: r['store_name'] as String,
      status: StoreMoveStatus.values.byName(r['status'] as String),
      reason: r['reason'] as String,
      from: spot('old'),
      to: spot('new'),
      movedM: r['moved_m'] as int,
      inServiceArea: r['in_service_area'] as bool,
      openOrders: r['open_orders'] as int,
      acceptingOrders: r['accepting_orders'] as bool,
      reviewNote: r['review_note'] as String?,
    );
  }

  final String id;
  final String storeName;
  final StoreMoveStatus status;
  final String reason;
  final StoreSpot from;
  final StoreSpot to;
  final int movedM;
  final bool inServiceArea;
  final int openOrders;
  final bool acceptingOrders;
  final String? reviewNote;
}

class AdminRepository {
  AdminRepository(this._client);
  final SupabaseClient _client;

  SupabaseQuerySchema get _core => _client.schema('core');
  SupabaseQuerySchema get _food => _client.schema('food');

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on PostgrestException catch (e) {
      throw switch (e.message) {
        'not_allowed' => const RejectedFailure('Your role cannot do this.'),
        'documents_missing' => const RejectedFailure(
          'Approve every required document first.',
        ),
        'owner_not_active' => const RejectedFailure(
          'Approve the merchant account first.',
        ),
        'open_orders' => const RejectedFailure(
          'This store still has open orders. Approve the move when they are '
          'finished.',
        ),
        'already_decided' => const RejectedFailure(
          'This request is already closed. Refresh the list.',
        ),
        'outside_service_area' => const RejectedFailure(
          'The new pin is outside our service area.',
        ),
        'note_needed' => const RejectedFailure('Please write the reason.'),
        'bad_name' => const RejectedFailure(
          'Give the area a name (2 to 80 letters).',
        ),
        'bad_shape' => const RejectedFailure(
          'The outline is not valid. Use at least 3 points and do not let '
          'the lines cross.',
        ),
        'bad_location' => const RejectedFailure(
          'The area must be inside the Philippines.',
        ),
        'area_too_large' => const RejectedFailure(
          'The area is too large (over 25,000 km²). Draw a smaller one.',
        ),
        'last_active_area' => const RejectedFailure(
          'This is the only active area. Turn on another area first, or '
          'deliveries would stop everywhere.',
        ),
        'bad_rules' => const RejectedFailure(
          'Pick at least one service. Opening and closing times must both '
          'be set and be different, or both left empty for all day.',
        ),
        'bad_settings' => const RejectedFailure('Please check the settings.'),
        'already_reviewed' => const RejectedFailure(
          'Someone already reviewed this. Refresh the list.',
        ),
        'own_suggestion' => const RejectedFailure(
          'You cannot review your own suggestion.',
        ),
        'bad_merge_target' => const RejectedFailure(
          'That place no longer exists. Refresh the list.',
        ),
        'not_found' => const RejectedFailure('This item no longer exists.'),
        'reason_required' => const RejectedFailure(
          'Write why the fare changes (at least 5 letters).',
        ),
        'fare_out_of_range' => const RejectedFailure(
          'A value is outside the safe range. Base fee up to ₱500, per km up '
          'to ₱100, longest trip 1 to 60 km, booking and convenience fee '
          'up to ₱100 each.',
        ),
        _ when e.code == '23505' => const RejectedFailure(
          'That name is already used. Choose another name.',
        ),
        // Staff screens: show the server's reason instead of "No connection",
        // so a refused save is never mistaken for a network problem.
        _ => UnexpectedFailure(
          'The server refused this (${e.code ?? 'error'}: ${e.message}).',
        ),
      };
    } on AppFailure {
      // Already mapped inside [run]: keep its reason.
      rethrow;
    } on StorageException catch (_) {
      throw const NetworkFailure();
    } on Exception catch (_) {
      throw const NetworkFailure();
    }
  }

  Future<Map<String, int>> counts() => _guard(() async {
    final r = await _core.rpc<Map<String, dynamic>>('admin_counts');
    return {for (final e in r.entries) e.key: (e.value as num).toInt()};
  });

  /// Open system alerts (SMS volume, low Semaphore credit), newest first.
  Future<List<OpsAlert>> openAlerts() => _guard(() async {
    final rows = await _core
        .from('ops_alerts')
        .select('id, kind, detail, created_at')
        .isFilter('resolved_at', null)
        .order('created_at', ascending: false)
        .limit(20);
    return [for (final r in rows) OpsAlert.fromRow(r)];
  });

  Future<void> resolveAlert(int id) => _guard(
    () => _core.rpc<void>('admin_resolve_alert', params: {'p_id': id}),
  );

  /// Rider and merchant roles in one status (one number can hold several
  /// roles, so a person can be listed once per role).
  Future<List<PartnerRow>> partners({required AccountStatus status}) =>
      _guard(() async {
        final rows = await _core
            .from('account_roles')
            .select(
              'role, status, created_at, '
              'profiles!inner(id, public_id, display_name, phone, status)',
            )
            .inFilter('role', ['delivery_rider', 'merchant'])
            .eq('status', status.wire)
            .order('created_at', ascending: true)
            .limit(200);
        return [for (final r in rows) PartnerRow.fromRoleRow(r)];
      });

  Future<List<PartnerRow>> findPeople(String text) => _guard(() async {
    final q = text.trim().toUpperCase();
    final phone = PhoneNumber.tryParse(text)?.e164;
    final rows = await _core
        .from('profiles')
        .select(
          'id, public_id, role, status, display_name, phone, created_at, '
          'account_roles(role, status)',
        )
        .or(
          phone != null ? 'phone.eq.$phone' : 'public_id.eq.$q',
        )
        .limit(20);
    return [for (final r in rows) PartnerRow.fromRow(r)];
  });

  /// Latest document status per type for one role of one person.
  /// Staff 1+ without MFA: `core.kyc_documents` rows are readable only by
  /// MFA reviewers, so the Partners page reads statuses through
  /// `core.admin_application` (no files; those stay in Identity reviews).
  Future<List<KycRow>> kyc(String userId, AppRole role) => _guard(() async {
    final r = await _core.rpc<Map<String, dynamic>>(
      'admin_application',
      params: {'p_user': userId, 'p_role': role.wire},
    );
    return [
      for (final d in (r['documents'] as List<dynamic>? ?? const []))
        KycRow.fromApplication(d as Map<String, dynamic>),
    ];
  });

  /// With [role]: that role only (rider/merchant approval or hold).
  /// Without: the whole account (every role).
  Future<void> setStatus(
    String userId,
    AccountStatus status, {
    String? note,
    AppRole? role,
  }) => _guard(
    () => role == null
        ? _core.rpc<void>(
            'admin_set_account_status',
            params: {
              'p_user_id': userId,
              'p_status': status.wire,
              'p_note': note,
            },
          )
        : _core.rpc<void>(
            'admin_set_role_status',
            params: {
              'p_user_id': userId,
              'p_role': role.wire,
              'p_status': status.wire,
              'p_note': note,
            },
          ),
  );

  Future<void> setRole(String userId, AppRole role) => _guard(
    () => _core.rpc<void>(
      'admin_set_role',
      params: {'p_user_id': userId, 'p_role': role.wire},
    ),
  );

  /// Stores with `owner_status`: the owner's merchant approval (identity
  /// review), which is separate from the store approval.
  Future<List<Map<String, dynamic>>> stores(String status) => _guard(() async {
    final rows = await _food
        .from('stores')
        .select('id, name, kind, status, street, phone, owner_id, created_at')
        .eq('status', status)
        .order('created_at', ascending: true)
        .limit(200);
    final owners = {for (final r in rows) r['owner_id'] as String};
    if (owners.isEmpty) return rows;
    final roles = await _core
        .from('account_roles')
        .select('user_id, status')
        .eq('role', 'merchant')
        .inFilter('user_id', owners.toList());
    final byOwner = {
      for (final r in roles) r['user_id'] as String: r['status'] as String,
    };
    return [
      for (final r in rows) {...r, 'owner_status': byOwner[r['owner_id']]},
    ];
  });

  Future<void> setStoreStatus(String id, String status, {String? note}) =>
      _guard(
        () => _food.rpc<void>(
          'admin_set_store_status',
          params: {'p_store_id': id, 'p_status': status, 'p_note': note},
        ),
      );

  Future<List<Map<String, dynamic>>> orders({String? code}) => _guard(() {
    var q = _food
        .from('orders')
        .select(
          'id, code, service, status, cash_due_centavos, placed_at, rider_id, '
          'fulfilment',
        );
    if (code != null && code.trim().isNotEmpty) {
      q = q.ilike('code', '%${code.trim().toUpperCase()}%');
    } else {
      q = q.inFilter('status', [
        'awaiting_deposit',
        'placed',
        'accepted',
        'preparing',
        'ready',
        'picked_up',
      ]);
    }
    return q.order('placed_at', ascending: false).limit(100);
  });

  Future<List<ReportRow>> reports({String status = 'open'}) => _guard(() async {
    final rows = await _food
        .from('message_reports')
        .select('id, order_id, reason, status, created_at, orders(code)')
        .eq('status', status)
        .order('created_at', ascending: true)
        .limit(200);
    return [for (final r in rows) ReportRow.fromRow(r)];
  });

  Future<void> closeReport(int id, String status) => _guard(
    () => _food.rpc<void>(
      'admin_close_report',
      params: {'p_report_id': id, 'p_status': status},
    ),
  );

  Future<List<Map<String, dynamic>>> storeCategories() => _guard(
    () => _food
        .from('store_categories')
        .select('id, name, sort, is_active')
        .order('sort', ascending: true),
  );

  Future<void> saveStoreCategory({
    required String name,
    int? id,
    int sort = 0,
    bool active = true,
  }) => _guard(() async {
    final row = {'name': name.trim(), 'sort': sort, 'is_active': active};
    if (id == null) {
      await _food.from('store_categories').insert(row);
    } else {
      await _food.from('store_categories').update(row).eq('id', id);
    }
  });

  /// Deposit QRs (D27) by status, newest first, with the store name.
  Future<List<DepositQr>> depositQrs(QrStatus status) => _guard(() async {
    final rows = await _food
        .from('deposit_qrs')
        .select('*, stores(name)')
        .eq('status', status.name)
        .order('submitted_at', ascending: false)
        .limit(100);
    return [for (final r in rows) DepositQr.fromRow(r)];
  });

  Future<void> reviewDepositQr(
    String storeId, {
    required bool approve,
    String? note,
  }) => _guard(
    () => _food.rpc<void>(
      'admin_review_deposit_qr',
      params: {'p_store_id': storeId, 'p_approve': approve, 'p_note': note},
    ),
  );

  Future<String> depositQrUrl(String path) => _guard(
    () => _client.storage.from('deposit-qr').createSignedUrl(path, 600),
  );

  Future<List<StoreMoveRow>> storeMoves(StoreMoveStatus status) =>
      _guard(() async {
        final rows = await _food.rpc<List<dynamic>>(
          'admin_store_moves',
          params: {'p_status': status.name},
        );
        return [
          for (final r in rows.whereType<Map<String, dynamic>>())
            StoreMoveRow.fromRow(r),
        ];
      });

  Future<void> reviewStoreMove(
    String moveId, {
    required bool approve,
    String? note,
  }) => _guard(
    () => _food.rpc<void>(
      'admin_review_store_move',
      params: {'p_move_id': moveId, 'p_approve': approve, 'p_note': note},
    ),
  );

  Future<List<ServiceAreaRow>> serviceAreas() => _guard(() async {
    final rows = await _core.rpc<List<dynamic>>('admin_service_areas');
    return [
      for (final r in rows.whereType<Map<String, dynamic>>())
        ServiceAreaRow.fromRow(r),
    ];
  });

  /// [ring] is the outline as (lat, lng) points, closed or not.
  Future<int> saveServiceArea({
    required String name,
    required List<({double lat, double lng})> ring,
    int? id,
    bool active = true,
  }) => _guard(() async {
    final coords = [
      for (final p in ring) [p.lng, p.lat],
    ];
    if (coords.isNotEmpty &&
        (coords.first[0] != coords.last[0] ||
            coords.first[1] != coords.last[1])) {
      coords.add(coords.first);
    }
    final saved = await _core.rpc<int>(
      'admin_save_service_area',
      params: {
        'p_id': id,
        'p_name': name.trim(),
        'p_geojson': {
          'type': 'Polygon',
          'coordinates': [coords],
        },
        'p_is_active': active,
      },
    );
    return saved;
  });

  /// Services and hours of one area. [opensAt]/[closesAt] 'HH:MM' or both
  /// null for all day.
  Future<void> setServiceAreaRules(
    int id, {
    required Set<String> services,
    String? opensAt,
    String? closesAt,
  }) => _guard(
    () => _core.rpc<void>(
      'admin_set_service_area_rules',
      params: {
        'p_id': id,
        'p_services': services.toList(),
        'p_opens_at': opensAt,
        'p_closes_at': closesAt,
      },
    ),
  );

  Future<DispatchSettings> dispatchSettings() => _guard(() async {
    final row = await _core
        .from('dispatch_settings')
        .select(
          'pause_without_riders, rider_job_radius_m, store_answer_minutes',
        )
        .single();
    return DispatchSettings.fromRow(row);
  });

  Future<void> saveDispatchSettings({
    required bool pauseWithoutRiders,
    required int riderJobRadiusM,
    required int storeAnswerMinutes,
  }) => _guard(
    () => _core.rpc<void>(
      'admin_save_dispatch_settings',
      params: {
        'p_pause_without_riders': pauseWithoutRiders,
        'p_rider_job_radius_m': riderJobRadiusM,
        'p_store_answer_minutes': storeAnswerMinutes,
      },
    ),
  );

  /// Community place suggestions (ENH-004) in one status, with live checks.
  Future<List<PlaceSuggestionRow>> placeSuggestions(String status) =>
      _guard(() async {
        final rows = await _core.rpc<List<dynamic>>(
          'place_suggestion_queue',
          params: {'p_status': status},
        );
        return [
          for (final r in rows.whereType<Map<String, dynamic>>())
            PlaceSuggestionRow.fromRow(r),
        ];
      });

  /// [action]: approve, reject (needs [note]) or merge (needs [mergeInto],
  /// `osm:<id>` or `community:<uuid>`).
  Future<void> reviewPlaceSuggestion(
    String id,
    String action, {
    String? note,
    String? mergeInto,
  }) => _guard(
    () => _core.rpc<dynamic>(
      'review_place_suggestion',
      params: {
        'p_id': id,
        'p_action': action,
        'p_note': note,
        'p_merge_into': mergeInto,
      },
    ),
  );

  Future<String> placePhotoUrl(String path) => _guard(
    () => _client.storage.from('place-photos').createSignedUrl(path, 600),
  );

  Future<List<PlaceReportRow>> placeReports() => _guard(() async {
    final rows = await _core.rpc<List<dynamic>>('place_report_queue');
    return [
      for (final r in rows.whereType<Map<String, dynamic>>())
        PlaceReportRow.fromRow(r),
    ];
  });

  /// [action]: keep, hide or unhide.
  Future<void> resolvePlaceReports(
    String source,
    String placeId,
    String action,
  ) => _guard(
    () => _core.rpc<void>(
      'resolve_place_reports',
      params: {
        'p_source': source,
        'p_place_id': placeId,
        'p_action': action,
      },
    ),
  );

  /// Every fare version, newest first (managers and up can read).
  Future<List<FareRow>> fares() => _guard(() async {
    final rows = await _core
        .from('fare_configs')
        .select()
        .order('service', ascending: true)
        .order('version', ascending: false);
    return [for (final r in rows) FareRow.fromRow(r)];
  });

  /// Executives and up. Makes a new version; returns its number.
  Future<int> setFare(FareRow f, {required String reason}) => _guard(
    () async => await _core.rpc<int>(
      'admin_set_fare',
      params: {
        'p_service': f.service,
        'p_base_fee_centavos': f.baseFee.centavos,
        'p_base_distance_m': f.baseDistanceM,
        'p_per_km_centavos': f.perKm.centavos,
        'p_size_addon_centavos': {
          for (final e in f.sizeAddon.entries) e.key: e.value.centavos,
        },
        'p_max_distance_m': f.maxDistanceM,
        'p_reason': reason,
      },
    ),
  );

  /// Byahe365's two fixed fees on every delivery (B365-097).
  Future<FixedFees> fixedFees() => _guard(() async {
    final r = await _core
        .from('dispatch_settings')
        .select(
          'delivery_booking_fee_centavos, delivery_convenience_fee_centavos',
        )
        .single();
    return (
      booking: Money((r['delivery_booking_fee_centavos'] as num).toInt()),
      convenience: Money(
        (r['delivery_convenience_fee_centavos'] as num).toInt(),
      ),
    );
  });

  /// Executives and up. Applies to new quotes.
  Future<void> setFixedFees(FixedFees f, {required String reason}) => _guard(
    () => _core.rpc<void>(
      'admin_set_delivery_fees',
      params: {
        'p_booking_centavos': f.booking.centavos,
        'p_convenience_centavos': f.convenience.centavos,
        'p_reason': reason,
      },
    ),
  );

  /// Active orders past their step's time limit (B365-030), longest first.
  Future<List<LateOrder>> lateOrders() => _guard(() async {
    final rows = await _food.rpc<List<dynamic>>('admin_late_orders');
    return [
      for (final r in rows.cast<Map<String, dynamic>>()) LateOrder.fromRow(r),
    ];
  });

  /// Riders who may take this order (active, no job, not their own order or
  /// store), online and nearest first.
  Future<List<RiderChoice>> riderChoices(String orderId) => _guard(() async {
    final rows = await _food.rpc<List<dynamic>>(
      'admin_rider_choices',
      params: {'p_order': orderId},
    );
    return [
      for (final r in rows.cast<Map<String, dynamic>>()) RiderChoice.fromRow(r),
    ];
  });

  /// Gives an order to a rider, or moves it to another rider, before pick-up.
  Future<void> assignRider(
    String orderId,
    String riderId, {
    required String reason,
  }) => _guard(() async {
    try {
      await _food.rpc<void>(
        'admin_assign_rider',
        params: {'p_order': orderId, 'p_rider': riderId, 'p_reason': reason},
      );
    } on PostgrestException catch (e) {
      throw switch (e.message) {
        'reason_required' => const RejectedFailure(
          'Write why you are changing the rider.',
        ),
        'cannot_assign_now' => const RejectedFailure(
          'The rider can only change before pick-up.',
        ),
        'rider_busy' => const RejectedFailure(
          'That rider already has a job. Pick another rider.',
        ),
        'not_rider' => const RejectedFailure(
          'That account is not an approved rider.',
        ),
        'own_order' => const RejectedFailure(
          'That rider cannot deliver their own order or their own store.',
        ),
        _ => e,
      };
    }
  });

  /// Riders holding cash for Byahe365, most first (B365-031).
  Future<List<RiderCashRow>> riderCash() => _guard(() async {
    final rows = await _food.rpc<List<dynamic>>('admin_rider_cash');
    return [
      for (final r in rows.cast<Map<String, dynamic>>())
        RiderCashRow.fromRow(r),
    ];
  });

  /// The cash-on-hand limit every rider shares.
  Future<Money> riderCashLimit() => _guard(() async {
    final r = await _core
        .from('dispatch_settings')
        .select('rider_cash_limit_centavos')
        .single();
    return Money((r['rider_cash_limit_centavos'] as num).toInt());
  });

  /// Executives and up. PHP 500 to PHP 50,000.
  Future<void> setRiderCashLimit(Money limit) => _guard(
    () => _core.rpc<void>(
      'admin_set_rider_cash_limit',
      params: {'p_centavos': limit.centavos},
    ),
  );

  /// Records cash a rider handed in; returns what the rider still owes.
  Future<Money> recordRemittance(
    String riderId,
    Money amount, {
    String? note,
  }) => _guard(() async {
    try {
      final left = await _food.rpc<int>(
        'admin_record_remittance',
        params: {
          'p_rider': riderId,
          'p_amount_centavos': amount.centavos,
          'p_note': note,
        },
      );
      return Money(left);
    } on PostgrestException catch (e) {
      throw switch (e.message) {
        'bad_amount' => const RejectedFailure('Enter an amount above zero.'),
        'more_than_owed' => const RejectedFailure(
          'That is more than the rider owes. Refresh and check the amount.',
        ),
        _ => e,
      };
    }
  });

  /// Stores that owe pick-up fees (B365-073), most first.
  Future<List<StoreFeesRow>> storeFees() => _guard(() async {
    final rows = await _food.rpc<List<dynamic>>('admin_store_fees');
    return [
      for (final r in rows.cast<Map<String, dynamic>>())
        StoreFeesRow.fromRow(r),
    ];
  });

  /// Records fees a store paid; returns what it still owes.
  Future<Money> recordStoreFees(
    String storeId,
    Money amount, {
    String? note,
  }) => _guard(() async {
    try {
      final left = await _food.rpc<int>(
        'admin_record_store_fees',
        params: {
          'p_store': storeId,
          'p_amount_centavos': amount.centavos,
          'p_note': note,
        },
      );
      return Money(left);
    } on PostgrestException catch (e) {
      throw switch (e.message) {
        'bad_amount' => const RejectedFailure('Enter an amount above zero.'),
        'more_than_owed' => const RejectedFailure(
          'That is more than the store owes. Refresh and check the amount.',
        ),
        _ => e,
      };
    }
  });

  Future<void> setServiceAreaActive(int id, {required bool active}) => _guard(
    () => _core.rpc<void>(
      'admin_set_service_area_active',
      params: {'p_id': id, 'p_is_active': active},
    ),
  );
}

typedef FixedFees = ({Money booking, Money convenience});

/// One version of a delivery fare (core.fare_configs).
@immutable
class FareRow {
  const FareRow({
    required this.service,
    required this.version,
    required this.baseFee,
    required this.baseDistanceM,
    required this.perKm,
    required this.sizeAddon,
    required this.maxDistanceM,
    required this.active,
    this.createdAt,
  });

  factory FareRow.fromRow(Map<String, dynamic> r) {
    final addon = (r['size_addon_centavos'] as Map?) ?? const {};
    return FareRow(
      service: r['service'] as String,
      version: (r['version'] as num).toInt(),
      baseFee: Money((r['base_fee_centavos'] as num).toInt()),
      baseDistanceM: (r['base_distance_m'] as num).toInt(),
      perKm: Money((r['per_km_centavos'] as num).toInt()),
      sizeAddon: {
        for (final k in const ['small', 'medium', 'large'])
          k: Money(((addon[k] as num?) ?? 0).toInt()),
      },
      maxDistanceM: (r['max_distance_m'] as num).toInt(),
      active: r['is_active'] as bool,
      createdAt: r['created_at'] == null
          ? null
          : DateTime.parse(r['created_at'] as String),
    );
  }

  final String service;
  final int version;
  final Money baseFee;
  final int baseDistanceM;
  final Money perKm;
  final Map<String, Money> sizeAddon;
  final int maxDistanceM;
  final bool active;
  final DateTime? createdAt;

  /// Same rule as core.compute_fee: base fee covers [baseDistanceM]; each
  /// started 100 m after that adds a tenth of [perKm]; rounded UP to the peso.
  Money feeFor(int distanceM, {String size = 'small'}) {
    final tenths = ((distanceM - baseDistanceM).clamp(0, 1 << 30) + 99) ~/ 100;
    final raw = baseFee.centavos + (tenths * perKm.centavos + 9) ~/ 10;
    final pesos = (raw + 99) ~/ 100;
    return Money(pesos * 100 + (sizeAddon[size]?.centavos ?? 0));
  }
}

class ServiceAreaRow {
  const ServiceAreaRow({
    required this.id,
    required this.name,
    required this.isActive,
    required this.geojson,
    required this.areaKm2,
    this.services = const {'food', 'pasalubong', 'express'},
    this.opensAt,
    this.closesAt,
    this.ridersOnline = 0,
  });

  factory ServiceAreaRow.fromRow(Map<String, dynamic> r) => ServiceAreaRow(
    id: (r['id'] as num).toInt(),
    name: r['name'] as String,
    isActive: r['is_active'] as bool? ?? false,
    geojson: (r['geojson'] as Map?)?.cast<String, dynamic>() ?? const {},
    areaKm2: (r['area_km2'] as num?)?.toDouble() ?? 0,
    services: {
      if (r['services'] case final List<dynamic> l) ...l.whereType<String>(),
    },
    opensAt: _hhmm(r['opens_at']),
    closesAt: _hhmm(r['closes_at']),
    ridersOnline: (r['riders_online'] as num?)?.toInt() ?? 0,
  );

  static String? _hhmm(Object? v) =>
      v is String && v.length >= 5 ? v.substring(0, 5) : null;

  final int id;
  final String name;
  final bool isActive;
  final Map<String, dynamic> geojson;
  final double areaKm2;

  /// Wire names: food, pasalubong, express.
  final Set<String> services;

  /// 'HH:MM' Manila time; both null = open all day.
  final String? opensAt;
  final String? closesAt;
  final int ridersOnline;

  String get hoursText =>
      opensAt == null ? 'Open all day' : 'Open $opensAt to $closesAt';
}

/// Dispatch rules (smart service areas).
@immutable
class DispatchSettings {
  const DispatchSettings({
    required this.pauseWithoutRiders,
    required this.riderJobRadiusM,
    this.storeAnswerMinutes = 10,
  });

  factory DispatchSettings.fromRow(Map<String, dynamic> r) => DispatchSettings(
    pauseWithoutRiders: r['pause_without_riders'] as bool? ?? true,
    riderJobRadiusM: (r['rider_job_radius_m'] as num?)?.toInt() ?? 5000,
    storeAnswerMinutes: (r['store_answer_minutes'] as num?)?.toInt() ?? 10,
  );

  final bool pauseWithoutRiders;
  final int riderJobRadiusM;

  /// After this many minutes an order the store never answers is declined.
  final int storeAnswerMinutes;
}

final adminRepositoryProvider = Provider<AdminRepository>(
  (ref) => AdminRepository(ref.watch(supabaseClientProvider)),
);

final opsAlertsProvider = FutureProvider<List<OpsAlert>>(
  (ref) => ref.watch(adminRepositoryProvider).openAlerts(),
);

/// A system alert raised by the server (core.ops_alerts).
@immutable
class OpsAlert {
  const OpsAlert({required this.id, required this.kind, required this.at});

  factory OpsAlert.fromRow(Map<String, dynamic> r) => OpsAlert(
    id: (r['id'] as num).toInt(),
    kind: r['kind'] as String,
    at: DateTime.parse(r['created_at'] as String).toLocal(),
  );

  final int id;
  final String kind;
  final DateTime at;

  String get text => switch (kind) {
    'otp_volume' => 'Many SMS codes in the last hour. Check for abuse.',
    'otp_global_stop' => 'SMS codes paused: hourly safety limit reached.',
    'sms_credit_low' => 'Semaphore credit is low. Please top up.',
    _ => 'SMS provider problem. Codes may not arrive.',
  };
}

final adminCountsProvider = FutureProvider<Map<String, int>>(
  (ref) => ref.watch(adminRepositoryProvider).counts(),
);

/// One community place suggestion for staff (no submitter details).
@immutable
class PlaceSuggestionRow {
  const PlaceSuggestionRow({
    required this.id,
    required this.name,
    required this.category,
    required this.lat,
    required this.lng,
    required this.status,
    required this.checks,
    required this.createdAt,
    this.landmark,
    this.photoPath,
    this.reviewNote,
    this.mergedInto,
    this.own = false,
  });

  factory PlaceSuggestionRow.fromRow(Map<String, dynamic> r) =>
      PlaceSuggestionRow(
        id: r['id'] as String,
        name: r['name'] as String,
        category: r['category'] as String,
        lat: (r['lat'] as num).toDouble(),
        lng: (r['lng'] as num).toDouble(),
        landmark: r['landmark'] as String?,
        photoPath: r['photo_path'] as String?,
        status: r['status'] as String,
        checks: (r['checks'] as Map?)?.cast<String, dynamic>() ?? const {},
        reviewNote: r['review_note'] as String?,
        mergedInto: r['merged_into'] as String?,
        createdAt: DateTime.parse(r['created_at'] as String),
        own: r['own'] as bool? ?? false,
      );

  final String id;
  final String name;
  final String category;
  final double lat;
  final double lng;
  final String? landmark;
  final String? photoPath;
  final String status;
  final Map<String, dynamic> checks;
  final String? reviewNote;
  final String? mergedInto;
  final DateTime createdAt;
  final bool own;

  int get score => (checks['score'] as num?)?.toInt() ?? 0;

  Map<String, dynamic>? _obj(String k) =>
      (checks[k] as Map?)?.cast<String, dynamic>();
  Map<String, dynamic>? get overture => _obj('overture');
  Map<String, dynamic>? get osm => _obj('osm');
  Map<String, dynamic>? get barangay => _obj('barangay');
  Map<String, dynamic>? get duplicate => _obj('duplicate');
  int? get gpsDistanceM => (checks['gps_distance_m'] as num?)?.toInt();
  int get otherPeople => (checks['other_people'] as num?)?.toInt() ?? 0;

  /// Free Google Maps link for a human look (Maps URLs, no API key).
  Uri get googleMapsUrl => Uri.https('www.google.com', '/maps/search/', {
    'api': '1',
    'query': '${lat.toStringAsFixed(6)},${lng.toStringAsFixed(6)}',
  });
}

/// A place with open reports.
@immutable
class PlaceReportRow {
  const PlaceReportRow({
    required this.source,
    required this.placeId,
    required this.name,
    required this.reports,
    required this.reasons,
    required this.hidden,
    this.lat,
    this.lng,
  });

  factory PlaceReportRow.fromRow(Map<String, dynamic> r) => PlaceReportRow(
    source: r['source'] as String,
    placeId: r['place_id'] as String,
    name: r['name'] as String? ?? 'Removed place',
    lat: (r['lat'] as num?)?.toDouble(),
    lng: (r['lng'] as num?)?.toDouble(),
    reports: (r['reports'] as num?)?.toInt() ?? 0,
    reasons: [
      if (r['reasons'] case final List<dynamic> l) ...l.whereType<String>(),
    ],
    hidden: r['hidden'] as bool? ?? false,
  );

  final String source;
  final String placeId;
  final String name;
  final double? lat;
  final double? lng;
  final int reports;
  final List<String> reasons;
  final bool hidden;
}

/// An active order past its time limit (food.admin_late_orders).
@immutable
class LateOrder {
  const LateOrder({
    required this.orderId,
    required this.code,
    required this.status,
    required this.service,
    required this.reason,
    required this.minutes,
    this.riderId,
    this.isPickup = false,
  });

  factory LateOrder.fromRow(Map<String, dynamic> r) => LateOrder(
    orderId: r['order_id'] as String,
    code: r['code'] as String,
    status: r['status'] as String,
    service: r['service'] as String,
    reason: r['reason'] as String,
    minutes: (r['minutes'] as num).toInt(),
    riderId: r['rider_id'] as String?,
    isPickup: r['fulfilment'] == 'pickup',
  );

  /// The customer collects it: no rider to assign (B365-073).
  final bool isPickup;
  final String orderId;
  final String code;
  final String status;
  final String service;
  final String reason;
  final int minutes;
  final String? riderId;

  bool get canAssign =>
      !isPickup && staffCanAssignRider(service: service, status: status);
}

/// Same rule as food.admin_assign_rider: from the store's yes (Express: from
/// the start) until pick-up.
bool staffCanAssignRider({required String service, required String status}) =>
    const {'accepted', 'preparing', 'ready'}.contains(status) ||
    (service == 'express' && status == 'placed');

/// A rider staff can give an order to (food.admin_rider_choices).
@immutable
class RiderChoice {
  const RiderChoice({
    required this.riderId,
    required this.name,
    required this.publicId,
    required this.online,
    this.km,
  });

  factory RiderChoice.fromRow(Map<String, dynamic> r) => RiderChoice(
    riderId: r['rider_id'] as String,
    name: (r['name'] as String?) ?? 'Rider',
    publicId: (r['public_id'] as String?) ?? '',
    online: (r['online'] as bool?) ?? false,
    km: (r['km'] as num?)?.toDouble(),
  );

  final String riderId;
  final String name;
  final String publicId;
  final bool online;
  final double? km;
}

/// A store that owes pick-up fees (food.admin_store_fees).
@immutable
class StoreFeesRow {
  const StoreFeesRow({
    required this.storeId,
    required this.name,
    required this.owed,
    this.lastPaidAt,
  });

  factory StoreFeesRow.fromRow(Map<String, dynamic> r) => StoreFeesRow(
    storeId: r['store_id'] as String,
    name: r['name'] as String,
    owed: Money((r['owed_centavos'] as num).toInt()),
    lastPaidAt: r['last_paid_at'] == null
        ? null
        : DateTime.parse(r['last_paid_at'] as String),
  );

  final String storeId;
  final String name;
  final Money owed;
  final DateTime? lastPaidAt;
}

/// A rider who holds cash (food.admin_rider_cash).
@immutable
class RiderCashRow {
  const RiderCashRow({
    required this.riderId,
    required this.name,
    required this.publicId,
    required this.owed,
    required this.overLimit,
    this.lastRemitAt,
  });

  factory RiderCashRow.fromRow(Map<String, dynamic> r) => RiderCashRow(
    riderId: r['rider_id'] as String,
    name: (r['name'] as String?) ?? 'Rider',
    publicId: (r['public_id'] as String?) ?? '',
    owed: Money((r['owed_centavos'] as num).toInt()),
    overLimit: (r['over_limit'] as bool?) ?? false,
    lastRemitAt: r['last_remit_at'] == null
        ? null
        : DateTime.parse(r['last_remit_at'] as String),
  );

  final String riderId;
  final String name;
  final String publicId;
  final Money owed;
  final bool overLimit;
  final DateTime? lastRemitAt;
}
