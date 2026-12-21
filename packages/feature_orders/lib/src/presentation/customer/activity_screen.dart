import 'dart:async';

import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/src/data/order_providers.dart';
import 'package:feature_orders/src/presentation/order_routes.dart';
import 'package:feature_orders/src/presentation/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// The person's orders, newest first, updated live.
class ActivityList extends ConsumerWidget {
  const ActivityList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orders = ref.watch(myOrdersProvider);
    return orders.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(
        message: failureText(e, 'Could not load your orders.'),
        onRetry: () async => ref.invalidate(myOrdersProvider),
      ),
      data: (list) => list.isEmpty
          ? const EmptyView(
              icon: Icons.receipt_long_rounded,
              title: 'No orders yet',
              message: 'Your food, pasalubong and parcel orders show here.',
            )
          : ListView.separated(
              padding: const EdgeInsets.all(BSpace.lg),
              itemCount: list.length,
              separatorBuilder: (_, _) => const SizedBox(height: BSpace.sm),
              itemBuilder: (context, i) {
                final o = list[i];
                return Card(
                  child: ListTile(
                    title: Text(
                      '${serviceLabel(o.service)}  •  ${o.code}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      o.isExpress ? o.dropoffText : o.pickupText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        StatusChip(o.status),
                        const SizedBox(height: 4),
                        Text(o.cashDue.format()),
                      ],
                    ),
                    onTap: () =>
                        unawaited(context.push(OrderPaths.order(o.id))),
                  ),
                );
              },
            ),
    );
  }
}
