import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/src/data/order_providers.dart';
import 'package:feature_orders/src/data/rider_cash.dart';
import 'package:feature_orders/src/data/rider_online.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:feature_orders/src/presentation/order_routes.dart';
import 'package:feature_orders/src/presentation/order_times.dart';
import 'package:feature_orders/src/presentation/rider/cash_card.dart';
import 'package:feature_orders/src/presentation/service_status.dart';
import 'package:feature_orders/src/presentation/tracking.dart';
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

  /// The alert's job for which a fresh job list arrived.
  String? _checkedJob;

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
      ref.read(wantedJobProvider.notifier).clear();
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
    // A finished delivery adds cash on hand: refresh the cash card.
    ref.listen(myOrdersProvider, (prev, next) {
      int done(List<Order>? l) => (l ?? const <Order>[])
          .where((o) => o.status == OrderStatus.delivered)
          .length;
      if (done(prev?.value) != done(next.value)) {
        ref.invalidate(riderCashProvider);
      }
    });
    final orders = ref.watch(myOrdersProvider);
    final mine = orders.value ?? const <Order>[];
    final active = mine
        .where((o) => o.riderId == me && o.status.isActive)
        .firstOrNull;
    // One number can also order as a customer; those are never this rider's jobs.
    final own = mine
        .where(
          (o) => o.customerId == me && o.riderId != me && o.status.isActive,
        )
        .length;
    final delivered = mine
        .where((o) => o.riderId == me && o.status == OrderStatus.delivered)
        .length;
    final pool = ref.watch(riderPoolProvider);
    ref.listen(riderPoolProvider, (_, next) {
      if (next.isLoading || next.hasError) return;
      final id = ref.read(wantedJobProvider);
      if (id != _checkedJob) setState(() => _checkedJob = id);
    });
    // The job from the alert the rider opened, unless it is already theirs.
    final wantedId = ref.watch(wantedJobProvider);
    final wanted = mine.any((o) => o.id == wantedId && o.riderId == me)
        ? null
        : wantedId;
    final wantedJob = pool.value?.where((j) => j.orderId == wanted).firstOrNull;
    return RefreshIndicator(
      onRefresh: () async {
        ref
          ..invalidate(riderPoolProvider)
          ..invalidate(myOrdersProvider)
          ..invalidate(riderCashProvider);
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
        children: [
          if (active != null) ...[
            _ActiveCard(order: active),
            if (isTrackingStatus(active.status))
              RiderLocationSharer(
                key: ValueKey('share-${active.id}'),
                orderId: active.id,
              ),
            const SizedBox(height: 16),
          ],
          if (wantedJob != null) ...[
            Text(
              'Job from your alert',
              style: bText(15, weight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            _JobCard(
              job: wantedJob,
              canTake: active == null,
              onTake: () => _grab(wantedJob),
            ),
            const SizedBox(height: 16),
          ] else if (wanted != null && _checkedJob == wanted) ...[
            WantedJobGone(
              online: ref.watch(riderOnlineProvider.select((s) => s.online)),
              onClose: ref.read(wantedJobProvider.notifier).clear,
            ),
            const SizedBox(height: 16),
          ],
          // Never show "no active job" when the orders did not load.
          if (orders.hasError && !orders.hasValue) ...[
            ErrorView(
              key: const Key('rider-orders-error'),
              message: failureText(
                orders.error!,
                'Could not check your active job.',
              ),
              onRetry: () async => ref.invalidate(myOrdersProvider),
            ),
            const SizedBox(height: 16),
          ],
          const RiderOnlineSwitch(),
          const SizedBox(height: 16),
          const RiderCashCard(),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _Stat(
                  icon: FontAwesomeIcons.truckFast,
                  color: BColors.green,
                  value: '$delivered',
                  label: 'Deliveries (last 50)',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _Stat(
                  icon: FontAwesomeIcons.solidClock,
                  color: BColors.orangeText,
                  value: active == null ? '0' : '1',
                  label: 'Active job',
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Available jobs',
            style: bText(15, weight: FontWeight.w800),
          ),
          Text(
            active == null
                ? 'Jobs near you while you are online. Take one at a time. '
                      'The list refreshes every 15 s.'
                : 'Finish your active job to take a new one.',
            style: bText(12, color: BColors.s500),
          ),
          const SizedBox(height: 10),
          if (own > 0) ...[
            OwnOrdersNote(count: own),
            const SizedBox(height: 10),
          ],
          ...pool.when(
            loading: () => const [
              SizedBox(height: 160, child: LoadingView()),
            ],
            error: (e, _) => [
              ErrorView(
                message: failureText(e, 'Could not load jobs.'),
                onRetry: () async => ref.invalidate(riderPoolProvider),
              ),
            ],
            data: (jobs) => jobs.isEmpty
                ? const [
                    EmptyView(
                      icon: Icons.two_wheeler_rounded,
                      title: 'No jobs right now',
                      message: 'New jobs show here. Pull down to refresh.',
                    ),
                  ]
                : [
                    for (final j in jobs)
                      if (j != wantedJob)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _JobCard(
                            job: j,
                            canTake: active == null,
                            onTake: () => _grab(j),
                          ),
                        ),
                  ],
          ),
        ],
      ),
    );
  }
}

