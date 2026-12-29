import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/feature_orders.dart' show failureText;
import 'package:feature_profile/feature_profile.dart' show NumberHistoryCard;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// One ban in the staff list (`core.admin_bans`).
class BanRow {
  const BanRow({
    required this.id,
    required this.scope,
    required this.reason,
    required this.createdAt,
    this.userId,
    this.publicId,
    this.name,
    this.phone,
    this.last4,
    this.note,
    this.createdBy,
    this.endsAt,
    this.appeal,
    this.endedAt,
    this.endedBy,
    this.endNote,
  });

  factory BanRow.fromRow(Map<String, dynamic> r) => BanRow(
    id: (r['id'] as num).toInt(),
    scope: BanScope.fromWire(r['scope']),
    reason: BanReason.fromWire(r['reason']),
    createdAt: DateTime.parse(r['created_at'] as String),
    userId: r['user_id'] as String?,
    publicId: r['public_id'] as String?,
    name: r['name'] as String?,
    phone: r['phone'] as String?,
    last4: r['phone_last4'] as String?,
    note: r['note'] as String?,
    createdBy: r['created_by'] as String?,
    endsAt: DateTime.tryParse(r['ends_at'] as String? ?? ''),
    appeal: r['appeal'] as String?,
    endedAt: DateTime.tryParse(r['ended_at'] as String? ?? ''),
    endedBy: r['ended_by'] as String?,
    endNote: r['end_note'] as String?,
  );

  final int id;
  final BanScope scope;
  final BanReason reason;
  final DateTime createdAt;
  final String? userId;
  final String? publicId;
  final String? name;
  final String? phone;
  final String? last4;
  final String? note;
  final String? createdBy;
  final DateTime? endsAt;
  final String? appeal;
  final DateTime? endedAt;
  final String? endedBy;
  final String? endNote;

  /// Who, also when there is no account (then only the last digits are kept).
  String get who =>
      name ??
      publicId ??
      (last4 == null ? 'Deleted account' : 'Number ending in $last4');
}

/// The person behind a number and what a ban would touch
/// (`core.admin_ban_lookup`).
class BanTarget {
  const BanTarget({
    required this.phone,
    this.userId,
    this.name,
    this.publicId,
    this.staff = false,
    this.roles = const {},
    this.banned = const {},
    this.pastBans = 0,
    this.cashOwed = Money.zero,
    this.work = const {},
  });

  factory BanTarget.fromJson(Map<String, dynamic> j) => BanTarget(
    phone: j['phone'] as String,
    userId: j['user_id'] as String?,
    name: j['name'] as String?,
    publicId: j['public_id'] as String?,
    staff: j['staff'] == true,
    roles: {
      for (final e in ((j['roles'] as Map?) ?? const {}).entries)
        ?AppRole.fromWire(e.key): AccountStatus.fromWire(e.value),
    },
    banned: {
      for (final s in (j['banned'] as List?) ?? const []) BanScope.fromWire(s),
    },
    pastBans: (j['past_bans'] as num?)?.toInt() ?? 0,
    cashOwed: Money((j['cash_owed_centavos'] as num?)?.toInt() ?? 0),
    work: {
      for (final e in ((j['work'] as Map?) ?? const {}).entries)
        BanScope.fromWire(e.key): {
          for (final n in (e.value as Map).entries)
            '${n.key}': (n.value as num).toInt(),
        },
    },
  );

  final String phone;
  final String? userId;
  final String? name;
  final String? publicId;
  final bool staff;
  final Map<AppRole, AccountStatus> roles;

  /// Scopes that already have a running ban.
  final Set<BanScope> banned;
  final int pastBans;
  final Money cashOwed;
  final Map<BanScope, Map<String, int>> work;

  /// What happens to open orders when the ban starts, in plain words.
  List<String> effects(BanScope scope) {
    int n(String key) => work[scope]?[key] ?? 0;
    String orders(int c) => c == 1 ? '1 order' : '$c orders';
    final cash =
        'Holds ${cashOwed.format()} of Byahe365 cash. It stays on the '
        'Rider cash page.';
    return [
      for (final (key, what) in const [
        ('to_release', 'not picked up yet: another rider takes it.'),
        (
          'to_finish',
          'already picked up: the rider finishes it first, then the Rider '
              'app closes.',
        ),
        ('store_cancel', 'of the store: cancelled, the customers are told.'),
        ('store_on_the_way', 'of the store on the way: delivered as normal.'),
        ('own_cancel', 'that this person placed: cancelled.'),
        (
          'own_going_on',
          'that this person placed, already in preparation or on the way: '
              'goes on.',
        ),
      ])
        if (n(key) > 0) '${orders(n(key))} $what',
      if (cashOwed.centavos > 0 && scope != BanScope.merchant) cash,
    ];
  }
}

