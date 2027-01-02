import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/src/data/order_providers.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:feature_orders/src/presentation/order_routes.dart';
import 'package:feature_orders/src/presentation/order_times.dart';
import 'package:feature_orders/src/presentation/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

const List<ServiceKind?> _services = [
  null,
  ServiceKind.food,
  ServiceKind.express,
  ServiceKind.pasalubong,
];

FaIconData _serviceIcon(ServiceKind s) => switch (s) {
  ServiceKind.food => FontAwesomeIcons.bowlFood,
  ServiceKind.express => FontAwesomeIcons.boxOpen,
  ServiceKind.pasalubong => FontAwesomeIcons.gift,
};

/// The person's orders, newest first, updated live, with service and
/// status filters (prototype ActivityPage).
class ActivityList extends ConsumerStatefulWidget {
  const ActivityList({super.key});

  @override
  ConsumerState<ActivityList> createState() => _ActivityListState();
}

class _ActivityListState extends ConsumerState<ActivityList> {
  int _service = 0;
  int _status = 0;

  bool _keep(Order o) {
    final s = _services[_service];
    if (s != null && o.service != s) return false;
    return switch (_status) {
      1 => o.status.isActive,
      2 => o.status == OrderStatus.delivered,
      3 =>
        o.status == OrderStatus.cancelled || o.status == OrderStatus.declined,
      _ => true,
    };
  }

  @override
  Widget build(BuildContext context) {
    final orders = ref.watch(myOrdersProvider);
    final count = orders.value?.length;
    return Column(
      children: [
        Container(
          width: double.infinity,
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Activity', style: bText(20, weight: FontWeight.w900)),
              const SizedBox(height: 2),
              Text(
                count == null
                    ? 'Your orders'
                    : '$count ${count == 1 ? 'transaction' : 'transactions'}',
                style: bText(12, color: BColors.s500),
              ),
              ChipRow(
                const ['All', 'Food', 'Express', 'Pasalubong'],
                _service,
                (i) => setState(() => _service = i),
                icons: const [
                  FontAwesomeIcons.list,
                  FontAwesomeIcons.bowlFood,
                  FontAwesomeIcons.boxOpen,
                  FontAwesomeIcons.gift,
                ],
                padding: const EdgeInsets.only(top: 14, bottom: 8),
              ),
              ChipRow(
                const ['All', 'Active', 'Done', 'Cancelled'],
                _status,
                (i) => setState(() => _status = i),
                padding: const EdgeInsets.only(bottom: 14),
              ),
            ],
          ),
        ),
        Expanded(
          child: orders.when(
            loading: () => const LoadingView(),
            error: (e, _) => ErrorView(
              message: failureText(e, 'Could not load your orders.'),
              onRetry: () async => ref.invalidate(myOrdersProvider),
            ),
            data: (all) {
              final list = all.where(_keep).toList();
              if (all.isEmpty) {
                return const EmptyView(
                  icon: Icons.receipt_long_rounded,
                  title: 'No orders yet',
                  message: 'Your food, pasalubong and parcel orders show here.',
                );
              }
              if (list.isEmpty) {
                return Center(
                  child: Text(
                    'No activity found',
                    style: bText(
                      14,
                      weight: FontWeight.w700,
                      color: BColors.s400,
                    ),
                  ),
                );
              }
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
                itemCount: list.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, i) => _OrderCard(list[i]),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _OrderCard extends StatelessWidget {
  const _OrderCard(this.order);

  final Order order;

  @override
  Widget build(BuildContext context) {
    final o = order;
    final title = o.isExpress ? 'Parcel to ${o.dropoffText}' : o.pickupText;
    final detail = o.items.isEmpty
        ? '${serviceLabel(o.service)} · ${o.code}'
        : [
            for (final i in o.availableItems) '${i.qty}× ${i.name}',
          ].join(', ');
    return BCard(
      radius: 14,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      onTap: () => unawaited(context.push(OrderPaths.order(o.id))),
      child: Row(
        children: [
          IconTile(
            _serviceIcon(o.service),
            size: 44,
            iconSize: 18,
            radius: 12,
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: bText(13, weight: FontWeight.w800),
                ),
                Text(
                  detail,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: bText(11, color: BColors.s500),
                ),
                if (o.hasArrival)
                  Text(
                    'Arrives about ${arrivalWindow(context, o.etaAt!)}',
                    style: bText(
                      11,
                      weight: FontWeight.w700,
                      color: BColors.green,
                    ),
                  ),
                if (o.isPickup && o.isCooking)
                  Text(
                    'Collect at about ${clockText(context, o.readyDueAt!)}',
                    style: bText(
                      11,
                      weight: FontWeight.w700,
                      color: BColors.green,
                    ),
                  ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    StatusChip(
                      o.status,
                      label: o.statusText(forCustomer: true),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _ago(o.placedAt),
                      style: bText(10, color: BColors.s400),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                o.cashDue.format(),
                style: bText(14, weight: FontWeight.w900),
              ),
              const SizedBox(height: 4),
              const FaIcon(
                FontAwesomeIcons.chevronRight,
                size: 10,
                color: BColors.s300,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

String _ago(DateTime d) {
  final m = DateTime.now().difference(d).inMinutes;
  if (m < 1) return 'Just now';
  if (m < 60) return '${m}m ago';
  if (m < 60 * 24) return '${m ~/ 60}h ago';
  return '${m ~/ (60 * 24)}d ago';
}