/// The rider opened a "New job" alert, but the job is not in their list.
class WantedJobGone extends StatelessWidget {
  const WantedJobGone({required this.online, required this.onClose, super.key});

  final bool online;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => BCard(
    key: const Key('wanted-job-gone'),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.info_outline_rounded, color: BColors.orangeText),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                online ? 'This job is not available' : 'You are offline',
                style: bText(13, weight: FontWeight.w800),
              ),
              const SizedBox(height: 2),
              Text(
                online
                    ? 'Another rider may have taken it, it was cancelled, or '
                          'it is too far from you.'
                    : 'Go online to see the job from your alert, if it is '
                          'still free.',
                style: bText(12),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Close',
          onPressed: onClose,
          icon: const Icon(Icons.close_rounded, size: 18),
        ),
      ],
    ),
  );
}

/// Tells the rider why orders made with this same number are not in the list.
class OwnOrdersNote extends StatelessWidget {
  const OwnOrdersNote({required this.count, super.key});

  final int count;

  @override
  Widget build(BuildContext context) => BCard(
    key: const Key('rider-own-orders'),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.info_outline_rounded, color: BColors.orangeText),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            count == 1
                ? 'You ordered 1 active order with this same number. You '
                      'cannot deliver your own order, so another rider must '
                      'take it.'
                : 'You ordered $count active orders with this same number. '
                      'You cannot deliver your own orders, so another rider '
                      'must take them.',
            style: bText(12),
          ),
        ),
      ],
    ),
  );
}

class _ActiveCard extends StatelessWidget {
  const _ActiveCard({required this.order});

  final Order order;

  @override
  Widget build(BuildContext context) => BCard(
    key: const Key('rider-active-job'),
    radius: 18,
    bordered: false,
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
    gradient: const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [BColors.green, BColors.sidebarEnd],
    ),
    onTap: () => unawaited(context.push(OrderPaths.order(order.id))),
    child: Row(
      children: [
        const IconTile(
          FontAwesomeIcons.truckFast,
          size: 42,
          iconSize: 18,
          radius: 12,
          color: Colors.white,
          background: Color(0x26FFFFFF),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'You have an active delivery!',
                style: bText(14, weight: FontWeight.w900, color: Colors.white),
              ),
              const SizedBox(height: 2),
              Text(
                [
                  '${order.code} · ${order.status.label}',
                  if (order.storeCash.centavos > 0)
                    'pay the store ${order.storeCash.format()}',
                  'collect ${order.cashDue.format()}',
                  'you earn ${order.riderPay.format()}',
                ].join(' · '),
                style: bText(12, color: const Color(0xB3FFFFFF)),
              ),
            ],
          ),
        ),
        const FaIcon(
          FontAwesomeIcons.chevronRight,
          size: 13,
          color: Color(0x99FFFFFF),
        ),
      ],
    ),
  );
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.icon,
    required this.color,
    required this.value,
    required this.label,
  });

  final FaIconData icon;
  final Color color;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => BCard(
    radius: 14,
    padding: const EdgeInsets.all(14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        IconTile(icon, color: color, size: 32, iconSize: 13, radius: 9),
        const SizedBox(height: 10),
        Text(value, style: bText(20, weight: FontWeight.w900)),
        Text(label, style: bText(11, color: BColors.s400)),
      ],
    ),
  );
}

