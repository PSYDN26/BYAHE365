import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/src/data/promotions.dart';
import 'package:feature_orders/src/presentation/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];
String untilText(DateTime d) => 'until ${d.day} ${_months[d.month - 1]}';

/// Asks for a voucher code and claims it. True when claimed.
Future<bool> claimVoucherByCode(
  BuildContext context,
  WidgetRef ref,
  String storeId,
) async {
  final code = await showDialog<String>(
    context: context,
    builder: (_) => const _CodeDialog(),
  );
  if (code == null || code.trim().isEmpty || !context.mounted) return false;
  try {
    await ref.read(promotionRepositoryProvider).claim(storeId, code: code);
    ref
      ..invalidate(storePromosProvider(storeId))
      ..invalidate(myVouchersProvider(storeId));
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Voucher claimed.')));
    }
    return true;
  } on AppFailure catch (e) {
    if (context.mounted) showFailure(context, e);
    return false;
  }
}

class _CodeDialog extends StatefulWidget {
  const _CodeDialog();

  @override
  State<_CodeDialog> createState() => _CodeDialogState();
}

class _CodeDialogState extends State<_CodeDialog> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Enter a voucher code'),
    content: TextField(
      key: const Key('voucher-code-field'),
      controller: _c,
      autofocus: true,
      maxLength: 20,
      textCapitalization: TextCapitalization.characters,
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
      ],
      decoration: const InputDecoration(hintText: 'LAUNCH20'),
      onSubmitted: (v) => Navigator.pop(context, v),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      TextButton(
        key: const Key('voucher-code-claim'),
        onPressed: () => Navigator.pop(context, _c.text),
        child: const Text('Claim'),
      ),
    ],
  );
}

/// Store page strip: live discounts and vouchers to claim. Quiet when there
/// are none or they fail to load (promotions are extras, never a blocker).
class StorePromosStrip extends ConsumerWidget {
  const StorePromosStrip({required this.storeId, super.key});

  final String storeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final promos = ref.watch(storePromosProvider(storeId)).value ?? const [];
    final signedIn = ref.watch(authSessionProvider).value != null;
    return ColoredBox(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final p in promos)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: BCard(
                  key: Key('store-promo-${p.id}'),
                  color: BColors.cream,
                  border: BColors.orange.withValues(alpha: 0.4),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      const FaIcon(
                        FontAwesomeIcons.tag,
                        size: 14,
                        color: BColors.orangeText,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${p.percent}% off · ${p.title}',
                              style: bText(13, weight: FontWeight.w800),
                            ),
                            Text(
                              [
                                if (p.kind == PromoKind.auto)
                                  'Already in the prices'
                                else
                                  'Voucher',
                                if (p.minSpend != null &&
                                    p.minSpend!.centavos > 0)
                                  'min. ${p.minSpend!.format()}',
                                untilText(p.endsOn),
                              ].join(' · '),
                              style: bText(11, color: BColors.s600),
                            ),
                          ],
                        ),
                      ),
                      if (p.kind == PromoKind.voucher && signedIn && p.claimed)
                        const Tag('Claimed')
                      else if (p.kind == PromoKind.voucher && signedIn)
                        TextButton(
                          key: Key('claim-${p.id}'),
                          onPressed: () async {
                            try {
                              await ref
                                  .read(promotionRepositoryProvider)
                                  .claim(storeId, voucherId: p.id);
                              ref
                                ..invalidate(storePromosProvider(storeId))
                                ..invalidate(myVouchersProvider(storeId));
                            } on AppFailure catch (e) {
                              if (context.mounted) {
                                showFailure(context, e);
                              }
                            }
                          },
                          child: const Text('Claim'),
                        ),
                    ],
                  ),
                ),
              ),
            if (signedIn)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const Key('store-enter-code'),
                  onPressed: () =>
                      unawaited(claimVoucherByCode(context, ref, storeId)),
                  icon: const FaIcon(FontAwesomeIcons.ticket, size: 12),
                  label: const Text('Have a voucher code?'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Price with the old price struck through when there is a discount.
class PromoPrice extends StatelessWidget {
  const PromoPrice({required this.price, this.percent = 0, super.key});

  final Money price;
  final int percent;

  @override
  Widget build(BuildContext context) {
    final style = bText(14, weight: FontWeight.w800, color: BColors.green);
    if (percent <= 0) return Text(price.format(), style: style);
    return Wrap(
      spacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(discounted(price, percent).format(), style: style),
        Text(
          price.format(),
          style: bText(12, color: BColors.s400).copyWith(
            decoration: TextDecoration.lineThrough,
          ),
        ),
        Tag(
          '-$percent%',
          background: BColors.cream,
          foreground: BColors.orangeText,
          size: 10,
        ),
      ],
    );
  }
}

