import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/src/data/order_providers.dart';
import 'package:feature_orders/src/data/promotions.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:feature_orders/src/presentation/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];
String _day(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

/// Merchant web "Promotions" (B365-050): auto discounts and vouchers.
class MyPromotionsView extends ConsumerWidget {
  const MyPromotionsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(myStoreProvider);
    return store.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(
        message: failureText(e, 'Could not load your store.'),
        onRetry: () async => ref.invalidate(myStoreProvider),
      ),
      data: (s) => s == null
          ? const EmptyView(
              icon: Icons.storefront_rounded,
              title: 'Set up your store first',
            )
          : PromotionsManager(store: s),
    );
  }
}

class PromotionsManager extends ConsumerWidget {
  const PromotionsManager({required this.store, super.key});

  final Store store;

  Future<void> _open(
    BuildContext context,
    WidgetRef ref, [
    Promotion? p,
  ]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => PromotionFormDialog(store: store, existing: p),
    );
    if (saved ?? false) ref.invalidate(myPromotionsProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(myPromotionsProvider);
    return ListView(
      padding: const EdgeInsets.all(BSpace.lg),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Discounts you give on chosen items. Your store pays the '
                'discount; the delivery fee and the rider pay stay the same.',
                style: context.bText(13, color: context.colors.s600),
              ),
            ),
            const SizedBox(width: BSpace.md),
            ActionButton(
              key: const Key('promo-add'),
              label: 'Add promotion',
              icon: Icons.add_rounded,
              expand: false,
              // Not awaited: the button would spin while the form is open.
              onPressed: () async => unawaited(_open(context, ref)),
            ),
          ],
        ),
        const SizedBox(height: BSpace.lg),
        ...list.when(
          loading: () => const [LoadingView()],
          error: (e, _) => [
            ErrorView(
              message: failureText(e, 'Could not load your promotions.'),
              onRetry: () async => ref.invalidate(myPromotionsProvider),
            ),
          ],
          data: (items) => items.isEmpty
              ? const [
                  EmptyView(
                    icon: Icons.local_offer_outlined,
                    title: 'No promotions yet',
                    message:
                        'Add an automatic discount or a voucher code for '
                        'your launch.',
                  ),
                ]
              : [
                  for (final p in items)
                    PromotionCard(
                      promo: p,
                      onEdit: p.status == PromoStatus.ended
                          ? null
                          : () => _open(context, ref, p),
                      onStatus: (st) async {
                        await ref
                            .read(promotionRepositoryProvider)
                            .setStatus(p.id, st);
                        ref.invalidate(myPromotionsProvider);
                      },
                    ),
                ],
        ),
      ],
    );
  }
}

/// One promotion with its rules and actions.
class PromotionCard extends StatelessWidget {
  const PromotionCard({
    required this.promo,
    required this.onStatus,
    this.onEdit,
    this.readOnly = false,
    super.key,
  });

  final Promotion promo;

  /// Staff below manager see the promotion without buttons.
  final bool readOnly;
  final VoidCallback? onEdit;
  final Future<void> Function(PromoStatus status) onStatus;