class _JobCard extends StatelessWidget {
  const _JobCard({
    required this.job,
    required this.canTake,
    required this.onTake,
  });

  final PoolJob job;
  final bool canTake;
  final Future<void> Function() onTake;

  @override
  Widget build(BuildContext context) {
    final j = job;
    return BCard(
      radius: 16,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconTile(
                switch (j.service) {
                  ServiceKind.express => FontAwesomeIcons.boxOpen,
                  ServiceKind.pasalubong => FontAwesomeIcons.gift,
                  ServiceKind.food => FontAwesomeIcons.bowlFood,
                },
                size: 38,
                iconSize: 15,
                radius: 10,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${serviceLabel(j.service)} · '
                      '${(j.distanceMeters / 1000).toStringAsFixed(1)} km road',
                      style: bText(13, weight: FontWeight.w800),
                    ),
                    Text(
                      j.pickupText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: bText(11, color: BColors.s500),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    j.riderPay.format(),
                    style: bText(
                      16,
                      weight: FontWeight.w900,
                      color: BColors.green,
                    ),
                  ),
                  Text('you earn', style: bText(10, color: BColors.s400)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const FaIcon(
                FontAwesomeIcons.moneyBillWave,
                size: 11,
                color: BColors.orangeText,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  [
                    if (j.storeCash.centavos > 0)
                      'Pay the store ${j.storeCash.format()} at pick-up',
                    'Collect ${j.cashDue.format()} cash',
                  ].join(' · '),
                  key: Key('job-cash-${j.orderId}'),
                  style: bText(12, color: BColors.s600),
                ),
              ),
            ],
          ),
          if (j.readyDueAt != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: KitchenTime(j.readyDueAt!),
            ),
          ],
          const SizedBox(height: 10),
          ActionButton(
            key: Key('grab-${j.orderId}'),
            label: 'Take this job',
            variant: ActionButtonVariant.accent,
            onPressed: canTake ? onTake : null,
          ),
        ],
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
        final now = DateTime.now();
        bool today(Order o) {
          final t = o.placedAt.toLocal();
          return t.year == now.year && t.month == now.month && t.day == now.day;
        }

        Money sum(Iterable<Order> l, Money Function(Order) f) =>
            l.fold(Money.zero, (m, o) => m + f(o));
        final todays = done.where(today);
        return ListView(
          padding: EdgeInsets.zero,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 22, 16, 18),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [BColors.green, BColors.sidebarEnd],
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Earnings',
                    style: bText(
                      18,
                      weight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Earned today',
                    style: bText(12, color: const Color(0xB3FFFFFF)),
                  ),
                  Text(
                    sum(todays, (o) => o.riderPay).format(),
                    style: bText(
                      28,
                      weight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                  Text(
                    'Cash collected today: '
                    '${sum(todays, (o) => o.cashDue).format()}',
                    style: bText(12, color: const Color(0xB3FFFFFF)),
                  ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: RiderCashCard(),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
              child: done.isEmpty
                  ? const EmptyView(
                      icon: Icons.account_balance_wallet_rounded,
                      title: 'No earnings yet',
                      message:
                          'Your delivered jobs and cash collected show here.',
                    )
                  : BCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          KeyValueRow(
                            'Earned (last 50 jobs)',
                            sum(done, (o) => o.riderPay).format(),
                            bold: true,
                          ),
                          const Divider(height: 16, color: BColors.s100),
                          for (final o in done)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${serviceLabel(o.service)} · '
                                          '${o.code}',
                                          style: bText(
                                            13,
                                            weight: FontWeight.w700,
                                          ),
                                        ),
                                        Text(
                                          o.dropoffText,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: bText(
                                            11,
                                            color: BColors.s500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    o.riderPay.format(),
                                    style: bText(
                                      13,
                                      weight: FontWeight.w800,
                                      color: BColors.green,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}