/// What the server did when the ban started.
class BanResult {
  const BanResult({this.deposits = const [], this.finishing = false});

  factory BanResult.fromJson(Map<String, dynamic> j) => BanResult(
    deposits: [for (final c in (j['deposits'] as List?) ?? const []) '$c'],
    finishing: j['finishing'] == true,
  );

  /// Cancelled orders whose customer already paid the store a deposit.
  final List<String> deposits;
  final bool finishing;
}

/// Managers and up; every function checks again on the server.
class BanRepository {
  BanRepository(this._client);

  final SupabaseClient _client;

  SupabaseQuerySchema get _core => _client.schema('core');

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on PostgrestException catch (e) {
      throw switch (e.message) {
        'not_allowed' => const RejectedFailure('Your role cannot do this.'),
        'staff_account' => const RejectedFailure(
          'This is a staff account. A super admin puts it on hold in User '
          'management.',
        ),
        'already_banned' => const RejectedFailure(
          'This ban is already running. Refresh the list.',
        ),
        'bad_phone' => const RejectedFailure(
          'Enter a PH mobile number, like 0917 123 4567.',
        ),
        'reason_required' => const RejectedFailure(
          'Write why you lift the ban.',
        ),
        'not_found' => const RejectedFailure(
          'Not found. The ban may have ended. Refresh the list.',
        ),
        _ => const UnexpectedFailure('Could not finish that. Try again.'),
      };
    } on AppFailure {
      rethrow;
    } on Exception catch (_) {
      throw const NetworkFailure();
    }
  }

  Future<BanTarget> lookup({String? userId, PhoneNumber? phone}) => _guard(
    () async => BanTarget.fromJson(
      await _core.rpc<Map<String, dynamic>>(
        'admin_ban_lookup',
        params: {'p_user': userId, 'p_phone': phone?.e164},
      ),
    ),
  );

  /// [days] null = no end date.
  Future<BanResult> ban(
    BanTarget target,
    BanScope scope,
    BanReason reason, {
    int? days,
    String? note,
  }) => _guard(
    () async => BanResult.fromJson(
      await _core.rpc<Map<String, dynamic>>(
        'admin_ban',
        params: {
          'p_scope': scope.wire,
          'p_reason': reason.wire,
          'p_user': target.userId,
          'p_phone': target.phone,
          'p_days': days,
          'p_note': note,
        },
      ),
    ),
  );

  Future<void> lift(int id, String note) => _guard(
    () =>
        _core.rpc<void>('admin_lift_ban', params: {'p_id': id, 'p_note': note}),
  );

  Future<List<BanRow>> list({
    String? query,
    bool ended = false,
    String? userId,
  }) => _guard(() async {
    final rows = await _core.rpc<List<dynamic>>(
      'admin_bans',
      params: {'p_query': query, 'p_ended': ended, 'p_user': userId},
    );
    return [for (final r in rows) BanRow.fromRow(r as Map<String, dynamic>)];
  });
}

final banRepositoryProvider = Provider<BanRepository>(
  (ref) => BanRepository(ref.watch(supabaseClientProvider)),
);

/// Admin → Bans: running and ended bans, requests for a review first, and
/// "Ban a number" for a number with or without an account (B365-077).
class BansAdmin extends ConsumerStatefulWidget {
  const BansAdmin({super.key});

  @override
  ConsumerState<BansAdmin> createState() => _BansAdminState();
}

class _BansAdminState extends ConsumerState<BansAdmin> {
  final _search = TextEditingController();
  bool _ended = false;
  late Future<List<BanRow>> _rows;