  Future<void> _run(BuildContext context, PromoStatus st) async {
    if (st == PromoStatus.ended) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('End this promotion?'),
          content: const Text(
            'Customers stop getting the discount now. An ended promotion '
            'cannot be started again.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('Keep it'),
            ),
            TextButton(
              key: const Key('promo-end-confirm'),
              onPressed: () => Navigator.pop(d, true),
              child: const Text('End it'),
            ),
          ],
        ),
      );
      if (!(ok ?? false)) return;
    }
    try {
      await onStatus(st);
    } on AppFailure catch (e) {
      if (context.mounted) showFailure(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = promo;
    final rules = <String>[
      if (p.kind == PromoKind.voucher) ...[
        if (p.usesPerCustomer != null)
          '${p.usesPerCustomer} use${p.usesPerCustomer == 1 ? '' : 's'} per customer',
        if (p.totalUses != null) '${p.totalUses} uses in all',
        if (p.claimLimit != null) 'first ${p.claimLimit} customers',
        if (p.minSpend != null && p.minSpend!.centavos > 0)
          'min. spend ${p.minSpend!.format()}',
        if (p.isPublic) 'shown on your store page' else 'secret code',
      ],
    ];
    final ended = p.status == PromoStatus.ended || readOnly;
    return Padding(
      padding: const EdgeInsets.only(bottom: BSpace.md),
      child: BCard(
        border: p.live ? context.colors.green : context.colors.s200,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    p.title,
                    style: context.bText(15, weight: FontWeight.w900),
                  ),
                ),
                Tag(
                  '${p.percent}% off',
                  background: context.colors.cream,
                  foreground: context.colors.orangeText,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                Tag(p.kind.label),
                Tag(
                  p.stateLabel,
                  background: p.live
                      ? context.colors.okBg
                      : context.colors.s100,
                  foreground: p.live
                      ? context.colors.okText
                      : context.colors.s600,
                ),
                if (p.storeName != null) Tag(p.storeName!),
                if (p.code != null)
                  Tag(
                    'Code ${p.code}',
                    background: context.colors.s100,
                    foreground: context.colors.ink,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '${_day(p.startsOn)} to ${_day(p.endsOn)} · '
              '${p.itemIds.length} item${p.itemIds.length == 1 ? '' : 's'}'
              '${p.kind == PromoKind.voucher ? ' · ${p.claims} claimed, ${p.uses} used' : ''}',
              style: context.bText(12, color: context.colors.s600),
            ),
            if (rules.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                rules.join(' · '),
                style: context.bText(12, color: context.colors.s600),
              ),
            ],
            if (!ended) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (onEdit != null)
                    ActionButton(
                      key: Key('promo-edit-${p.id}'),
                      label: 'Edit',
                      expand: false,
                      variant: ActionButtonVariant.outline,
                      onPressed: () async => onEdit!(),
                    ),
                  ActionButton(
                    key: Key('promo-toggle-${p.id}'),
                    label: p.status == PromoStatus.paused ? 'Resume' : 'Pause',
                    expand: false,
                    variant: ActionButtonVariant.outline,
                    onPressed: () => _run(
                      context,
                      p.status == PromoStatus.paused
                          ? PromoStatus.active
                          : PromoStatus.paused,
                    ),
                  ),
                  ActionButton(
                    key: Key('promo-end-${p.id}'),
                    label: 'End',
                    expand: false,
                    variant: ActionButtonVariant.outline,
                    onPressed: () => _run(context, PromoStatus.ended),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Add or change a promotion.
class PromotionFormDialog extends ConsumerStatefulWidget {
  const PromotionFormDialog({required this.store, this.existing, super.key});

  final Store store;
  final Promotion? existing;

  @override
  ConsumerState<PromotionFormDialog> createState() =>
      _PromotionFormDialogState();
}

class _PromotionFormDialogState extends ConsumerState<PromotionFormDialog> {
  late PromoKind _kind;
  late final TextEditingController _title;
  late final TextEditingController _code;
  late final TextEditingController _percent;
  late final TextEditingController _perCustomer;
  late final TextEditingController _total;
  late final TextEditingController _claims;
  late final TextEditingController _minSpend;
  late DateTime _start;
  late DateTime _end;
  late Set<String> _items;
  late bool _public;
  String? _error;
  bool _saving = false;

  bool get _editing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final p = widget.existing;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    _kind = p?.kind ?? PromoKind.auto;
    _title = TextEditingController(text: p?.title ?? '');
    _code = TextEditingController(text: p?.code ?? '');
    _percent = TextEditingController(text: p == null ? '' : '${p.percent}');
    _perCustomer = TextEditingController(text: '${p?.usesPerCustomer ?? 1}');
    _total = TextEditingController(text: p?.totalUses?.toString() ?? '');
    _claims = TextEditingController(text: p?.claimLimit?.toString() ?? '');
    _minSpend = TextEditingController(
      text: p?.minSpend == null ? '' : '${p!.minSpend!.centavos ~/ 100}',
    );
    _start = p?.startsOn ?? today;
    _end = p?.endsOn ?? today.add(const Duration(days: 7));
    _items = {...?p?.itemIds};
    _public = p?.isPublic ?? true;
  }

  @override
  void dispose() {
    for (final c in [
      _title,
      _code,
      _percent,
      _perCustomer,
      _total,
      _claims,
      _minSpend,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  int? _num(TextEditingController c) => int.tryParse(c.text.trim());

  Future<void> _pickDate({required bool start}) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: start ? _start : _end,
      firstDate: DateTime(
        now.year,
        now.month,
        now.day,
      ).subtract(const Duration(days: 365)),
      lastDate: DateTime(now.year + 2),
    );
    if (picked == null) return;
    setState(() {
      if (start) {
        _start = picked;
        if (_end.isBefore(_start)) _end = _start;
      } else {
        _end = picked;
      }
    });
  }

  Future<void> _save() async {
    final pesos = _num(_minSpend);
    final draft = PromotionDraft(
      id: widget.existing?.id,
      kind: _kind,
      title: _title.text,
      code: _code.text,
      percent: _num(_percent) ?? 0,
      startsOn: _start,
      endsOn: _end,
      itemIds: _items,
      usesPerCustomer: _kind == PromoKind.voucher ? _num(_perCustomer) : null,
      totalUses: _kind == PromoKind.voucher ? _num(_total) : null,
      claimLimit: _kind == PromoKind.voucher ? _num(_claims) : null,
      minSpend: _kind == PromoKind.voucher && pesos != null && pesos > 0
          ? Money.pesos(pesos)
          : null,
      isPublic: _public,
    );
    final problem = draft.problem();
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _error = null;
      _saving = true;
    });
    try {
      await ref.read(promotionRepositoryProvider).save(draft);
      if (mounted) Navigator.pop(context, true);
    } on AppFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _numField(
    TextEditingController c,
    String label, {
    String? hint,
    Key? key,
  }) => FieldLabel(
    label,
    child: TextField(
      key: key,
      controller: c,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      decoration: InputDecoration(hintText: hint),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final menu = ref.watch(menuProvider(widget.store.id));
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 760),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 8, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _editing ? 'Edit promotion' : 'Add promotion',
                      style: context.bText(18, weight: FontWeight.w900),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context, false),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                children: [
                  FieldLabel(
                    'Type',
                    child: Row(
                      children: [
                        for (final k in PromoKind.values)
                          Expanded(
                            child: Padding(
                              padding: EdgeInsets.only(
                                right: k == PromoKind.auto ? 8 : 0,
                              ),
                              child: ChoiceBox(
                                key: Key('promo-kind-${k.wire}'),
                                selected: _kind == k,
                                title: k.label,
                                subtitle: k == PromoKind.auto
                                    ? 'Everyone gets it'
                                    : 'Customers claim a code',
                                onTap: _editing
                                    ? null
                                    : () => setState(() => _kind = k),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  FieldLabel(
                    'Name customers see',
                    child: TextField(
                      key: const Key('promo-title'),
                      controller: _title,
                      maxLength: 60,
                      decoration: const InputDecoration(
                        hintText: 'Grand opening 20% off',
                      ),
                    ),
                  ),
                  if (_kind == PromoKind.voucher) ...[
                    FieldLabel(
                      'Voucher code',
                      child: TextField(
                        key: const Key('promo-code'),
                        controller: _code,
                        enabled: !_editing,
                        maxLength: 20,
                        textCapitalization: TextCapitalization.characters,
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(
                            RegExp('[A-Za-z0-9]'),
                          ),
                        ],
                        decoration: const InputDecoration(
                          hintText: 'LAUNCH20',
                        ),
                      ),
                    ),
                  ],
                  _numField(
                    _percent,
                    'Discount %',
                    hint: '1 to 90',
                    key: const Key('promo-percent'),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: FieldLabel(
                          'Starts',
                          child: OutlinedButton(
                            key: const Key('promo-start'),
                            onPressed: () => _pickDate(start: true),
                            child: Text(_day(_start)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FieldLabel(
                          'Ends (last day)',
                          child: OutlinedButton(
                            key: const Key('promo-end'),
                            onPressed: () => _pickDate(start: false),
                            child: Text(_day(_end)),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_kind == PromoKind.voucher) ...[
                    const SizedBox(height: 16),
                    Text(
                      'Voucher rules (leave blank for no limit)',
                      style: context.bText(13, weight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: _numField(
                            _perCustomer,
                            'Uses per customer',
                            key: const Key('promo-per-customer'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _numField(
                            _total,
                            'Total uses',
                            hint: 'No limit',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: _numField(
                            _claims,
                            'Customers who can claim',
                            hint: 'No limit',
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _numField(
                            _minSpend,
                            'Minimum spend (₱)',
                            hint: 'None',
                          ),
                        ),
                      ],
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _public,
                      onChanged: (v) => setState(() => _public = v),
                      title: const Text('Show on my store page'),
                      subtitle: Text(
                        _public
                            ? 'Customers tap Claim on your store page.'
                            : 'Secret: only people who type the code get it.',
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Text(
                    'Items in this promotion',
                    style: context.bText(13, weight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  menu.when(
                    loading: () => const LinearProgressIndicator(),
                    error: (e, _) => ErrorView(
                      message: failureText(e, 'Could not load your menu.'),
                      onRetry: () async =>
                          ref.invalidate(menuProvider(widget.store.id)),
                    ),
                    data: (m) => m.items.isEmpty
                        ? Text(
                            'Add items to your menu first.',
                            style: context.bText(
                              12,
                              color: context.colors.s600,
                            ),
                          )
                        : Column(
                            children: [
                              CheckboxListTile(
                                key: const Key('promo-all-items'),
                                contentPadding: EdgeInsets.zero,
                                value: _items.length == m.items.length,
                                onChanged: (v) => setState(
                                  () => _items = v ?? false
                                      ? {for (final i in m.items) i.id}
                                      : {},
                                ),
                                title: const Text('All items'),
                              ),
                              for (final i in m.items)
                                CheckboxListTile(
                                  key: Key('promo-item-${i.id}'),
                                  contentPadding: EdgeInsets.zero,
                                  value: _items.contains(i.id),
                                  onChanged: (v) => setState(() {
                                    if (v ?? false) {
                                      _items.add(i.id);
                                    } else {
                                      _items.remove(i.id);
                                    }
                                  }),
                                  title: Text(i.name),
                                  subtitle: Text(i.price.format()),
                                ),
                            ],
                          ),
                  ),
                ],
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  _error!,
                  key: const Key('promo-error'),
                  style: context.bText(13, color: context.colors.danger),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: ActionButton(
                key: const Key('promo-save'),
                label: _saving ? 'Saving…' : 'Save promotion',
                onPressed: _saving ? null : _save,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Staff list (B365-050): see every store's promotions; managers pause.
class AdminPromotionsView extends ConsumerWidget {
  const AdminPromotionsView({required this.canPause, super.key});

  final bool canPause;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(allPromotionsProvider);
    return list.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(
        message: failureText(e, 'Could not load promotions.'),
        onRetry: () async => ref.invalidate(allPromotionsProvider),
      ),
      data: (items) => items.isEmpty
          ? const EmptyView(
              icon: Icons.local_offer_outlined,
              title: 'No store promotions',
            )
          : ListView(
              padding: const EdgeInsets.all(BSpace.lg),
              children: [
                for (final p in items)
                  PromotionCard(
                    promo: p,
                    readOnly: !canPause,
                    onStatus: (st) async {
                      await ref
                          .read(promotionRepositoryProvider)
                          .setStatus(p.id, st);
                      ref.invalidate(allPromotionsProvider);
                    },
                  ),
              ],
            ),
    );
  }
}
