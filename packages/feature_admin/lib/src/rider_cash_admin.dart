import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_admin/src/admin_data.dart';
import 'package:feature_orders/feature_orders.dart' show failureText;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

final riderCashListProvider = FutureProvider<List<RiderCashRow>>(
  (ref) => ref.watch(adminRepositoryProvider).riderCash(),
);

final riderCashLimitProvider = FutureProvider<Money>(
  (ref) => ref.watch(adminRepositoryProvider).riderCashLimit(),
);

int? _pesosToCentavos(String text) {
  final v = double.tryParse(text.trim().replaceAll(',', ''));
  return v == null || v <= 0 ? null : (v * 100).round();
}

/// Rider cash (B365-031): who holds cash, record what they hand in, and
/// (executives and up) the limit above which riders get no cash jobs.
class RiderCashAdmin extends ConsumerWidget {
  const RiderCashAdmin({required this.canEditLimit, super.key});

  final bool canEditLimit;

  Future<void> _refresh(WidgetRef ref) async {
    ref
      ..invalidate(riderCashListProvider)
      ..invalidate(riderCashLimitProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(riderCashListProvider);
    final limit = ref.watch(riderCashLimitProvider).value;
    return RefreshIndicator(
      onRefresh: () => _refresh(ref),
      child: ListView(
        padding: const EdgeInsets.all(BSpace.lg),
        children: [
          BCard(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                const IconTile(FA.wallet, size: 40, iconSize: 16),
                const SizedBox(width: BSpace.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Cash limit per rider: ${limit?.format() ?? '…'}',
                        key: const Key('cash-limit'),
                        style: context.bText(14, weight: FontWeight.w800),
                      ),
                      Text(
                        'At the limit a rider gets no new job with cash to '
                        'collect until they hand it in.',
                        style: context.bText(12, color: context.colors.s500),
                      ),
                    ],
                  ),
                ),
                if (canEditLimit && limit != null)
                  TextButton(
                    key: const Key('cash-limit-edit'),
                    onPressed: () async {
                      final saved = await showDialog<bool>(
                        context: context,
                        builder: (_) => CashLimitDialog(current: limit),
                      );
                      if (saved ?? false) {
                        ref
                          ..invalidate(riderCashLimitProvider)
                          ..invalidate(riderCashListProvider);
                      }
                    },
                    child: const Text('Change'),
                  ),
              ],
            ),
          ),
          const SizedBox(height: BSpace.md),
          ...list.when(
            loading: () => const [SizedBox(height: 200, child: LoadingView())],
            error: (e, _) => [
              ErrorView(
                message: failureText(e, 'Could not load rider cash.'),
                onRetry: () => _refresh(ref),
              ),
            ],
            data: (rows) => rows.isEmpty
                ? const [
                    EmptyView(
                      icon: Icons.account_balance_wallet_rounded,
                      title: 'No rider holds cash',
                      message: 'Riders show here after cash deliveries.',
                    ),
                  ]
                : [
                    for (final r in rows)
                      Padding(
                        padding: const EdgeInsets.only(bottom: BSpace.sm),
                        child: _RiderCashTile(row: r),
                      ),
                  ],
          ),
        ],
      ),
    );
  }
}

class _RiderCashTile extends ConsumerWidget {
  const _RiderCashTile({required this.row});

  final RiderCashRow row;

  @override
  Widget build(BuildContext context, WidgetRef ref) => BCard(
    key: Key('cash-${row.publicId}'),
    color: row.overLimit ? context.colors.cream : context.colors.surface,
    border: row.overLimit ? context.colors.orange : context.colors.s100,
    padding: const EdgeInsets.all(14),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      row.name,
                      style: context.bText(14, weight: FontWeight.w800),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (row.overLimit) ...[
                    const SizedBox(width: BSpace.sm),
                    const Tag('At limit', size: 10),
                  ],
                ],
              ),
              Text(
                [
                  row.publicId,
                  if (row.lastRemitAt case final t?)
                    'last handed in ${t.toLocal().toString().substring(0, 16)}'
                  else
                    'never handed in',
                ].join(' · '),
                style: context.bText(12, color: context.colors.s500),
              ),
            ],
          ),
        ),
        Text(
          row.owed.format(),
          style: context.bText(
            15,
            weight: FontWeight.w900,
            color: row.overLimit
                ? context.colors.orangeText
                : context.colors.green,
          ),
        ),
        const SizedBox(width: BSpace.sm),
        TextButton(
          key: Key('cash-record-${row.publicId}'),
          onPressed: () async {
            final saved = await showDialog<bool>(
              context: context,
              builder: (_) => RemittanceDialog(
                name: row.name,
                owed: row.owed,
                who: 'rider',
                onSave: (amount, note) => ref
                    .read(adminRepositoryProvider)
                    .recordRemittance(row.riderId, amount, note: note),
              ),
            );
            if (saved ?? false) ref.invalidate(riderCashListProvider);
          },
          child: const Text('Record cash'),
        ),
      ],
    ),
  );
}