/// Checkout: pick one claimed voucher (no stacking) or enter a code.
class CheckoutVoucherPicker extends ConsumerWidget {
  const CheckoutVoucherPicker({
    required this.storeId,
    required this.selectedId,
    required this.onSelect,
    this.refusal,
    this.applied = false,
    super.key,
  });

  final String storeId;
  final String? selectedId;
  final ValueChanged<String?> onSelect;

  /// The server's reason when the chosen voucher did not apply.
  final String? refusal;

  /// The server took the chosen voucher into the price.
  final bool applied;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mine = ref.watch(myVouchersProvider(storeId));
    final list = mine.value ?? const <MyVoucher>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (mine.isLoading && list.isEmpty)
          const LinearProgressIndicator()
        else if (mine.hasError && list.isEmpty)
          TextButton.icon(
            key: const Key('vouchers-retry'),
            onPressed: () => ref.invalidate(myVouchersProvider(storeId)),
            icon: const Icon(Icons.refresh_rounded, size: 16),
            label: const Text('Could not load your vouchers. Try again'),
          ),
        if (selectedId == null && list.any((v) => v.usable))
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Tap a voucher to use it on this order.',
              key: const Key('voucher-hint'),
              style: bText(12, color: BColors.s600),
            ),
          ),
        for (final v in list)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: ChoiceBox(
              key: Key('voucher-${v.id}'),
              selected: v.id == selectedId,
              title: '${v.percent}% off · ${v.title}',
              subtitle: v.usable
                  ? [
                      if (v.minSpend != null && v.minSpend!.centavos > 0)
                        'min. ${v.minSpend!.format()}',
                      if (v.usesLeft != null)
                        '${v.usesLeft} use${v.usesLeft == 1 ? '' : 's'} left',
                      untilText(v.endsOn),
                    ].join(' · ')
                  : switch (v.reason) {
                      'voucher_used_up' => 'Already used',
                      'voucher_sold_out' => 'Ran out',
                      _ => 'Not active right now',
                    },
              onTap: v.usable
                  ? () => onSelect(v.id == selectedId ? null : v.id)
                  : null,
            ),
          ),
        if (applied && selectedId != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              'Voucher used. The new price is in the total below.',
              key: const Key('voucher-applied'),
              style: bText(
                12,
                weight: FontWeight.w700,
                color: BColors.okText,
              ),
            ),
          ),
        if (refusal != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              refusal!,
              key: const Key('voucher-refusal'),
              style: bText(12, color: BColors.orangeText),
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const Key('checkout-enter-code'),
            onPressed: () async {
              final before = {for (final v in list) v.id};
              if (!await claimVoucherByCode(context, ref, storeId)) return;
              final after = await ref.read(myVouchersProvider(storeId).future);
              final added = after.where(
                (v) => v.usable && !before.contains(v.id),
              );
              if (added.isNotEmpty) onSelect(added.first.id);
            },
            icon: const FaIcon(FontAwesomeIcons.ticket, size: 12),
            label: const Text('Enter a voucher code'),
          ),
        ),
      ],
    );
  }
}
