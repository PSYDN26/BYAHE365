import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_admin/src/admin_screens.dart' show askText;
import 'package:feature_admin/src/bans_admin.dart';
import 'package:feature_orders/feature_orders.dart'
    show failureText, showFailure;
import 'package:feature_profile/feature_profile.dart' show NumberHistoryCard;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// One person in User management (`core.admin_users`).
class UserRow {
  const UserRow({
    required this.id,
    required this.publicId,
    required this.role,
    required this.status,
    required this.roles,
    required this.createdAt,
    this.name,
    this.phone,
    this.email,
    this.lastSignIn,
  });

  factory UserRow.fromRow(Map<String, dynamic> r) => UserRow(
    id: r['id'] as String,
    publicId: r['public_id'] as String,
    name: r['display_name'] as String?,
    phone: r['phone'] as String?,
    email: r['email'] as String?,
    role: AppRole.fromWire(r['role']) ?? AppRole.customer,
    status: AccountStatus.fromWire(r['status']),
    roles: {
      for (final e
          in ((r['roles'] as Map<String, dynamic>?) ?? const {}).entries)
        ?AppRole.fromWire(e.key): AccountStatus.fromWire(e.value),
    },
    createdAt: DateTime.parse(r['created_at'] as String),
    lastSignIn: switch (r['last_sign_in_at']) {
      final String s => DateTime.tryParse(s),
      _ => null,
    },
  );

  final String id;
  final String publicId;
  final String? name;
  final String? phone;
  final String? email;

  /// Staff role, or the first role of a non-staff account.
  final AppRole role;

  /// Account-level status (active, suspended).
  final AccountStatus status;
  final Map<AppRole, AccountStatus> roles;
  final DateTime createdAt;
  final DateTime? lastSignIn;

  bool get isStaff => role.isStaff;
}

/// One audit log line.
class AuditRow {
  const AuditRow({
    required this.at,
    required this.action,
    this.actor,
    this.detail = const {},
  });

  factory AuditRow.fromRow(Map<String, dynamic> r) => AuditRow(
    at: DateTime.parse(r['at'] as String),
    action: r['action'] as String,
    actor: r['actor_public_id'] as String?,
    detail: (r['detail'] as Map<String, dynamic>?) ?? const {},
  );

  final DateTime at;
  final String action;
  final String? actor;
  final Map<String, dynamic> detail;
}

/// Super admin only (level 4); every function checks again on the server.
class UserAdminRepository {
  UserAdminRepository(this._client);

  final SupabaseClient _client;

  SupabaseQuerySchema get _core => _client.schema('core');

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on PostgrestException catch (e) {
      final m = e.message;
      throw m.contains('partner_roles_in_use')
          ? const RejectedFailure(
              'This person is a rider or merchant. Use another account for staff.',
            )
          : m.contains('documents_missing')
          ? const RejectedFailure('Documents are not approved yet.')
          : e.code == '42501'
          ? const RejectedFailure('Only a super admin can do that.')
          : const UnexpectedFailure('Could not finish that. Try again.');
    } on AppFailure {
      rethrow;
    } on Exception catch (_) {
      throw const NetworkFailure();
    }
  }

  Future<List<UserRow>> users({String? query, String? filter}) =>
      _guard(() async {
        final rows = await _core.rpc<List<dynamic>>(
          'admin_users',
          params: {
            'p_query': (query?.trim().isEmpty ?? true) ? null : query!.trim(),
            'p_filter': filter,
            'p_limit': 100,
          },
        );
        return [
          for (final r in rows) UserRow.fromRow(r as Map<String, dynamic>),
        ];
      });

  Future<List<AuditRow>> audit(String userId) => _guard(() async {
    final rows = await _core.rpc<List<dynamic>>(
      'admin_audit',
      params: {'p_user': userId, 'p_limit': 30},
    );
    return [for (final r in rows) AuditRow.fromRow(r as Map<String, dynamic>)];
  });

  Future<void> setAccountStatus(
    String userId,
    AccountStatus status, {
    String? note,
  }) => _guard(
    () => _core.rpc<void>(
      'admin_set_account_status',
      params: {'p_user_id': userId, 'p_status': status.wire, 'p_note': note},
    ),
  );

  Future<void> setRole(String userId, AppRole role) => _guard(
    () => _core.rpc<void>(
      'admin_set_role',
      params: {'p_user_id': userId, 'p_role': role.wire},
    ),
  );

  /// One-time set-up code for a staff email (new staff or password reset).
  Future<String> setupCode(String email, AppRole role) => _guard(
    () => _core.rpc<String>(
      'create_staff_invite',
      params: {'p_email': email.trim(), 'p_role': role.wire},
    ),
  );

  Future<void> signOutEverywhere(String userId) => _guard(
    () => _core.rpc<void>('admin_sign_out_user', params: {'p_user': userId}),
  );
}

