import 'dart:async';

import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_admin/src/admin_data.dart';
import 'package:feature_admin/src/rider_cash_admin.dart';
import 'package:feature_orders/feature_orders.dart' show failureText;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

final FutureProvider<List<StoreFeesRow>> storeFeesListProvider =
    FutureProvider.autoDispose(
      (ref) => ref.watch(adminRepositoryProvider).storeFees(),
    );

/// Pick-up fees that stores collected in cash and owe Byahe365 (B365-073).
class StoreFeesAdmin extends ConsumerWidget {
  const StoreFeesAdmin({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Future<void> refresh() async => ref.invalidate(storeFeesListProvider);
    return ref
        .watch(storeFeesListProvider)
        .when(
          loading: () => const LoadingView(),
          error: (e, _) => ErrorView(
            message: failureText(e, 'Could not load store fees.'),
            onRetry: refresh,
          ),
          data: (rows) => rows.isEmpty
              ? const EmptyView(
                  icon: Icons.storefront_rounded,
                  title: 'No store owes fees',
                  message: 'Stores show here after customer pick-up orders.',
                )
              : RefreshIndicator(
                  onRefresh: refresh,
                  child: ListView.separated(
                    padding: const EdgeInsets.all(BSpace.lg),
                    itemCount: rows.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: BSpace.sm),
                    itemBuilder: (_, i) => _Tile(row: rows[i]),
                  ),
                ),
        );
  }
}

class _Tile extends ConsumerWidget {
  const _Tile({required this.row});

  final StoreFeesRow row;

  @override
  Widget build(BuildContext context, WidgetRef ref) => BCard(
    key: Key('fees-${row.storeId}'),
    padding: const EdgeInsets.all(14),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                row.name,
                style: context.bText(14, weight: FontWeight.w800),
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                switch (row.lastPaidAt) {
                  final t? =>
                    'last paid ${t.toLocal().toString().substring(0, 16)}',
                  _ => 'never paid',
                },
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
            color: context.colors.green,
          ),
        ),
        const SizedBox(width: BSpace.sm),
        TextButton(
          key: Key('fees-record-${row.storeId}'),
          onPressed: () async {
            final saved = await showDialog<bool>(
              context: context,
              builder: (_) => RemittanceDialog(
                name: row.name,
                owed: row.owed,
                who: 'store',
                onSave: (amount, note) => ref
                    .read(adminRepositoryProvider)
                    .recordStoreFees(row.storeId, amount, note: note),
              ),
            );
            if (saved ?? false) ref.invalidate(storeFeesListProvider);
          },
          child: const Text('Record payment'),
        ),
      ],
    ),
  );
}