/// Staff count the cash, then record it here. The rider or store is told.
class RemittanceDialog extends StatefulWidget {
  const RemittanceDialog({
    required this.name,
    required this.owed,
    required this.who,
    required this.onSave,
    super.key,
  });

  final String name;
  final Money owed;

  /// 'rider' or 'store'.
  final String who;
  final Future<Money> Function(Money amount, String? note) onSave;

  @override
  State<RemittanceDialog> createState() => _RemittanceDialogState();
}

class _RemittanceDialogState extends State<RemittanceDialog> {
  late final _amount = TextEditingController(
    text: (widget.owed.centavos / 100).toStringAsFixed(2),
  );
  final _note = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final c = _pesosToCentavos(_amount.text);
    if (c == null) {
      setState(() => _error = 'Enter an amount above zero.');
      return;
    }
    if (c > widget.owed.centavos) {
      setState(
        () => _error =
            'That is more than the ${widget.who} owes '
            '(${widget.owed.format()}).',
      );
      return;
    }
    try {
      final note = _note.text.trim();
      await widget.onSave(Money(c), note.isEmpty ? null : note);
      if (mounted) Navigator.of(context).pop(true);
    } on AppFailure catch (e) {
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Cash from ${widget.name}'),
    content: SizedBox(
      width: 380,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Owes ${widget.owed.format()}. Count the cash first.',
            style: context.bText(13, color: context.colors.s600),
          ),
          const SizedBox(height: BSpace.sm),
          TextField(
            key: const Key('remit-amount'),
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp('[0-9.,]')),
            ],
            decoration: const InputDecoration(
              labelText: 'Amount received',
              prefixText: '₱ ',
            ),
          ),
          const SizedBox(height: BSpace.sm),
          TextField(
            key: const Key('remit-note'),
            controller: _note,
            maxLength: 200,
            decoration: const InputDecoration(
              labelText: 'Note (optional, e.g. receipt number)',
            ),
          ),
          if (_error case final e?)
            Text(
              e,
              key: const Key('remit-error'),
              style: context.bText(13, color: context.colors.orangeText),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(false),
        child: const Text('Cancel'),
      ),
      ActionButton(
        key: const Key('remit-save'),
        label: 'Record',
        expand: false,
        onPressed: _save,
      ),
    ],
  );
}

/// Executives and up: the limit is PHP 500 to PHP 50,000.
class CashLimitDialog extends ConsumerStatefulWidget {
  const CashLimitDialog({required this.current, super.key});

  final Money current;

  @override
  ConsumerState<CashLimitDialog> createState() => _CashLimitDialogState();
}

class _CashLimitDialogState extends ConsumerState<CashLimitDialog> {
  late final _value = TextEditingController(
    text: '${widget.current.centavos ~/ 100}',
  );
  String? _error;

  @override
  void dispose() {
    _value.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final c = _pesosToCentavos(_value.text);
    if (c == null || c < 50000 || c > 5000000) {
      setState(() => _error = 'Use ₱500 to ₱50,000.');
      return;
    }
    try {
      await ref.read(adminRepositoryProvider).setRiderCashLimit(Money(c));
      if (mounted) Navigator.of(context).pop(true);
    } on AppFailure catch (e) {
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Cash limit per rider'),
    content: SizedBox(
      width: 320,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const Key('cash-limit-value'),
            controller: _value,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(prefixText: '₱ '),
          ),
          if (_error case final e?)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                e,
                key: const Key('cash-limit-error'),
                style: context.bText(13, color: context.colors.orangeText),
              ),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(false),
        child: const Text('Cancel'),
      ),
      ActionButton(
        key: const Key('cash-limit-save'),
        label: 'Save',
        expand: false,
        onPressed: _save,
      ),
    ],
  );
}
