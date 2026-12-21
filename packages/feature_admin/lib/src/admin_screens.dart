import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_admin/src/admin_data.dart';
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
          ('Partners waiting', c['partners_pending'], Icons.badge_rounded),
          ('Documents to check', c['kyc_pending'], Icons.description_rounded),
          ('Stores waiting', c['stores_pending'], Icons.storefront_rounded),
          ('Open reports', c['reports_open'], Icons.flag_rounded),
          ('Active orders', c['orders_active'], Icons.receipt_long_rounded),
          ('Orders today', c['orders_today'], Icons.today_rounded),
          ('Delivered today', c['delivered_today'], Icons.check_circle_rounded),
        ];
        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(adminCountsProvider),
          child: GridView.extent(
            padding: const EdgeInsets.all(BSpace.lg),
            maxCrossAxisExtent: 260,
            childAspectRatio: 1.8,
            mainAxisSpacing: BSpace.md,
            crossAxisSpacing: BSpace.md,
            children: [
              for (final (label, n, icon) in tiles)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(BSpace.lg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(icon, color: BColors.green),
                        const SizedBox(height: BSpace.sm),
                        Text(
                          '${n ?? 0}',
                          style: const TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          label,
                          style: const TextStyle(color: BColors.muted),
                        ),
                      ],
                    ),
                  ),
                ),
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
final _kycProvider = FutureProvider.family<List<KycRow>, String>(
  (ref, id) => ref.watch(adminRepositoryProvider).kyc(id),
);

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
    return Row(
      children: [
        SizedBox(
          width: 380,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(BSpace.md),
                child: SegmentedButton<AccountStatus>(
                  segments: const [
                    ButtonSegment(
                      value: AccountStatus.pendingReview,
                      label: Text('Waiting'),
                    ),
                    ButtonSegment(
                      value: AccountStatus.active,
                      label: Text('Active'),
                    ),
                    ButtonSegment(
                      value: AccountStatus.suspended,
                      label: Text('Suspended'),
                    ),
                  ],
                  selected: {_status},
                  onSelectionChanged: (s) => setState(() {
                    _status = s.first;
                    _open = null;
                  }),
                ),
              ),
              Expanded(
                child: list.when(
                  loading: () => const LoadingView(),
                  error: (e, _) => ErrorView(
                    message: failureText(e, 'Could not load partners.'),
                    onRetry: () async =>
                        ref.invalidate(_partnersProvider(_status)),
                  ),
                  data: (rows) => rows.isEmpty
                      ? const EmptyView(
                          icon: Icons.badge_rounded,
                          title: 'Nobody here',
                        )
                      : ListView(
                          children: [
                            for (final p in rows)
                              ListTile(
                                selected: p.id == open?.id,
                                selectedTileColor: BColors.mint,
                                leading: Icon(
                                  p.role == AppRole.merchant
                                      ? Icons.storefront_rounded
                                      : Icons.two_wheeler_rounded,
                                ),
                                title: Text(p.name ?? p.publicId),
                                subtitle: Text(
                                  '${p.publicId}  •  ${p.phone ?? ''}  •  ${_ago(p.createdAt)}',
                                ),
                                onTap: () => setState(() => _open = p),
                              ),
                          ],
                        ),
                ),
              ),
            ],
          ),
        ),
        const VerticalDivider(width: 1),
        Expanded(
          child: open == null
              ? const EmptyView(
                  icon: Icons.touch_app_rounded,
                  title: 'Pick a partner',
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
                ),
        ),
      ],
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
    final docs = ref.watch(_kycProvider(partner.id));
    final repo = ref.read(adminRepositoryProvider);
    final needed = KycDocType.requiredFor(partner.role);
    return ListView(
      padding: const EdgeInsets.all(BSpace.lg),
      children: [
        Text(
          '${partner.name ?? partner.publicId}  (${partner.role == AppRole.merchant ? 'Merchant' : 'Rider'})',
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
        ),
        Text('${partner.publicId}  •  ${partner.phone ?? 'no phone'}'),
        const SizedBox(height: BSpace.lg),
        docs.when(
          loading: () => const LinearProgressIndicator(),
          error: (e, _) => Text(failureText(e, 'Could not load documents.')),
          data: (list) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final t in needed)
                Builder(
                  builder: (context) {
                    final d = list.where((k) => k.type == t.wire).lastOrNull;
                    return Card(
                      child: ListTile(
                        title: Text(t.text),
                        subtitle: Text(
                          d == null
                              ? 'Not sent yet'
                              : d.note == null
                              ? d.status
                              : '${d.status}: ${d.note}',
                        ),
                        trailing: d == null
                            ? null
                            : Wrap(
                                spacing: 4,
                                children: [
                                  IconButton(
                                    tooltip: 'View',
                                    icon: const Icon(Icons.visibility_rounded),
                                    onPressed: () => _run(context, () async {
                                      final url = await repo.kycUrl(d.path);
                                      if (!context.mounted) return;
                                      await showDialog<void>(
                                        context: context,
                                        builder: (_) => Dialog(
                                          child: InteractiveViewer(
                                            child: Image.network(url),
                                          ),
                                        ),
                                      );
                                    }),
                                  ),
                                  IconButton(
                                    tooltip: 'Approve',
                                    color: BColors.ok,
                                    icon: const Icon(Icons.check_rounded),
                                    onPressed: () => _run(context, () async {
                                      await repo.reviewKyc(d.id, approve: true);
                                      ref.invalidate(_kycProvider(partner.id));
                                    }),
                                  ),
                                  IconButton(
                                    tooltip: 'Reject',
                                    color: BColors.danger,
                                    icon: const Icon(Icons.close_rounded),
                                    onPressed: () => _run(context, () async {
                                      final note = await askText(
                                        context,
                                        'Why is this rejected?',
                                      );
                                      if (note == null) return;
                                      await repo.reviewKyc(
                                        d.id,
                                        approve: false,
                                        note: note,
                                      );
                                      ref.invalidate(_kycProvider(partner.id));
                                    }),
                                  ),
                                ],
                              ),
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
        const SizedBox(height: BSpace.lg),
        if (partner.status != AccountStatus.active)
          ActionButton(
            label: 'Approve account',
            onPressed: () => _run(context, () async {
              await repo.setStatus(partner.id, AccountStatus.active);
              onChanged();
            }),
          ),
        const SizedBox(height: BSpace.sm),
        if (partner.status != AccountStatus.suspended)
          ActionButton(
            label: 'Suspend account',
            variant: ActionButtonVariant.outline,
            onPressed: () => _run(context, () async {
              final note = await askText(context, 'Why suspend?');
              if (note == null || note.isEmpty) return;
              await repo.setStatus(
                partner.id,
                AccountStatus.suspended,
                note: note,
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

class StoresReview extends ConsumerStatefulWidget {
  const StoresReview({super.key});

  @override
  ConsumerState<StoresReview> createState() => _StoresReviewState();
}

class _StoresReviewState extends ConsumerState<StoresReview> {
  String _status = 'pending_review';

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(_storesProvider(_status));
    final repo = ref.read(adminRepositoryProvider);
    void refresh() {
      ref
        ..invalidate(_storesProvider(_status))
        ..invalidate(adminCountsProvider);
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(BSpace.md),
          child: SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'pending_review', label: Text('Waiting')),
              ButtonSegment(value: 'live', label: Text('Live')),
              ButtonSegment(value: 'paused', label: Text('Paused')),
            ],
            selected: {_status},
            onSelectionChanged: (s) => setState(() => _status = s.first),
          ),
        ),
        Expanded(
          child: list.when(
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
                : ListView(
                    padding: const EdgeInsets.all(BSpace.md),
                    children: [
                      for (final s in rows)
                        Card(
                          child: ListTile(
                            title: Text(s['name'] as String),
                            subtitle: Text(
                              '${s['kind']}  •  ${s['street']}  •  ${s['phone'] ?? 'no phone'}',
                            ),
                            trailing: Wrap(
                              spacing: BSpace.sm,
                              children: [
                                if (_status != 'live')
                                  FilledButton(
                                    onPressed: () => _run(context, () async {
                                      await repo.setStoreStatus(
                                        s['id'] as String,
                                        'live',
                                      );
                                      refresh();
                                    }),
                                    child: const Text('Make live'),
                                  ),
                                if (_status != 'paused')
                                  OutlinedButton(
                                    onPressed: () => _run(context, () async {
                                      final note = await askText(
                                        context,
                                        'Why pause this store?',
                                      );
                                      if (note == null || note.isEmpty) return;
                                      await repo.setStoreStatus(
                                        s['id'] as String,
                                        'paused',
                                        note: note,
                                      );
                                      refresh();
                                    }),
                                    child: const Text('Pause'),
                                  ),
                              ],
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
  String _code = '';

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(_ordersProvider(_code));
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(BSpace.md),
          child: TextField(
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search_rounded),
              labelText: 'Order code (e.g. BY-000123). Empty = active orders',
            ),
            onSubmitted: (v) => setState(() => _code = v),
          ),
        ),
        Expanded(
          child: list.when(
            loading: () => const LoadingView(),
            error: (e, _) => ErrorView(
              message: failureText(e, 'Could not load orders.'),
              onRetry: () async => ref.invalidate(_ordersProvider(_code)),
            ),
            data: (rows) => ListView(
              children: [
                for (final o in rows)
                  ListTile(
                    title: Text('${o['code']}  •  ${o['service']}'),
                    subtitle: Text(
                      '${Money(o['cash_due_centavos'] as int).format()}  •  '
                      '${_ago(DateTime.parse(o['placed_at'] as String))}',
                    ),
                    trailing: StatusChip(
                      OrderStatus.fromWire(o['status'] as String),
                    ),
                    onTap: () => unawaited(
                      context.push(OrderPaths.order(o['id'] as String)),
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
            )
          : ListView(
              padding: const EdgeInsets.all(BSpace.md),
              children: [
                for (final r in rows)
                  Card(
                    child: ListTile(
                      title: Text(r.reason),
                      subtitle: Text(
                        'Order ${r.orderCode ?? r.orderId}  •  ${_ago(r.createdAt)}',
                      ),
                      trailing: Wrap(
                        spacing: BSpace.sm,
                        children: [
                          OutlinedButton(
                            onPressed: () => unawaited(
                              context.push(OrderPaths.chat(r.orderId)),
                            ),
                            child: const Text('Read chat'),
                          ),
                          FilledButton(
                            onPressed: () => _run(context, () async {
                              await repo.closeReport(r.id, 'closed');
                              ref
                                ..invalidate(_reportsProvider('open'))
                                ..invalidate(adminCountsProvider);
                            }),
                            child: const Text('Close'),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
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
          const Text(
            'Store categories (a store picks up to 3)',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
          for (final c in rows)
            SwitchListTile(
              title: Text(c['name'] as String),
              value: c['is_active'] as bool,
              secondary: IconButton(
                tooltip: 'Rename',
                icon: const Icon(Icons.edit_rounded),
                onPressed: () => _run(context, () async {
                  final name = await askText(
                    context,
                    'Rename',
                    label: 'Name',
                    initial: c['name'] as String,
                  );
                  if (name == null || name.length < 2) return;
                  await repo.saveStoreCategory(
                    id: c['id'] as int,
                    name: name,
                    sort: c['sort'] as int,
                    active: c['is_active'] as bool,
                  );
                  ref.invalidate(_storeCategoriesProvider);
                }),
              ),
              onChanged: (v) => _run(context, () async {
                await repo.saveStoreCategory(
                  id: c['id'] as int,
                  name: c['name'] as String,
                  sort: c['sort'] as int,
                  active: v,
                );
                ref.invalidate(_storeCategoriesProvider);
              }),
            ),
          const SizedBox(height: BSpace.md),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add category'),
              onPressed: () => _run(context, () async {
                final name = await askText(
                  context,
                  'New category',
                  label: 'Name',
                );
                if (name == null || name.length < 2) return;
                await repo.saveStoreCategory(name: name, sort: rows.length);
                ref.invalidate(_storeCategoriesProvider);
              }),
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
  List<PartnerRow> _found = const [];

  @override
  Widget build(BuildContext context) {
    final repo = ref.read(adminRepositoryProvider);
    return ListView(
      padding: const EdgeInsets.all(BSpace.lg),
      children: [
        const Text(
          'Find a person by mobile number or BYAHE id, then set the role. '
          'Only super admins can do this. Every change is logged.',
        ),
        const SizedBox(height: BSpace.md),
        TextField(
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search_rounded),
            labelText: '09xx xxx xxxx or BYAHE-XXXXXX',
          ),
          onSubmitted: (v) => _run(context, () async {
            final rows = await repo.findPeople(v);
            if (mounted) setState(() => _found = rows);
          }),
        ),
        for (final p in _found)
          ListTile(
            title: Text(p.name ?? p.publicId),
            subtitle: Text('${p.publicId}  •  ${p.phone ?? ''}'),
            trailing: DropdownButton<AppRole>(
              value: p.role,
              items: [
                for (final r in AppRole.values)
                  DropdownMenuItem(value: r, child: Text(r.wire)),
              ],
              onChanged: (r) => _run(context, () async {
                if (r == null || r == p.role) return;
                await repo.setRole(p.id, r);
                final rows = await repo.findPeople(p.publicId);
                if (mounted) setState(() => _found = rows);
              }),
            ),
          ),
      ],
    );
  }
}
