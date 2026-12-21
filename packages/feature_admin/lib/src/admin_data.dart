import 'package:byahe_core/byahe_core.dart';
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
  });

  factory PartnerRow.fromRow(Map<String, dynamic> r) => PartnerRow(
    id: r['id'] as String,
    publicId: r['public_id'] as String,
    role: AppRole.fromWire(r['role'] as String) ?? AppRole.customer,
    status: AccountStatus.fromWire(r['status']),
    name: r['display_name'] as String?,
    phone: r['phone'] as String?,
    createdAt: DateTime.parse(r['created_at'] as String),
  );

  final String id;
  final String publicId;
  final AppRole role;
  final AccountStatus status;
  final String? name;
  final String? phone;
  final DateTime createdAt;
}

class KycRow {
  const KycRow({
    required this.id,
    required this.type,
    required this.status,
    required this.path,
    this.note,
  });

  factory KycRow.fromRow(Map<String, dynamic> r) => KycRow(
    id: r['id'] as String,
    type: r['doc_type'] as String,
    status: r['status'] as String,
    path: r['storage_path'] as String,
    note: r['review_note'] as String?,
  );

  final String id;
  final String type;
  final String status;
  final String path;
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
        'note_needed' => const RejectedFailure('Please write the reason.'),
        _ => const NetworkFailure(),
      };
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

  Future<List<PartnerRow>> partners({required AccountStatus status}) =>
      _guard(() async {
        final rows = await _core
            .from('profiles')
            .select(
              'id, public_id, role, status, display_name, phone, created_at',
            )
            .inFilter('role', ['delivery_rider', 'merchant'])
            .eq('status', status.wire)
            .order('created_at', ascending: true)
            .limit(200);
        return [for (final r in rows) PartnerRow.fromRow(r)];
      });

  Future<List<PartnerRow>> findPeople(String text) => _guard(() async {
    final q = text.trim().toUpperCase();
    final phone = PhoneNumber.tryParse(text)?.e164;
    final rows = await _core
        .from('profiles')
        .select('id, public_id, role, status, display_name, phone, created_at')
        .or(
          phone != null ? 'phone.eq.$phone' : 'public_id.eq.$q',
        )
        .limit(20);
    return [for (final r in rows) PartnerRow.fromRow(r)];
  });

  Future<List<KycRow>> kyc(String userId) => _guard(() async {
    final rows = await _core
        .from('kyc_documents')
        .select('id, doc_type, status, storage_path, review_note')
        .eq('user_id', userId)
        .order('created_at', ascending: true);
    return [for (final r in rows) KycRow.fromRow(r)];
  });

  Future<void> setStatus(String userId, AccountStatus status, {String? note}) =>
      _guard(
        () => _core.rpc<void>(
          'admin_set_account_status',
          params: {
            'p_user_id': userId,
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

  Future<List<Map<String, dynamic>>> stores(String status) => _guard(
    () => _food
        .from('stores')
        .select('id, name, kind, status, street, phone, owner_id, created_at')
        .eq('status', status)
        .order('created_at', ascending: true)
        .limit(200),
  );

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
        .select('id, code, service, status, cash_due_centavos, placed_at');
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