  @override
  void initState() {
    super.initState();
    _rows = _fetch();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<List<BanRow>> _fetch() => ref
      .read(banRepositoryProvider)
      .list(query: _search.text.trim(), ended: _ended);

  void _load() => setState(() {
    _rows = _fetch();
  });

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(BSpace.lg),
    children: [
      Row(
        children: [
          Expanded(
            child: TextField(
              key: const Key('ban-search'),
              controller: _search,
              decoration: const InputDecoration(
                hintText: 'Full mobile number, last 4 digits, name or BYAHE id',
                prefixIcon: Icon(Icons.search_rounded),
              ),
              onSubmitted: (_) => _load(),
            ),
          ),
          const SizedBox(width: BSpace.md),
          FilledButton.icon(
            key: const Key('ban-number'),
            onPressed: () async {
              if (await showBanDialog(context)) _load();
            },
            icon: const FaIcon(FA.ban, size: 13),
            label: const Text('Ban a number'),
          ),
        ],
      ),
      const SizedBox(height: BSpace.sm),
      Wrap(
        spacing: BSpace.sm,
        children: [
          for (final (ended, label) in const [
            (false, 'Running'),
            (true, 'Ended'),
          ])
            ChoiceChip(
              key: Key('ban-tab-$label'),
              label: Text(label),
              selected: _ended == ended,
              onSelected: (_) {
                _ended = ended;
                _load();
              },
            ),
        ],
      ),
      const SizedBox(height: BSpace.md),
      FutureBuilder<List<BanRow>>(
        future: _rows,
        builder: (context, snap) {
          if (snap.hasError) {
            return ErrorView(
              message: failureText(snap.error!, 'Could not load bans.'),
              onRetry: () async => _load(),
            );
          }
          if (snap.connectionState != ConnectionState.done) {
            return const SizedBox(height: 80, child: LoadingView());
          }
          if (snap.data!.isEmpty) {
            return EmptyView(
              icon: Icons.block_rounded,
              title: _ended ? 'No ended bans' : 'No one is banned',
              message: 'Bans show here with the reason and the end date.',
            );
          }
          return Column(
            children: [
              for (final b in snap.data!)
                Padding(
                  padding: const EdgeInsets.only(bottom: BSpace.sm),
                  child: _BanTile(ban: b, onChanged: _load),
                ),
            ],
          );
        },
      ),
    ],
  );
}

/// Running bans of one person and a button to add one. Used in Partners and
/// in User management.
class PersonBans extends ConsumerStatefulWidget {
  const PersonBans({
    required this.userId,
    required this.onChanged,
    this.scope,
    super.key,
  });

  final String userId;

  /// Chosen first in the dialog.
  final BanScope? scope;
  final VoidCallback onChanged;

  @override
  ConsumerState<PersonBans> createState() => _PersonBansState();
}

class _PersonBansState extends ConsumerState<PersonBans> {
  late Future<List<BanRow>> _rows = _fetch();

  Future<List<BanRow>> _fetch() =>
      ref.read(banRepositoryProvider).list(userId: widget.userId);

  @override
  void didUpdateWidget(PersonBans old) {
    super.didUpdateWidget(old);
    if (old.userId != widget.userId) _rows = _fetch();
  }

  Future<void> _ban() async {
    final banned = await showBanDialog(
      context,
      userId: widget.userId,
      scope: widget.scope,
    );
    if (banned && mounted) _changed();
  }

  void _changed() {
    setState(() {
      _rows = _fetch();
    });
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      FutureBuilder<List<BanRow>>(
        future: _rows,
        builder: (context, snap) => snap.hasError
            ? Text(
                failureText(snap.error!, 'Could not load bans.'),
                style: context.bText(12, color: context.colors.danger),
              )
            : Column(
                children: [
                  for (final b in snap.data ?? const <BanRow>[])
                    Padding(
                      padding: const EdgeInsets.only(bottom: BSpace.sm),
                      child: _BanTile(ban: b, onChanged: _changed),
                    ),
                ],
              ),
      ),
      ActionButton(
        key: const Key('person-ban'),
        label: 'Ban this person',
        icon: Icons.block_rounded,
        variant: ActionButtonVariant.danger,
        // Not awaited: the button must not spin behind the dialog.
        onPressed: () async => unawaited(_ban()),
      ),
    ],
  );
}

class _BanTile extends ConsumerWidget {
  const _BanTile({required this.ban, required this.onChanged});