final userAdminRepositoryProvider = Provider<UserAdminRepository>(
  (ref) => UserAdminRepository(ref.watch(supabaseClientProvider)),
);

const List<AppRole> _staffRoles = [
  AppRole.csr,
  AppRole.adminManager,
  AppRole.adminExecutive,
  AppRole.superAdmin,
];

const List<(String?, String)> _filters = [
  (null, 'Everyone'),
  ('staff', 'Staff'),
  ('customer', 'Customers'),
  ('delivery_rider', 'Riders'),
  ('merchant', 'Merchants'),
  ('pending', 'Waiting approval'),
  ('suspended', 'Banned'),
];

String _when(DateTime? t) {
  if (t == null) return 'never';
  final l = t.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${l.year}-${two(l.month)}-${two(l.day)} ${two(l.hour)}:${two(l.minute)}';
}

/// Shows a new set-up code once, with copy.
Future<void> showSetupCode(
  BuildContext context,
  String email,
  String code,
) => showDialog<void>(
  context: context,
  builder: (c) => AlertDialog(
    title: const Text('Set-up code'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('For $email. Works once, for 24 hours.', style: context.bText(13)),
        const SizedBox(height: BSpace.md),
        SelectableText(
          code,
          key: const Key('setup-code-value'),
          style: context.bText(26, weight: FontWeight.w800, letterSpacing: 2),
        ),
        const SizedBox(height: BSpace.md),
        Text(
          'Give it to the person in private. They open the staff website, '
          'tap "First time as staff? Set up your account", enter the email '
          'and this code, and choose their password. It is not shown again.',
          style: context.bText(12, color: context.colors.s600),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => unawaited(
          Clipboard.setData(ClipboardData(text: code)),
        ),
        child: const Text('Copy'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(c),
        child: const Text('Done'),
      ),
    ],
  ),
);

/// Admin → User management (super admin): find anyone, see roles and
/// sign-ins, hold or restore accounts, staff roles, set-up codes, sign out
/// everywhere, audit log.
class UserManagement extends ConsumerStatefulWidget {
  const UserManagement({super.key});

  @override
  ConsumerState<UserManagement> createState() => _UserManagementState();
}

class _UserManagementState extends ConsumerState<UserManagement> {
  final _search = TextEditingController();
  String? _filter;
  Future<List<UserRow>>? _rows;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _load() => setState(() {
    _rows = ref
        .read(userAdminRepositoryProvider)
        .users(query: _search.text, filter: _filter);
  });

  Future<void> _run(Future<void> Function() job) async {
    try {
      await job();
    } on AppFailure catch (e) {
      if (mounted) showFailure(context, e);
    }
  }

  Future<void> _addStaff() async {
    final picked = await showDialog<(String, AppRole)>(
      context: context,
      builder: (_) => const _AddStaffDialog(),
    );
    if (picked == null || !mounted) return;
    final (e, role) = picked;
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(e)) {
      showFailure(context, const RejectedFailure('Enter a valid email.'));
      return;
    }
    await _run(() async {
      final code = await ref
          .read(userAdminRepositoryProvider)
          .setupCode(e, role);
      if (mounted) await showSetupCode(context, e, code);
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(BSpace.lg),
      children: [
        BCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'User management',
                      style: context.bText(15, weight: FontWeight.w800),
                    ),
                  ),
                  FilledButton.icon(
                    key: const Key('staff-add'),
                    onPressed: _addStaff,
                    icon: const FaIcon(FA.userPlus, size: 13),
                    label: const Text('Add staff'),
                  ),
                ],
              ),
              const SizedBox(height: BSpace.md),
              TextField(
                key: const Key('user-search'),
                controller: _search,
                decoration: const InputDecoration(
                  hintText: 'Name, mobile number, email or BYAHE id',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
                onSubmitted: (_) => _load(),
              ),
              const SizedBox(height: BSpace.sm),
              Wrap(
                spacing: BSpace.sm,
                runSpacing: BSpace.xs,
                children: [
                  for (final (value, label) in _filters)
                    ChoiceChip(
                      key: Key('user-filter-${value ?? 'all'}'),
                      label: Text(label),
                      selected: _filter == value,
                      onSelected: (_) {
                        _filter = value;
                        _load();
                      },
                    ),
                ],
              ),
              const SizedBox(height: BSpace.md),
              FutureBuilder<List<UserRow>>(
                future: _rows,
                builder: (context, snap) {
                  if (snap.hasError) {
                    return ErrorView(
                      message: failureText(
                        snap.error!,
                        'Could not load users.',
                      ),
                      onRetry: () async => _load(),
                    );
                  }
                  if (!snap.hasData) {
                    return const SizedBox(height: 80, child: LoadingView());
                  }
                  final rows = snap.data!;
                  if (rows.isEmpty) {
                    return Padding(
                      key: const Key('users-empty'),
                      padding: const EdgeInsets.symmetric(vertical: BSpace.lg),
                      child: Center(
                        child: Text(
                          'No one matches.',
                          style: context.bText(13, color: context.colors.s500),
                        ),
                      ),
                    );
                  }
                  return Column(
                    children: [
                      for (final u in rows)
                        _UserTile(
                          user: u,
                          onTap: () async {
                            await showDialog<void>(
                              context: context,
                              builder: (_) => UserDetail(user: u),
                            );
                            _load();
                          },
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _UserTile extends StatelessWidget {
  const _UserTile({required this.user, required this.onTap});

  final UserRow user;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final contact = [?user.phone, ?user.email].join(' · ');
    return InkWell(
      key: Key('user-row-${user.id}'),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: context.colors.s100)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    user.name ?? user.publicId,
                    style: context.bText(13, weight: FontWeight.w700),
                  ),
                  Text(
                    '${user.publicId}${contact.isEmpty ? '' : ' · $contact'}',
                    style: context.bText(11, color: context.colors.s500),
                  ),
                ],
              ),
            ),
            Wrap(
              spacing: 4,
              children: [
                for (final e in user.roles.entries)
                  Tag(
                    e.value == AccountStatus.active
                        ? e.key.label
                        : '${e.key.label} (${e.value == AccountStatus.pendingReview ? 'waiting' : e.value.name})',
                    size: 10,
                    background: e.key.isStaff
                        ? context.colors.cream
                        : context.colors.mint,
                    foreground: e.key.isStaff
                        ? context.colors.orangeText
                        : context.colors.greenDark,
                  ),
                if (user.status == AccountStatus.suspended)
                  Tag(
                    user.isStaff ? 'On hold' : 'Banned',
                    size: 10,
                    background: context.colors.cream,
                    foreground: context.colors.danger,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AddStaffDialog extends StatefulWidget {
  const _AddStaffDialog();

  @override
  State<_AddStaffDialog> createState() => _AddStaffDialogState();
}

class _AddStaffDialogState extends State<_AddStaffDialog> {
  final _email = TextEditingController();
  AppRole _role = AppRole.csr;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Add staff'),
    content: SizedBox(
      width: 400,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const Key('staff-new-email'),
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(labelText: 'Work email'),
          ),
          const SizedBox(height: BSpace.md),
          DropdownButtonFormField<AppRole>(
            key: const Key('staff-new-role'),
            initialValue: _role,
            decoration: const InputDecoration(labelText: 'Role'),
            items: [
              for (final r in _staffRoles)
                DropdownMenuItem(value: r, child: Text(r.label)),
            ],
            onChanged: (v) => setState(() => _role = v ?? _role),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const Key('staff-new-save'),
        onPressed: () => Navigator.pop(context, (_email.text.trim(), _role)),
        child: const Text('Make set-up code'),
      ),
    ],
  );
}

/// Details and actions for one person.
class UserDetail extends ConsumerStatefulWidget {
  const UserDetail({required this.user, super.key});

  final UserRow user;

  @override
  ConsumerState<UserDetail> createState() => _UserDetailState();
}

class _UserDetailState extends ConsumerState<UserDetail> {
  late Future<List<AuditRow>> _audit = ref
      .read(userAdminRepositoryProvider)
      .audit(widget.user.id);
  bool _busy = false;

  UserRow get u => widget.user;

  Future<void> _do(Future<void> Function() job, {String? done}) async {
    setState(() => _busy = true);
    try {
      await job();
      if (!mounted) return;
      if (done != null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(done)));
      }
      setState(() {
        _audit = ref.read(userAdminRepositoryProvider).audit(u.id);
      });
    } on AppFailure catch (e) {
      if (mounted) showFailure(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.read(userAdminRepositoryProvider);
    final held = u.status == AccountStatus.suspended;
    return AlertDialog(
      title: Text(u.name ?? u.publicId),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _line('BYAHE id', u.publicId),
              if (u.phone != null) _line('Mobile', u.phone!),
              if (u.email != null) _line('Email', u.email!),
              _line(
                'Roles',
                u.roles.entries
                    .map(
                      (e) => '${e.key.label} (${e.value.label.toLowerCase()})',
                    )
                    .join(', '),
              ),
              _line(
                'Account',
                !held
                    ? 'Active'
                    : u.isStaff
                    ? 'On hold'
                    : 'Banned',
              ),
              _line('Joined', _when(u.createdAt)),
              _line('Last sign-in', _when(u.lastSignIn)),
              const SizedBox(height: BSpace.md),
              Wrap(
                spacing: BSpace.sm,
                runSpacing: BSpace.sm,
                children: [
                  // Everyone else is banned below (B365-077).
                  if (u.isStaff)
                    OutlinedButton(
                      key: const Key('user-hold'),
                      onPressed: _busy
                          ? null
                          : () async {
                              if (held) {
                                await _do(
                                  () => repo.setAccountStatus(
                                    u.id,
                                    AccountStatus.active,
                                  ),
                                  done: 'Account restored.',
                                );
                                return;
                              }
                              final note = await askText(
                                context,
                                'Why put this account on hold?',
                              );
                              if (note == null || note.trim().isEmpty) return;
                              await _do(
                                () => repo.setAccountStatus(
                                  u.id,
                                  AccountStatus.suspended,
                                  note: note,
                                ),
                                done: 'Account on hold and signed out.',
                              );
                            },
                      child: Text(held ? 'Restore account' : 'Put on hold'),
                    ),
                  OutlinedButton(
                    key: const Key('user-sign-out'),
                    onPressed: _busy
                        ? null
                        : () => _do(
                            () => repo.signOutEverywhere(u.id),
                            done: 'Signed out of every device.',
                          ),
                    child: const Text('Sign out everywhere'),
                  ),
                  if (u.isStaff && u.email != null)
                    OutlinedButton(
                      key: const Key('user-new-code'),
                      onPressed: _busy
                          ? null
                          : () => _do(() async {
                              final code = await repo.setupCode(
                                u.email!,
                                u.role,
                              );
                              if (!context.mounted) return;
                              await showSetupCode(context, u.email!, code);
                            }),
                      child: const Text('New set-up code (reset password)'),
                    ),
                ],
              ),
              if (!u.isStaff) ...[
                const SizedBox(height: BSpace.md),
                NumberHistoryCard(userId: u.id),
                const SizedBox(height: BSpace.md),
                PersonBans(
                  userId: u.id,
                  onChanged: () => setState(() {
                    _audit = ref.read(userAdminRepositoryProvider).audit(u.id);
                  }),
                ),
              ],
              const SizedBox(height: BSpace.md),
              DropdownButtonFormField<AppRole>(
                key: const Key('user-role'),
                initialValue: u.isStaff ? u.role : null,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: u.isStaff ? 'Staff role' : 'Make staff',
                  helperText: u.isStaff
                      ? 'Choose Customer to remove staff access.'
                      : 'Staff numbers cannot also be customer, rider or merchant.',
                ),
                items: [
                  for (final r in _staffRoles)
                    DropdownMenuItem(value: r, child: Text(r.label)),
                  if (u.isStaff)
                    const DropdownMenuItem(
                      value: AppRole.customer,
                      child: Text('Customer (remove staff access)'),
                    ),
                ],
                onChanged: _busy
                    ? null
                    : (r) {
                        if (r == null || r == u.role) return;
                        unawaited(
                          _do(() => repo.setRole(u.id, r), done: 'Role saved.'),
                        );
                      },
              ),
              const SizedBox(height: BSpace.lg),
              Text(
                'Recent activity',
                style: context.bText(13, weight: FontWeight.w700),
              ),
              FutureBuilder<List<AuditRow>>(
                future: _audit,
                builder: (context, snap) {
                  if (snap.hasError) {
                    return Text(
                      'Could not load activity.',
                      style: context.bText(12, color: context.colors.s500),
                    );
                  }
                  if (!snap.hasData) {
                    return const SizedBox(height: 40, child: LoadingView());
                  }
                  if (snap.data!.isEmpty) {
                    return Text(
                      'Nothing yet.',
                      style: context.bText(12, color: context.colors.s500),
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final a in snap.data!)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            '${_when(a.at)} · ${a.action}'
                            '${a.actor == null ? '' : ' · by ${a.actor}'}',
                            style: context.bText(
                              11,
                              color: context.colors.s600,
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }

  Widget _line(String k, String v) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 110,
          child: Text(k, style: context.bText(12, color: context.colors.s500)),
        ),
        Expanded(child: Text(v, style: context.bText(12))),
      ],
    ),
  );
}
