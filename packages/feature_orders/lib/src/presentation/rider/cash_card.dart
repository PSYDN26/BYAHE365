import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/src/data/rider_cash.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Cash the rider holds against the limit (B365-031). Over the limit it
/// turns orange and says how to get cash jobs again.
class RiderCashCard extends ConsumerWidget {
  const RiderCashCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cash = ref.watch(riderCashProvider);
    return cash.when(
      // Never block the jobs list: the server still enforces the limit.
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (c) => BCard(
        key: const Key('rider-cash'),
        color: c.overLimit ? BColors.cream : Colors.white,
        border: c.overLimit ? BColors.orange : BColors.s100,
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Cash to hand in',
                    style: bText(13, weight: FontWeight.w800),
                  ),
                ),
                Text(
                  '${c.owed.format()} of ${c.limit.format()}',
                  key: const Key('rider-cash-amount'),
                  style: bText(
                    13,
                    weight: FontWeight.w800,
                    color: c.overLimit ? BColors.orangeText : BColors.green,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: c.used,
                minHeight: 6,
                backgroundColor: BColors.s100,
                color: c.overLimit ? BColors.orange : BColors.green,
                semanticsLabel: 'Cash limit used',
              ),
            ),
            const SizedBox(height: 8),
            Text(
              c.overLimit
                  ? 'You reached the cash limit. Hand in your cash at a '
                        'Byahe365 office to get cash jobs again. Jobs that '
                        'are already paid still show.'
                  : 'Cash you collect minus your pay. Hand it in before it '
                        'reaches the limit.',
              key: const Key('rider-cash-note'),
              style: bText(
                12,
                color: c.overLimit ? BColors.orangeText : BColors.s500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