  final BanRow ban;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final small = context.bText(12, color: context.colors.s600, height: 1.5);
    final by = ban.createdBy == null ? '' : ' by ${ban.createdBy}';
    return BCard(
      key: Key('ban-row-${ban.id}'),
      border: ban.appeal != null && ban.endedAt == null
          ? context.colors.orangeText
          : context.colors.s200,
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: BSpace.sm,
                  runSpacing: BSpace.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      ban.who,
                      style: context.bText(14, weight: FontWeight.w800),
                    ),
                    Tag(
                      ban.scope.label,
                      background: context.colors.dangerBg,
                      foreground: context.colors.danger,
                    ),
                    if (ban.appeal != null && ban.endedAt == null)
                      Tag(
                        'Asks for a review',
                        background: context.colors.cream,
                        foreground: context.colors.orangeText,
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                if (ban.phone != null || ban.publicId != null)
                  Text(
                    [?ban.publicId, ?ban.phone].join(' · '),
                    style: small,
                  ),
                Text(ban.reason.label, style: small),
                Text(
                  'Since ${manilaDateTime(ban.createdAt)}$by · '
                  '${switch (ban.endsAt) {
                    final t? => 'ends ${manilaDateTime(t)}',
                    _ => 'no end date',
                  }}',
                  style: small,
                ),
                if (ban.note != null)
                  Text('Staff note: ${ban.note}', style: small),
                if (ban.appeal != null)
                  Text(
                    'The person says: ${ban.appeal}',
                    style: context.bText(
                      12,
                      weight: FontWeight.w700,
                      height: 1.5,
                    ),
                  ),
                if (ban.endedAt case final t?)
                  Text(
                    'Ended ${manilaDateTime(t)}'
                    '${ban.endedBy == null ? ' (end date)' : ' by ${ban.endedBy}'}'
                    '${ban.endNote == null ? '' : ': ${ban.endNote}'}',
                    style: small,
                  ),
              ],
            ),
          ),
          if (ban.endedAt == null)
            TextButton(
              key: Key('ban-lift-${ban.id}'),
              onPressed: () async {
                final lifted = await showDialog<bool>(
                  context: context,
                  builder: (_) => _LiftDialog(ban: ban),
                );
                if (lifted ?? false) onChanged();
              },
              child: const Text('Lift ban'),
            ),
        ],
      ),
    );
  }
}

class _LiftDialog extends ConsumerStatefulWidget {
  const _LiftDialog({required this.ban});

  final BanRow ban;

  @override
  ConsumerState<_LiftDialog> createState() => _LiftDialogState();
}

class _LiftDialogState extends ConsumerState<_LiftDialog> {
  final _note = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    try {
      await ref
          .read(banRepositoryProvider)
          .lift(widget.ban.id, _note.text.trim());
      if (mounted) Navigator.pop(context, true);
    } on AppFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Lift the ban of ${widget.ban.who}?'),
    content: SizedBox(
      width: 420,
      child: TextField(
        key: const Key('ban-lift-note'),
        controller: _note,
        autofocus: true,
        maxLength: 300,
        decoration: InputDecoration(
          labelText: 'Why? (staff only)',
          errorText: _error,
          errorMaxLines: 3,
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: const Text('Cancel'),
      ),
      ActionButton(
        key: const Key('ban-lift-save'),
        label: 'Lift ban',
        expand: false,
        onPressed: _save,
      ),
    ],
  );
}

/// Bans a person ([userId]) or asks for a number first. True when banned.
Future<bool> showBanDialog(
  BuildContext context, {
  String? userId,
  BanScope? scope,
}) async {
  final done = await showDialog<BanResult>(
    context: context,
    builder: (_) => _BanDialog(userId: userId, scope: scope),
  );
  if (done == null) return false;
  if (context.mounted) {
    if (done.deposits.isNotEmpty) {
      // Money that a customer already gave to the store: staff must act.
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Banned. Deposits to give back'),
          content: SizedBox(
            width: 420,
            child: Text(
              'These cancelled orders had a deposit paid to the store: '
              '${done.deposits.join(', ')}. Help the customers get it back.',
              key: const Key('ban-deposits'),
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            done.finishing
                ? 'Banned. The rider finishes one delivery first.'
                : 'Banned.',
          ),
        ),
      );
    }
  }
  return true;
}

const List<(int?, String)> _lengths = [
  (null, 'No end date'),
  (7, '7 days'),
  (30, '30 days'),
  (90, '90 days'),
];

class _BanDialog extends ConsumerStatefulWidget {
  const _BanDialog({this.userId, this.scope});

  final String? userId;
  final BanScope? scope;

  @override
  ConsumerState<_BanDialog> createState() => _BanDialogState();
}

