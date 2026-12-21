import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/src/data/order_providers.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:feature_orders/src/presentation/order_routes.dart';
import 'package:feature_orders/src/presentation/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Rider home: the active job (one at a time) or the open job pool.
class JobsView extends ConsumerStatefulWidget {
  const JobsView({super.key});

  @override
  ConsumerState<JobsView> createState() => _JobsViewState();
}

class _JobsViewState extends ConsumerState<JobsView> {
  Timer? _poll;

  /// One key per job the rider tries to grab; a retry reuses it.
  final _keys = <String, IdempotencyKey>{};

  @override
  void initState() {
    super.initState();
    // The pool is a function, not a table, so we refresh it every 15 s.
    _poll = Timer.periodic(
      const Duration(seconds: 15),
      (_) => ref.invalidate(riderPoolProvider),
    );
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _grab(PoolJob job) async {
    try {
      await ref
          .read(orderRepositoryProvider)
          .grab(
            key: _keys.putIfAbsent(job.orderId, IdempotencyKey.generate),
            orderId: job.orderId,
          );
      ref
        ..invalidate(riderPoolProvider)
        ..invalidate(myOrdersProvider);
      if (mounted) unawaited(context.push(OrderPaths.order(job.orderId)));
    } on RejectedFailure catch (e) {
      if (mounted) showFailure(context, e);
      ref.invalidate(riderPoolProvider);
    } on AppFailure catch (e) {
      if (mounted) showFailure(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(authSessionProvider).value?.userId;
    final mine = ref.watch(myOrdersProvider).value ?? const <Order>[];
    final active = mine
        .where((o) => o.riderId == me && o.status.isActive)
        .firstOrNull;
    if (active != null) {
      return ListView(
        padding: const EdgeInsets.all(BSpace.lg),
        children: [
          const Text(
            'Your active job',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
          ),
          const SizedBox(height: BSpace.sm),
          Card(
            child: ListTile(
              title: Text('${serviceLabel(active.service)}  •  ${active.code}'),
              subtitle: Text('${active.pickupText}\n→ ${active.dropoffText}'),
              isThreeLine: true,
              trailing: StatusChip(active.status),
              onTap: () => unawaited(context.push(OrderPaths.order(active.id))),
            ),
          ),
          const SizedBox(height: BSpace.sm),
          Text(
            'Collect ${active.cashDue.format()} cash. '
            'You earn ${active.riderPay.format()}.',
          ),
        ],
      );
    }
    final pool = ref.watch(riderPoolProvider);
    return pool.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(
        message: failureText(e, 'Could not load jobs.'),
        onRetry: () async => ref.invalidate(riderPoolProvider),
      ),
      data: (jobs) => RefreshIndicator(
        onRefresh: () async => ref.invalidate(riderPoolProvider),
        child: jobs.isEmpty
            ? ListView(
                children: const [
                  SizedBox(height: 80),
                  EmptyView(
                    icon: Icons.two_wheeler_rounded,
                    title: 'No jobs right now',
                    message: 'New jobs show here. Pull down to refresh.',
                  ),
                ],
              )
            : ListView.separated(
                padding: const EdgeInsets.all(BSpace.lg),
                itemCount: jobs.length,
                separatorBuilder: (_, _) => const SizedBox(height: BSpace.sm),
                itemBuilder: (context, i) {
                  final j = jobs[i];
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(BSpace.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            '${serviceLabel(j.service)}  •  '
                            '${(j.distanceMeters / 1000).toStringAsFixed(1)} km',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          Text('Pick up: ${j.pickupText}'),
                          Text(
                            'You earn ${j.riderPay.format()}  •  '
                            'collect ${j.cashDue.format()}',
                          ),
                          const SizedBox(height: BSpace.sm),
                          ActionButton(
                            key: Key('grab-${j.orderId}'),
                            label: 'Take this job',
                            variant: ActionButtonVariant.accent,
                            onPressed: () => _grab(j),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

/// Rider earnings: delivered jobs, today and all shown (from my orders).
class EarningsView extends ConsumerWidget {
  const EarningsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(authSessionProvider).value?.userId;
    final orders = ref.watch(myOrdersProvider);
    return orders.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(
        message: failureText(e, 'Could not load earnings.'),
        onRetry: () async => ref.invalidate(myOrdersProvider),
      ),
      data: (list) {
        final done = list
            .where((o) => o.riderId == me && o.status == OrderStatus.delivered)
            .toList();
        if (done.isEmpty) {
          return const EmptyView(
            icon: Icons.account_balance_wallet_rounded,
            title: 'No earnings yet',
            message: 'Your delivered jobs and cash collected show here.',
          );
        }
        final now = DateTime.now();
        bool today(Order o) {
          final t = o.placedAt.toLocal();
          return t.year == now.year && t.month == now.month && t.day == now.day;
        }

        Money sum(Iterable<Order> l, Money Function(Order) f) =>
            l.fold(Money.zero, (m, o) => m + f(o));
        final todays = done.where(today);
        return ListView(
          padding: const EdgeInsets.all(BSpace.lg),
          children: [
            MoneyRow(
              'Earned today',
              sum(todays, (o) => o.riderPay),
              bold: true,
            ),
            MoneyRow('Cash collected today', sum(todays, (o) => o.cashDue)),
            MoneyRow('Earned (last 50 jobs)', sum(done, (o) => o.riderPay)),
            const Divider(height: BSpace.xl),
            for (final o in done)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('${serviceLabel(o.service)}  •  ${o.code}'),
                subtitle: Text(o.dropoffText, maxLines: 1),
                trailing: Text(o.riderPay.format()),
              ),
          ],
        );
      },
    );
  }
}
