import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/src/data/order_providers.dart';
import 'package:feature_orders/src/data/store_fees.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:feature_orders/src/presentation/order_routes.dart';
import 'package:feature_orders/src/presentation/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Merchant order history and earnings (Sherwin, Dec 23).
///
/// Earnings = the food total of DELIVERED orders. The delivery fee is not
/// the store's (it pays the rider), and there is no commission in the MVP.
/// Cancelled and declined orders are listed but earn nothing.
class StoreHistoryView extends ConsumerStatefulWidget {
  const StoreHistoryView({super.key});

  @override
  ConsumerState<StoreHistoryView> createState() => _StoreHistoryViewState();
}

class _StoreHistoryViewState extends ConsumerState<StoreHistoryView> {
  HistoryRange _range = HistoryRange.today;

  @override
  Widget build(BuildContext context) {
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
          : _body(s),
    );
  }

  Widget _body(Store s) {
    final key = (storeId: s.id, range: _range);
    final orders = ref.watch(storeHistoryProvider(key));
    final owed = ref.watch(storeFeesOwedProvider(s.id)).value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ChipRow(
          [for (final r in HistoryRange.values) r.label],
          _range.index,
          (i) => setState(() => _range = HistoryRange.values[i]),
          padding: const EdgeInsets.fromLTRB(
            BSpace.lg,
            BSpace.lg,
            BSpace.lg,
            BSpace.sm,
          ),
        ),
        Expanded(
          child: orders.when(
            loading: () => const LoadingView(),
            error: (e, _) => ErrorView(
              message: failureText(e, 'Could not load past orders.'),
              onRetry: () async => ref.invalidate(storeHistoryProvider(key)),
            ),
            data: (list) => RefreshIndicator(
              onRefresh: () async => ref
                ..invalidate(storeHistoryProvider(key))
                ..invalidate(storeFeesOwedProvider(s.id)),
              child: _HistoryList(orders: list, range: _range, owed: owed),
            ),
          ),
        ),
      ],
    );
  }
}

class _HistoryList extends StatelessWidget {
  const _HistoryList({required this.orders, required this.range, this.owed});

  /// Pick-up fees the store still owes Byahe365, over all time.
  final Money? owed;

  final List<Order> orders;
  final HistoryRange range;

  static Money _sum(Iterable<Order> l, Money Function(Order) f) =>
      l.fold(Money.zero, (m, o) => m + f(o));

  static String _day(DateTime t) {
    const m = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${m[t.month - 1]} ${t.day}';
  }

  static String _time(DateTime t) {
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    final mm = t.minute.toString().padLeft(2, '0');
    return '$h:$mm ${t.hour < 12 ? 'AM' : 'PM'}';
  }

  @override
  Widget build(BuildContext context) {
    final delivered = orders
        .where((o) => o.status == OrderStatus.delivered)
        .toList();
    final notDone = orders.length - delivered.length;
    final earned = _sum(delivered, (o) => o.itemsTotal);
    final deposits = _sum(delivered, (o) => o.deposit);

    // Per day, newest first (only for 7 and 30 days).
    final days = <String, List<Order>>{};
    for (final o in delivered) {
      days.putIfAbsent(_day(o.placedAt.toLocal()), () => []).add(o);
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(BSpace.lg, 0, BSpace.lg, 40),
      children: [
        BCard(
          key: const Key('history-summary'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Earnings · ${range.label}',
                style: bText(12, color: BColors.s500),
              ),
              Text(
                earned.format(),
                key: const Key('history-earned'),
                style: bText(
                  28,
                  weight: FontWeight.w900,
                  color: BColors.green,
                ),
              ),
              const SizedBox(height: BSpace.sm),
              KeyValueRow('Completed orders', '${delivered.length}'),
              KeyValueRow('Deposits received', deposits.format()),
              KeyValueRow('Cancelled or declined', '$notDone'),
              if (owed case final o? when o.centavos > 0)
                KeyValueRow(
                  'Pick-up fees you owe Byahe365 (all time)',
                  o.format(),
                  valueColor: BColors.orangeText,
                  key: const Key('history-fees-owed'),
                ),
              const SizedBox(height: 6),
              Text(
                'Earnings are the item totals of delivered and collected '
                'orders. Delivery fees go to the rider. Booking and '
                'convenience fees go to Byahe365.',
                style: bText(11, color: BColors.s500, height: 1.4),
              ),
            ],
          ),
        ),
        if (range != HistoryRange.today && days.length > 1) ...[
          const SizedBox(height: BSpace.lg),
          const Eyebrow('By day'),
          const SizedBox(height: BSpace.sm),
          BCard(
            child: Column(
              children: [
                for (final e in days.entries)
                  KeyValueRow(
                    '${e.key} · ${e.value.length} '
                    '${e.value.length == 1 ? 'order' : 'orders'}',
                    _sum(e.value, (o) => o.itemsTotal).format(),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: BSpace.lg),
        Eyebrow('Orders (${orders.length})'),
        const SizedBox(height: BSpace.sm),
        if (orders.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: BSpace.lg),
            child: EmptyView(
              icon: Icons.receipt_long_rounded,
              title: 'No finished orders',
              message: 'Completed and cancelled orders show here.',
            ),
          )
        else
          BCard(
            child: Column(
              children: [
                for (final o in orders) _OrderLine(o, _day, _time),
              ],
            ),
          ),
        if (orders.length >= 500)
          Padding(
            padding: const EdgeInsets.only(top: BSpace.sm),
            child: Text(
              'Showing the latest 500 orders.',
              style: bText(11, color: BColors.s500),
            ),
          ),
      ],
    );
  }
}

class _OrderLine extends StatelessWidget {
  const _OrderLine(this.o, this.day, this.time);

  final Order o;
  final String Function(DateTime) day;
  final String Function(DateTime) time;

  @override
  Widget build(BuildContext context) {
    final done = o.status == OrderStatus.delivered;
    final t = o.placedAt.toLocal();
    final items = [
      for (final i in o.availableItems) '${i.qty} × ${i.name}',
    ].join(', ');
    return InkWell(
      key: Key('history-order-${o.id}'),
      onTap: () => unawaited(context.push(OrderPaths.order(o.id))),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    [o.code, ?o.customerName].join(' · '),
                    style: bText(13, weight: FontWeight.w700),
                  ),
                  if (items.isNotEmpty)
                    Text(
                      items,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: bText(12, color: BColors.s600),
                    ),
                  Text(
                    [
                      '${day(t)}, ${time(t)}',
                      if (o.isPickup) 'Customer pick-up',
                    ].join(' · '),
                    style: bText(11, color: BColors.s500),
                  ),
                ],
              ),
            ),
            Tag(
              o.statusText(),
              background: done ? BColors.okBg : BColors.s100,
              foreground: done ? BColors.okText : BColors.s600,
            ),
            const SizedBox(width: BSpace.sm),
            SizedBox(
              width: 84,
              child: Text(
                o.itemsTotal.format(),
                textAlign: TextAlign.right,
                style:
                    bText(
                      13,
                      weight: FontWeight.w800,
                      color: done ? BColors.s900 : BColors.s400,
                    ).copyWith(
                      decoration: done ? null : TextDecoration.lineThrough,
                    ),
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: BColors.s400,
            ),
          ],
        ),
      ),
    );
  }
}