class _BanDialogState extends ConsumerState<_BanDialog> {
  final _phone = TextEditingController();
  final _note = TextEditingController();
  BanTarget? _target;
  BanScope? _scope;
  BanReason? _reason;
  int? _days;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.userId != null) unawaited(_find());
  }

  @override
  void dispose() {
    _phone.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _find() async {
    final phone = PhoneNumber.tryParse(_phone.text);
    if (widget.userId == null && phone == null) {
      setState(() => _error = 'Enter a PH mobile number, like 0917 123 4567.');
      return;
    }
    try {
      final t = await ref
          .read(banRepositoryProvider)
          .lookup(userId: widget.userId, phone: phone);
      if (!mounted) return;
      setState(() {
        _error = null;
        _target = t;
        _scope = t.banned.contains(widget.scope) ? null : widget.scope;
      });
    } on AppFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _save() async {
    final scope = _scope;
    final reason = _reason;
    if (scope == null || reason == null) {
      setState(() => _error = 'Choose what to ban and the reason.');
      return;
    }
    try {
      final note = _note.text.trim();
      final done = await ref
          .read(banRepositoryProvider)
          .ban(
            _target!,
            scope,
            reason,
            days: _days,
            note: note.isEmpty ? null : note,
          );
      if (mounted) Navigator.pop(context, done);
    } on AppFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = _target;
    return AlertDialog(
      title: Text(widget.userId == null ? 'Ban a number' : 'Ban this person'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (t == null && widget.userId == null)
                TextField(
                  key: const Key('ban-phone'),
                  controller: _phone,
                  autofocus: true,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Mobile number',
                    hintText: '09XX XXX XXXX',
                  ),
                  onSubmitted: (_) => unawaited(_find()),
                )
              else if (t == null && _error == null)
                const SizedBox(height: 80, child: LoadingView()),
              if (t != null) ..._form(context, t),
              if (_error case final e?)
                Padding(
                  padding: const EdgeInsets.only(top: BSpace.sm),
                  child: Text(
                    e,
                    key: const Key('ban-error'),
                    style: context.bText(13, color: context.colors.danger),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        if (t == null && widget.userId == null)
          ActionButton(
            key: const Key('ban-find'),
            label: 'Next',
            expand: false,
            onPressed: _find,
          ),
        if (t != null && !t.staff)
          ActionButton(
            key: const Key('ban-save'),
            label: 'Ban',
            expand: false,
            variant: ActionButtonVariant.danger,
            onPressed: _save,
          ),
      ],
    );
  }

  List<Widget> _form(BuildContext context, BanTarget t) {
    final small = context.bText(12, color: context.colors.s600, height: 1.5);
    final phone = PhoneNumber.tryParse(t.phone)?.display ?? t.phone;
    if (t.staff) {
      return [
        Text(
          '$phone is a staff account. A super admin puts it on hold in User '
          'management.',
          key: const Key('ban-staff'),
        ),
      ];
    }
    final effects = _scope == null ? const <String>[] : t.effects(_scope!);
    return [
      Text(
        t.userId == null ? phone : '${t.name ?? t.publicId} · $phone',
        style: context.bText(14, weight: FontWeight.w800),
      ),
      Text(
        t.userId == null
            ? 'No account yet. The ban starts when this number signs up.'
            : t.roles.entries
                  .map((e) => '${e.key.label}: ${e.value.label}')
                  .join(' · '),
        style: small,
      ),
      if (t.pastBans > 0)
        Text(
          t.pastBans == 1
              ? 'Was banned 1 time before.'
              : 'Was banned ${t.pastBans} times before.',
          key: const Key('ban-past'),
          style: small,
        ),
      const SizedBox(height: BSpace.sm),
      NumberHistoryCard(phone: t.phone),
      const SizedBox(height: BSpace.md),
      Wrap(
        spacing: BSpace.sm,
        runSpacing: BSpace.xs,
        children: [
          for (final s in BanScope.values)
            ChoiceChip(
              key: Key('ban-scope-${s.wire}'),
              label: Text(
                t.banned.contains(s) ? '${s.label} (banned)' : s.label,
              ),
              selected: _scope == s,
              onSelected: t.banned.contains(s)
                  ? null
                  : (_) => setState(() => _scope = s),
            ),
        ],
      ),
      const SizedBox(height: BSpace.md),
      DropdownButtonFormField<BanReason>(
        key: const Key('ban-reason'),
        initialValue: _reason,
        isExpanded: true,
        decoration: const InputDecoration(
          labelText: 'Reason',
          helperText: 'The person sees this reason.',
        ),
        items: [
          for (final r in BanReason.values)
            DropdownMenuItem(value: r, child: Text(r.label)),
        ],
        onChanged: (r) => setState(() => _reason = r),
      ),
      const SizedBox(height: BSpace.md),
      DropdownButtonFormField<int?>(
        key: const Key('ban-days'),
        initialValue: _days,
        decoration: const InputDecoration(labelText: 'How long'),
        items: [
          for (final (d, label) in _lengths)
            DropdownMenuItem(value: d, child: Text(label)),
        ],
        onChanged: (d) => setState(() => _days = d),
      ),
      const SizedBox(height: BSpace.md),
      TextField(
        key: const Key('ban-note'),
        controller: _note,
        maxLength: 500,
        decoration: const InputDecoration(
          labelText: 'Note for staff (optional)',
          helperText: 'The person does not see this.',
        ),
      ),
      for (final e in effects)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text('• $e', style: small),
        ),
    ];
  }
}
