import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_admin/src/admin_data.dart';
import 'package:feature_admin/src/late_orders.dart';
import 'package:feature_admin/src/relay_usage.dart';
import 'package:feature_admin/src/store_moves_review.dart';
import 'package:feature_orders/feature_orders.dart';
import 'package:feature_profile/feature_profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

Future<String?> askText(
  BuildContext context,
  String title, {
  String label = 'Reason',
  String? initial,
}) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: c,
        autofocus: true,
        maxLength: 300,
        decoration: InputDecoration(labelText: label),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, c.text.trim()),
          child: const Text('OK'),
        ),
      ],
    ),
  ).whenComplete(c.dispose);
}

Future<void> _run(BuildContext context, Future<void> Function() action) async {
  try {
    await action();
  } on AppFailure catch (e) {
    if (context.mounted) showFailure(context, e);
  }
}

String _ago(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inDays > 0) return '${d.inDays} d ago';
  if (d.inHours > 0) return '${d.inHours} h ago';
  return '${d.inMinutes} min ago';
}

// ------------------------------------------------------------- dashboard
class AdminDashboard extends ConsumerWidget {
  const AdminDashboard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final counts = ref.watch(adminCountsProvider);
    return counts.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(
        message: failureText(e, 'Could not load the dashboard.'),
        onRetry: () async => ref.invalidate(adminCountsProvider),
      ),
      data: (c) {
        final tiles = [
          (
            'Partners waiting',
            c['partners_pending'],
            FA.idCard,
            context.colors.orangeText,
            context.colors.cream,
          ),
          (
            'Documents to check',
            c['kyc_pending'],
            FA.fileLines,
            context.colors.orangeText,
            context.colors.cream,
          ),
          (
            'Stores waiting',
            c['stores_pending'],
            FA.store,
            context.colors.orangeText,
            context.colors.cream,
          ),
          (
            'Store moves',
            c['store_moves_pending'],
            FA.locationDot,
            context.colors.orangeText,
            context.colors.cream,
          ),
          (
            'Open reports',
            c['reports_open'],
            FA.flag,
            context.colors.danger,
            context.colors.dangerBg,
          ),
          (
            'Active orders',
            c['orders_active'],
            FA.receipt,
            context.colors.green,
            context.colors.mint,
          ),
          (
            'Late orders',
            c['orders_late'],
            FA.triangleExclamation,
            context.colors.danger,
            context.colors.dangerBg,
          ),
          (
            'Open support',
            c['support_open'],
            FA.headset,
            context.colors.orangeText,
            context.colors.cream,
          ),
          (
            'Orders today',
            c['orders_today'],
            FA.calendarDay,
            context.colors.green,
            context.colors.mint,
          ),
          (
            'Delivered today',
            c['delivered_today'],
            FA.circleCheck,
            context.colors.okText,
            context.colors.okBg,
          ),
        ];
        final alerts = ref.watch(opsAlertsProvider).value ?? const [];
        return RefreshIndicator(
          onRefresh: () async {
            ref
              ..invalidate(adminCountsProvider)
              ..invalidate(opsAlertsProvider)
              ..invalidate(relayUsageProvider);
          },
          child: ListView(
            padding: const EdgeInsets.all(BSpace.lg),
            children: [
              if (alerts.isNotEmpty) ...[
                const Eyebrow('Active alerts'),
                const SizedBox(height: BSpace.sm),
                for (final a in alerts)
                  Padding(
                    padding: const EdgeInsets.only(bottom: BSpace.md),
                    child: BCard(
                      color: context.colors.cream,
                      border: context.colors.orange,
                      child: Row(
                        children: [
                          IconTile(
                            FA.triangleExclamation,
                            color: context.colors.orangeText,
                            background: context.colors.surface,
                            size: 40,
                            iconSize: 16,
                          ),
                          const SizedBox(width: BSpace.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  a.text,
                                  style: context.bText(
                                    14,
                                    weight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _ago(a.at),
                                  style: context.bText(
                                    11,
                                    color: context.colors.s600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: BSpace.sm),
                          ActionButton(
                            label: 'Resolve',
                            expand: false,
                            variant: ActionButtonVariant.outline,
                            onPressed: () async {
                              await ref
                                  .read(adminRepositoryProvider)
                                  .resolveAlert(a.id);
                              ref.invalidate(opsAlertsProvider);
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: BSpace.sm),
              ],
              const Eyebrow('Overview'),
              const SizedBox(height: BSpace.sm),
              LayoutBuilder(
                builder: (context, constraints) {
                  const spacing = BSpace.md;
                  final cols = (constraints.maxWidth / 210).floor().clamp(1, 4);
                  final width =
                      (constraints.maxWidth - spacing * (cols - 1)) / cols;
                  return Wrap(
                    spacing: spacing,
                    runSpacing: spacing,
                    children: [
                      for (final (label, n, icon, fg, bg) in tiles)
                        SizedBox(
                          width: width,
                          child: BCard(
                            border: context.colors.s200,
                            padding: const EdgeInsets.all(18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                IconTile(
                                  icon,
                                  color: fg,
                                  background: bg,
                                  size: 40,
                                  iconSize: 16,
                                  radius: 12,
                                ),
                                const SizedBox(height: BSpace.md),
                                Text(
                                  '${n ?? 0}',
                                  style: context.bText(
                                    28,
                                    weight: FontWeight.w900,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  label,
                                  style: context.bText(
                                    12,
                                    weight: FontWeight.w700,
                                    color: context.colors.s500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
              const RelayUsageCard(),
            ],
          ),
        );
      },
    );
  }
}

// --------------------------------------------------------------- partners
// ignore: specify_nonobvious_property_types, Riverpod 3 has no public family type name.
final _partnersProvider =
    FutureProvider.family<List<PartnerRow>, AccountStatus>(
      (ref, s) => ref.watch(adminRepositoryProvider).partners(status: s),
    );
// ignore: specify_nonobvious_property_types, Riverpod 3 has no public family type name.
final _kycProvider =
    FutureProvider.family<List<KycRow>, ({String id, AppRole role})>(
      (ref, p) => ref.watch(adminRepositoryProvider).kyc(p.id, p.role),
    );

const List<AccountStatus> _partnerStatuses = [
  AccountStatus.pendingReview,
  AccountStatus.active,
  AccountStatus.suspended,
];

class PartnersReview extends ConsumerStatefulWidget {
  const PartnersReview({super.key});

  @override
  ConsumerState<PartnersReview> createState() => _PartnersReviewState();
}

class _PartnersReviewState extends ConsumerState<PartnersReview> {
  AccountStatus _status = AccountStatus.pendingReview;
  PartnerRow? _open;

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(_partnersProvider(_status));
    final open = _open;
    final tabIndex = _partnerStatuses.indexOf(_status);
    final count = list.value?.length ?? 0;

    final listPane = Column(
      children: [
        UnderTabs(
          const ['Waiting', 'Active', 'Suspended'],
          tabIndex,
          (i) => setState(() {
            _status = _partnerStatuses[i];
            _open = null;
          }),
          counts: count > 0 ? {tabIndex: count} : const {},
        ),
        Expanded(
          child: list.when(
            loading: () => const LoadingView(),
            error: (e, _) => ErrorView(
              message: failureText(e, 'Could not load partners.'),
              onRetry: () async => ref.invalidate(_partnersProvider(_status)),
            ),
            data: (rows) => rows.isEmpty
                ? const EmptyView(
                    icon: Icons.badge_rounded,
                    title: 'Nobody here',
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(BSpace.md),
                    itemCount: rows.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: BSpace.sm),
                    itemBuilder: (context, index) {
                      final p = rows[index];
                      final selected = p.id == open?.id;
                      final merchant = p.role == AppRole.merchant;
                      return BCard(
                        padding: const EdgeInsets.all(12),
                        color: selected
                            ? context.colors.mint
                            : context.colors.surface,
                        border: selected
                            ? context.colors.green
                            : context.colors.s100,
                        onTap: () => setState(() => _open = p),
                        child: Row(
                          children: [
                            IconTile(
                              merchant ? FA.store : FA.motorcycle,
                              color: selected
                                  ? Colors.white
                                  : context.colors.green,
                              background: selected
                                  ? context.colors.fill
                                  : context.colors.mint,
                              size: 38,
                              iconSize: 15,
                            ),
                            const SizedBox(width: BSpace.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          p.name ?? p.publicId,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: context.bText(
                                            13,
                                            weight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Tag(
                                        merchant ? 'Merchant' : 'Rider',
                                        size: 9,
                                        background: selected
                                            ? context.colors.surface
                                            : context.colors.s100,
                                        foreground: context.colors.s700,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${p.publicId} · ${p.phone ?? 'no phone'} · ${_ago(p.createdAt)}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.bText(
                                      11,
                                      color: context.colors.s500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ),
      ],
    );

    final detailPane = open == null
        ? const EmptyView(
            icon: Icons.touch_app_rounded,
            title: 'Pick a partner',
            message: 'Select a rider or merchant to inspect their documents.',
          )
        : _PartnerDetail(
            key: ValueKey(open.id),
            partner: open,
            onChanged: () {
              ref
                ..invalidate(_partnersProvider(_status))
                ..invalidate(adminCountsProvider);
              setState(() => _open = null);
            },
          );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 720) {
          if (open == null) return listPane;
          return Column(
            children: [
              PageHead(
                open.name ?? open.publicId,
                subtitle: open.publicId,
                onBack: () => setState(() => _open = null),
              ),
              Expanded(child: detailPane),
            ],
          );
        }
        return Row(
          children: [
            SizedBox(width: 360, child: listPane),
            const VerticalDivider(width: 1),
            Expanded(child: detailPane),
          ],
        );
      },
    );
  }
}

class _PartnerDetail extends ConsumerWidget {
  const _PartnerDetail({
    required this.partner,
    required this.onChanged,
    super.key,
  });

  final PartnerRow partner;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final docs = ref.watch(
      _kycProvider((id: partner.id, role: partner.role)),
    );
    final repo = ref.read(adminRepositoryProvider);
    final needed = KycDocType.requiredFor(partner.role);
    final merchant = partner.role == AppRole.merchant;
    final (statusLabel, statusBg, statusFg) = switch (partner.status) {
      AccountStatus.active => (
        'Active',
        context.colors.okBg,
        context.colors.okText,
      ),
      AccountStatus.suspended => (
        'Suspended',
        context.colors.dangerBg,
        context.colors.danger,
      ),
      AccountStatus.pendingReview => (
        'Waiting review',
        context.colors.cream,
        context.colors.orangeText,
      ),
      AccountStatus.deleted => (
        'Deleted',
        context.colors.s100,
        context.colors.s600,
      ),
    };
    return ListView(
      padding: const EdgeInsets.all(BSpace.lg),
      children: [
        BCard(
          border: context.colors.s200,
          child: Row(
            children: [
              InitialsAvatar(
                partner.name ?? partner.publicId,
                size: 48,
                color: merchant ? BColors.orange : context.colors.fill,
              ),
              const SizedBox(width: BSpace.md),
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
                          partner.name ?? partner.publicId,
                          style: context.bText(17, weight: FontWeight.w800),
                        ),
                        Tag(
                          merchant ? 'Merchant' : 'Rider',
                          background: context.colors.s100,
                          foreground: context.colors.s700,
                        ),
                        Tag(
                          statusLabel,
                          background: statusBg,
                          foreground: statusFg,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${partner.publicId} · ${partner.phone ?? 'no phone'} · joined ${_ago(partner.createdAt)}',
                      style: context.bText(12, color: context.colors.s500),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: BSpace.lg),
        const Eyebrow('Required documents'),
        const SizedBox(height: BSpace.sm),
        docs.when(
          loading: () => LinearProgressIndicator(color: context.colors.green),
          error: (e, _) => BCard(
            color: context.colors.dangerSoft,
            border: context.colors.dangerLine,
            child: Text(
              failureText(e, 'Could not load documents.'),
              style: context.bText(13, color: context.colors.danger),
            ),
          ),
          data: (list) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final t in needed)
                Builder(
                  builder: (context) {
                    final d = list.where((k) => k.type == t.wire).lastOrNull;
                    final (icon, fg, bg, label) = switch (d?.status) {
                      'approved' => (
                        FA.circleCheck,
                        context.colors.okText,
                        context.colors.okBg,
                        'Approved',
                      ),
                      'submitted' => (
                        FA.clock,
                        context.colors.orangeText,
                        context.colors.cream,
                        'Submitted',
                      ),
                      'rejected' => (
                        FA.circleExclamation,
                        context.colors.danger,
                        context.colors.dangerBg,
                        'Rejected',
                      ),
                      null => (
                        FA.fileArrowUp,
                        context.colors.s500,
                        context.colors.s100,
                        'Not sent yet',
                      ),
                      final other => (
                        FA.fileLines,
                        context.colors.s600,
                        context.colors.s100,
                        other,
                      ),
                    };
                    return Padding(
                      padding: const EdgeInsets.only(bottom: BSpace.sm),
                      child: BCard(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            IconTile(
                              icon,
                              color: fg,
                              background: bg,
                              size: 36,
                              iconSize: 14,
                            ),
                            const SizedBox(width: BSpace.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    t.text,
                                    style: context.bText(
                                      13,
                                      weight: FontWeight.w800,
                                    ),
                                  ),
                                  if (d?.note != null &&
                                      d!.note!.trim().isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      d.note!,
                                      style: context.bText(
                                        12,
                                        color: context.colors.s600,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            Tag(label, background: bg, foreground: fg),
                          ],
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
        const SizedBox(height: BSpace.sm),
        BCard(
          color: context.colors.s50,
          border: context.colors.s200,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const IconTile(FA.userShield, size: 36, iconSize: 14),
              const SizedBox(width: BSpace.md),
              Expanded(
                child: Text(
                  'Documents are checked in Identity reviews by a manager with MFA. '
                  'This role goes live when every document is approved. '
                  'Other roles of the same number are not changed.',
                  style: context.bText(
                    12,
                    color: context.colors.s600,
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: BSpace.lg),
        if (partner.status == AccountStatus.suspended)
          ActionButton(
            label: 'Reactivate as ${partner.role.label.toLowerCase()}',
            onPressed: () => _run(context, () async {
              await repo.setStatus(
                partner.id,
                AccountStatus.active,
                role: partner.role,
              );
              onChanged();
            }),
          ),
        if (partner.status != AccountStatus.suspended)
          ActionButton(
            label: 'Suspend as ${partner.role.label.toLowerCase()}',
            variant: ActionButtonVariant.danger,
            onPressed: () => _run(context, () async {
              final note = await askText(context, 'Why suspend?');
              if (note == null || note.isEmpty) return;
              await repo.setStatus(
                partner.id,
                AccountStatus.suspended,
                note: note,
                role: partner.role,
              );
              onChanged();
            }),
          ),
      ],
    );
  }
}

// ----------------------------------------------------------------- stores
// ignore: specify_nonobvious_property_types, Riverpod 3 has no public family type name.
final _storesProvider =
    FutureProvider.family<List<Map<String, dynamic>>, String>(
      (ref, s) => ref.watch(adminRepositoryProvider).stores(s),
    );

const _storeStatuses = ['pending_review', 'live', 'paused'];

/// Tab after the statuses: requests to move a store (B365-070).
const _movesTab = 3;

class StoresReview extends ConsumerStatefulWidget {
  const StoresReview({super.key});

  @override
  ConsumerState<StoresReview> createState() => _StoresReviewState();
}

class _StoresReviewState extends ConsumerState<StoresReview> {
  String _status = 'pending_review';
  bool _moves = false;

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(_storesProvider(_status));
    final repo = ref.read(adminRepositoryProvider);
    final tabIndex = _moves ? _movesTab : _storeStatuses.indexOf(_status);
    final count = list.value?.length ?? 0;
    final moves =
        ref.watch(adminCountsProvider).value?['store_moves_pending'] ?? 0;
    void refresh() {
      ref
        ..invalidate(_storesProvider(_status))
        ..invalidate(adminCountsProvider);
    }

    return Column(
      children: [
        UnderTabs(
          const ['Waiting', 'Live', 'Paused', 'Moves'],
          tabIndex,
          (i) => setState(() {
            _moves = i == _movesTab;
            if (!_moves) _status = _storeStatuses[i];
          }),
          counts: {
            if (!_moves && count > 0) tabIndex: count,
            if (moves > 0) _movesTab: moves,
          },
        ),
        Expanded(
          child: _moves
              ? const StoreMovesReview()
              : list.when(
                  loading: () => const LoadingView(),
                  error: (e, _) => ErrorView(
                    message: failureText(e, 'Could not load stores.'),
                    onRetry: () async => refresh(),
                  ),
                  data: (rows) => rows.isEmpty
                      ? const EmptyView(
                          icon: Icons.storefront_rounded,
                          title: 'No stores here',
                        )
                      : RefreshIndicator(
                          onRefresh: () async => refresh(),
                          child: ListView.separated(
                            padding: const EdgeInsets.all(BSpace.lg),
                            itemCount: rows.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: BSpace.sm),
                            itemBuilder: (context, index) {
                              final s = rows[index];
                              final pasalubong = s['kind'] == 'pasalubong';
                              return BCard(
                                child: Row(
                                  children: [
                                    IconTile(
                                      pasalubong ? FA.gift : FA.store,
                                      size: 42,
                                      iconSize: 16,
                                      radius: 12,
                                    ),
                                    const SizedBox(width: BSpace.md),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Wrap(
                                            spacing: BSpace.sm,
                                            runSpacing: BSpace.xs,
                                            crossAxisAlignment:
                                                WrapCrossAlignment.center,
                                            children: [
                                              Text(
                                                s['name'] as String,
                                                style: context.bText(
                                                  14,
                                                  weight: FontWeight.w800,
                                                ),
                                              ),
                                              Tag(
                                                pasalubong
                                                    ? 'Pasalubong'
                                                    : 'Food',
                                                size: 10,
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            '${s['street']} · ${s['phone'] ?? 'no phone'}',
                                            style: context.bText(
                                              12,
                                              color: context.colors.s500,
                                            ),
                                          ),
                                          if (s['owner_status'] !=
                                              'active') ...[
                                            const SizedBox(height: 4),
                                            Text(
                                              'Owner not approved yet. Approve their '
                                              'documents in Identity reviews too.',
                                              key: const Key(
                                                'store-owner-pending',
                                              ),
                                              style: context.bText(
                                                12,
                                                weight: FontWeight.w700,
                                                color:
                                                    context.colors.orangeText,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: BSpace.md),
                                    Wrap(
                                      spacing: BSpace.sm,
                                      runSpacing: BSpace.xs,
                                      children: [
                                        if (_status != 'live')
                                          ActionButton(
                                            label: 'Make live',
                                            expand: false,
                                            onPressed: () =>
                                                _run(context, () async {
                                                  await repo.setStoreStatus(
                                                    s['id'] as String,
                                                    'live',
                                                  );
                                                  refresh();
                                                }),
                                          ),
                                        if (_status != 'paused')
                                          ActionButton(
                                            label: 'Pause',
                                            expand: false,
                                            variant:
                                                ActionButtonVariant.outline,
                                            onPressed: () =>
                                                _run(context, () async {
                                                  final note = await askText(
                                                    context,
                                                    'Why pause this store?',
                                                  );
                                                  if (note == null ||
                                                      note.isEmpty) {
                                                    return;
                                                  }
                                                  await repo.setStoreStatus(
                                                    s['id'] as String,
                                                    'paused',
                                                    note: note,
                                                  );
                                                  refresh();
                                                }),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                ),
        ),
      ],
    );
  }
}

// ----------------------------------------------------------------- orders
// ignore: specify_nonobvious_property_types, Riverpod 3 has no public family type name.
final _ordersProvider =
    FutureProvider.family<List<Map<String, dynamic>>, String>(
      (ref, code) => ref.watch(adminRepositoryProvider).orders(code: code),
    );

class OrdersSupport extends ConsumerStatefulWidget {
  const OrdersSupport({super.key});

  @override
  ConsumerState<OrdersSupport> createState() => _OrdersSupportState();
}

class _OrdersSupportState extends ConsumerState<OrdersSupport> {
  final _controller = TextEditingController();
  String _code = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _search() => setState(() => _code = _controller.text.trim());

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(_ordersProvider(_code));
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: BCard(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    decoration: InputDecoration(
                      prefixIcon: Padding(
                        padding: const EdgeInsets.all(14),
                        child: FaIcon(
                          FA.magnifyingGlass,
                          size: 14,
                          color: context.colors.s400,
                        ),
                      ),
                      prefixIconConstraints: const BoxConstraints(),
                      labelText:
                          'Order code (e.g. BY-000123). Empty = active orders',
                      suffixIcon: _code.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear',
                              icon: const FaIcon(FA.xmark, size: 14),
                              onPressed: () {
                                _controller.clear();
                                setState(() => _code = '');
                              },
                            ),
                    ),
                    onSubmitted: (_) => _search(),
                  ),
                ),
                const SizedBox(width: BSpace.sm),
                FilledButton(onPressed: _search, child: const Text('Search')),
              ],
            ),
          ),
        ),
        if (_code.isEmpty)
          LateOrdersPanel(
            onChanged: () => ref.invalidate(_ordersProvider(_code)),
          ),
        Expanded(
          child: list.when(
            loading: () => const LoadingView(),
            error: (e, _) => ErrorView(
              message: failureText(e, 'Could not load orders.'),
              onRetry: () async => ref.invalidate(_ordersProvider(_code)),
            ),
            data: (rows) => rows.isEmpty
                ? EmptyView(
                    icon: Icons.receipt_long_rounded,
                    title: _code.isEmpty
                        ? 'No active orders'
                        : 'No matching orders',
                  )
                : RefreshIndicator(
                    onRefresh: () async =>
                        ref.invalidate(_ordersProvider(_code)),
                    child: ListView.separated(
                      padding: const EdgeInsets.all(BSpace.lg),
                      itemCount: rows.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: BSpace.sm),
                      itemBuilder: (context, index) {
                        final o = rows[index];
                        final service = o['service'] as String;
                        final (icon, label) = switch (service) {
                          'express' => (FA.boxOpen, 'Express'),
                          'pasalubong' => (FA.gift, 'Pasalubong'),
                          _ => (FA.utensils, 'Food'),
                        };
                        return BCard(
                          padding: const EdgeInsets.all(14),
                          onTap: () => unawaited(
                            context.push(OrderPaths.order(o['id'] as String)),
                          ),
                          child: Row(
                            children: [
                              IconTile(icon, size: 40, iconSize: 16),
                              const SizedBox(width: BSpace.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          o['code'] as String,
                                          style: context.bText(
                                            14,
                                            weight: FontWeight.w800,
                                          ),
                                        ),
                                        const SizedBox(width: BSpace.sm),
                                        Tag(label, size: 10),
                                        if (o['fulfilment'] == 'pickup') ...[
                                          const SizedBox(width: 4),
                                          const Tag('Pick-up', size: 10),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Row(
                                      children: [
                                        Text(
                                          Money(
                                            o['cash_due_centavos'] as int,
                                          ).format(),
                                          style: context.bText(
                                            13,
                                            weight: FontWeight.w800,
                                            color: context.colors.green,
                                          ),
                                        ),
                                        Text(
                                          ' · ${_ago(DateTime.parse(o['placed_at'] as String))}',
                                          style: context.bText(
                                            12,
                                            color: context.colors.s500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              if (o['fulfilment'] != 'pickup' &&
                                  staffCanAssignRider(
                                    service: service,
                                    status: o['status'] as String,
                                  ))
                                IconButton(
                                  key: Key('assign-rider-${o['code']}'),
                                  tooltip: o['rider_id'] == null
                                      ? 'Assign rider'
                                      : 'Change rider',
                                  icon: FaIcon(
                                    FA.motorcycle,
                                    size: 14,
                                    color: context.colors.green,
                                  ),
                                  onPressed: () async {
                                    final saved = await showAssignRider(
                                      context,
                                      orderId: o['id'] as String,
                                      code: o['code'] as String,
                                    );
                                    if (saved) {
                                      ref
                                        ..invalidate(_ordersProvider(_code))
                                        ..invalidate(lateOrdersProvider);
                                    }
                                  },
                                ),
                              StatusChip(
                                OrderStatus.fromWire(o['status'] as String),
                              ),
                              const SizedBox(width: BSpace.sm),
                              FaIcon(
                                FA.chevronRight,
                                size: 12,
                                color: context.colors.s400,
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- reports
// ignore: specify_nonobvious_property_types, Riverpod 3 has no public family type name.
final _reportsProvider = FutureProvider.family<List<ReportRow>, String>(
  (ref, s) => ref.watch(adminRepositoryProvider).reports(status: s),
);

class ReportsReview extends ConsumerWidget {
  const ReportsReview({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(_reportsProvider('open'));
    final repo = ref.read(adminRepositoryProvider);
    return list.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(
        message: failureText(e, 'Could not load reports.'),
        onRetry: () async => ref.invalidate(_reportsProvider('open')),
      ),
      data: (rows) => rows.isEmpty
          ? const EmptyView(
              icon: Icons.flag_rounded,
              title: 'No open reports',
              message: 'Reported chat threads from orders will appear here.',
            )
          : RefreshIndicator(
              onRefresh: () async => ref.invalidate(_reportsProvider('open')),
              child: ListView(
                padding: const EdgeInsets.all(BSpace.lg),
                children: [
                  for (final r in rows)
                    Padding(
                      padding: const EdgeInsets.only(bottom: BSpace.sm),
                      child: BCard(
                        child: Row(
                          children: [
                            IconTile(
                              FA.flag,
                              color: context.colors.danger,
                              background: context.colors.dangerBg,
                              size: 40,
                              iconSize: 15,
                            ),
                            const SizedBox(width: BSpace.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: BSpace.sm,
                                    runSpacing: BSpace.xs,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        r.reason,
                                        style: context.bText(
                                          14,
                                          weight: FontWeight.w800,
                                        ),
                                      ),
                                      Tag(
                                        'OPEN',
                                        background: context.colors.cream,
                                        foreground: context.colors.orangeText,
                                        size: 10,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    'Order ${r.orderCode ?? r.orderId} · ${_ago(r.createdAt)}',
                                    style: context.bText(
                                      12,
                                      color: context.colors.s500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: BSpace.md),
                            Wrap(
                              spacing: BSpace.sm,
                              runSpacing: BSpace.xs,
                              children: [
                                OutlinedButton.icon(
                                  icon: const FaIcon(FA.comments, size: 13),
                                  onPressed: () => unawaited(
                                    context.push(OrderPaths.chat(r.orderId)),
                                  ),
                                  label: const Text('Read chat'),
                                ),
                                ActionButton(
                                  label: 'Close',
                                  expand: false,
                                  onPressed: () => _run(context, () async {
                                    await repo.closeReport(r.id, 'closed');
                                    ref
                                      ..invalidate(_reportsProvider('open'))
                                      ..invalidate(adminCountsProvider);
                                  }),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: BSpace.sm),
                  Text(
                    'Admin can read the full thread of a reported order; other threads stay private.',
                    style: context.bText(
                      12,
                      color: context.colors.s500,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

// -------------------------------------------------------- store categories
final _storeCategoriesProvider = FutureProvider<List<Map<String, dynamic>>>(
  (ref) => ref.watch(adminRepositoryProvider).storeCategories(),
);

class StoreCategoriesAdmin extends ConsumerWidget {
  const StoreCategoriesAdmin({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(_storeCategoriesProvider);
    final repo = ref.read(adminRepositoryProvider);
    return list.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(
        message: failureText(e, 'Could not load categories.'),
        onRetry: () async => ref.invalidate(_storeCategoriesProvider),
      ),
      data: (rows) => ListView(
        padding: const EdgeInsets.all(BSpace.lg),
        children: [
          BCard(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const IconTile(FA.tags, size: 38, iconSize: 15),
                    const SizedBox(width: BSpace.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Store categories',
                            style: context.bText(15, weight: FontWeight.w800),
                          ),
                          Text(
                            'Customers filter stores with these chips. A store picks up to 3.',
                            style: context.bText(
                              12,
                              color: context.colors.s500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: BSpace.md),
                    ActionButton(
                      label: 'Add category',
                      expand: false,
                      icon: Icons.add_rounded,
                      onPressed: () => _run(context, () async {
                        final name = await askText(
                          context,
                          'New category',
                          label: 'Name',
                        );
                        if (name == null || name.length < 2) return;
                        await repo.saveStoreCategory(
                          name: name,
                          sort: rows.length,
                        );
                        ref.invalidate(_storeCategoriesProvider);
                      }),
                    ),
                  ],
                ),
                const SizedBox(height: BSpace.md),
                if (rows.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: BSpace.lg),
                    child: Center(
                      child: Text(
                        'No categories yet.',
                        style: context.bText(13, color: context.colors.s500),
                      ),
                    ),
                  )
                else
                  for (var i = 0; i < rows.length; i++)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        border: Border(
                          top: BorderSide(color: context.colors.s100),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    rows[i]['name'] as String,
                                    style: context.bText(
                                      14,
                                      weight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: BSpace.sm),
                                Tag(
                                  (rows[i]['is_active'] as bool)
                                      ? 'Active'
                                      : 'Hidden',
                                  background: (rows[i]['is_active'] as bool)
                                      ? context.colors.mint
                                      : context.colors.s100,
                                  foreground: (rows[i]['is_active'] as bool)
                                      ? context.colors.greenDark
                                      : context.colors.s500,
                                  size: 10,
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Rename',
                            icon: FaIcon(
                              FA.pen,
                              size: 14,
                              color: context.colors.s500,
                            ),
                            onPressed: () => _run(context, () async {
                              final name = await askText(
                                context,
                                'Rename',
                                label: 'Name',
                                initial: rows[i]['name'] as String,
                              );
                              if (name == null || name.length < 2) return;
                              await repo.saveStoreCategory(
                                id: rows[i]['id'] as int,
                                name: name,
                                sort: rows[i]['sort'] as int,
                                active: rows[i]['is_active'] as bool,
                              );
                              ref.invalidate(_storeCategoriesProvider);
                            }),
                          ),
                          Switch(
                            value: rows[i]['is_active'] as bool,
                            onChanged: (v) => _run(context, () async {
                              await repo.saveStoreCategory(
                                id: rows[i]['id'] as int,
                                name: rows[i]['name'] as String,
                                sort: rows[i]['sort'] as int,
                                active: v,
                              );
                              ref.invalidate(_storeCategoriesProvider);
                            }),
                          ),
                        ],
                      ),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ staff
class StaffRoles extends ConsumerStatefulWidget {
  const StaffRoles({super.key});

  @override
  ConsumerState<StaffRoles> createState() => _StaffRolesState();
}

class _StaffRolesState extends ConsumerState<StaffRoles> {
  final _query = TextEditingController();
  List<PartnerRow> _found = const [];
  bool _searched = false;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final text = _query.text.trim();
    if (text.isEmpty) return;
    final repo = ref.read(adminRepositoryProvider);
    await _run(context, () async {
      final rows = await repo.findPeople(text);
      if (mounted) {
        setState(() {
          _found = rows;
          _searched = true;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.read(adminRepositoryProvider);
    return ListView(
      padding: const EdgeInsets.all(BSpace.lg),
      children: [
        BCard(
          color: context.colors.s50,
          border: context.colors.s200,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const IconTile(FA.shieldHalved, size: 38, iconSize: 15),
              const SizedBox(width: BSpace.md),
              Expanded(
                child: Text(
                  'Find a person by mobile number or BYAHE id, then set the role. '
                  'Only super admins can do this. Every change is logged.',
                  style: context.bText(
                    13,
                    color: context.colors.s600,
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: BSpace.md),
        BCard(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _query,
                  decoration: InputDecoration(
                    prefixIcon: Padding(
                      padding: const EdgeInsets.all(14),
                      child: FaIcon(
                        FA.magnifyingGlass,
                        size: 14,
                        color: context.colors.s400,
                      ),
                    ),
                    prefixIconConstraints: const BoxConstraints(),
                    labelText: '09xx xxx xxxx or BYAHE-XXXXXX',
                  ),
                  onSubmitted: (_) => unawaited(_search()),
                ),
              ),
              const SizedBox(width: BSpace.sm),
              ActionButton(label: 'Search', expand: false, onPressed: _search),
            ],
          ),
        ),
        const SizedBox(height: BSpace.md),
        if (_searched && _found.isEmpty)
          const EmptyView(
            icon: Icons.person_search_rounded,
            title: 'No matching account',
            message: 'Check the mobile number or exact BYAHE ID.',
          ),
        for (final p in _found)
          Padding(
            padding: const EdgeInsets.only(bottom: BSpace.sm),
            child: BCard(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  InitialsAvatar(p.name ?? p.publicId, size: 42),
                  const SizedBox(width: BSpace.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                p.name ?? p.publicId,
                                style: context.bText(
                                  14,
                                  weight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(width: BSpace.sm),
                            if (p.roles.isEmpty) Tag(p.role.label, size: 10),
                          ],
                        ),
                        if (p.roles.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Wrap(
                              spacing: 4,
                              runSpacing: 4,
                              children: [
                                for (final e in p.roles.entries)
                                  Tag(
                                    '${e.key.label} · ${e.value.label}',
                                    size: 10,
                                  ),
                              ],
                            ),
                          ),
                        const SizedBox(height: 2),
                        Text(
                          '${p.publicId} · ${p.phone ?? 'no phone'}',
                          style: context.bText(12, color: context.colors.s500),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: BSpace.md),
                  DropdownButtonHideUnderline(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: context.colors.s50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: context.colors.s200),
                      ),
                      child: DropdownButton<AppRole>(
                        // A number with several roles has no single one.
                        value: p.roles.isEmpty ? p.role : null,
                        hint: const Text('Set role'),
                        items: [
                          for (final r in AppRole.values)
                            DropdownMenuItem(
                              value: r,
                              child: Text(
                                r.label,
                                style: context.bText(
                                  13,
                                  weight: FontWeight.w600,
                                ),
                              ),
                            ),
                        ],
                        onChanged: (r) => _run(context, () async {
                          if (r == null) return;
                          if (p.roles.containsKey(r) ||
                              (p.roles.isEmpty && r == p.role)) {
                            return;
                          }
                          await repo.setRole(p.id, r);
                          final rows = await repo.findPeople(p.publicId);
                          if (mounted) setState(() => _found = rows);
                        }),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
