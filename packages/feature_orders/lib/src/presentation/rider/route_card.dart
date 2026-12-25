import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/src/data/order_route.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:feature_orders/src/presentation/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

String _km(int m) => '${(m / 1000).toStringAsFixed(1)} km';

/// The rider's route step (B365-034). Before pick-up: confirm the suggested
/// road route (the map shows it). After pick-up: a warning when the rider
/// is far from it. The fee never changes either way (D22).
class RiderRouteCard extends ConsumerWidget {
  const RiderRouteCard({required this.order, super.key});

  final Order order;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (order.status == OrderStatus.pickedUp) {
      return OffRouteBanner(orderId: order.id);
    }
    if (!const {
      OrderStatus.accepted,
      OrderStatus.preparing,
      OrderStatus.ready,
    }.contains(order.status)) {
      return const SizedBox.shrink();
    }
    final route = ref.watch(orderRouteProvider(order.id));
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: BCard(
        key: const Key('route-card'),
        padding: const EdgeInsets.all(14),
        child: route.when(
          loading: () => const SizedBox(height: 60, child: LoadingView()),
          error: (e, _) => ErrorView(
            message: failureText(e, 'Could not load the route.'),
            onRetry: () async => ref.invalidate(orderRouteProvider(order.id)),
          ),
          data: (r) {
            if (r == null) return const SizedBox.shrink();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const FaIcon(FA.route, size: 14, color: BColors.green),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Suggested route · ${_km(r.distanceM)}',
                        style: bText(14, weight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'The green line on the map, from pick-up to drop-off. You '
                  'may take another road if you need to; the fee stays the '
                  'same.',
                  style: bText(12, color: BColors.s500),
                ),
                const SizedBox(height: 10),
                if (r.confirmed)
                  Row(
                    key: const Key('route-confirmed'),
                    children: [
                      const FaIcon(
                        FA.circleCheck,
                        size: 14,
                        color: BColors.okText,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Route confirmed',
                        style: bText(
                          13,
                          weight: FontWeight.w700,
                          color: BColors.okText,
                        ),
                      ),
                    ],
                  )
                else
                  ActionButton(
                    key: const Key('route-confirm'),
                    label: 'Confirm route',
                    onPressed: () async {
                      try {
                        await ref
                            .read(orderRouteRepositoryProvider)
                            .confirm(order.id);
                        ref.invalidate(orderRouteProvider(order.id));
                      } on AppFailure catch (e) {
                        if (context.mounted) showFailure(context, e);
                      }
                    },
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Asks the server every [every] how far the rider is from the route and
/// warns over 300 m. Quiet when on the route or when there is no position.
class OffRouteBanner extends ConsumerStatefulWidget {
  const OffRouteBanner({
    required this.orderId,
    this.every = const Duration(seconds: 30),
    super.key,
  });

  final String orderId;
  final Duration every;

  @override
  ConsumerState<OffRouteBanner> createState() => _OffRouteBannerState();
}

class _OffRouteBannerState extends ConsumerState<OffRouteBanner> {
  Timer? _timer;
  RouteCheck? _last;

  @override
  void initState() {
    super.initState();
    unawaited(_check());
    _timer = Timer.periodic(widget.every, (_) => unawaited(_check()));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _check() async {
    try {
      final r = await ref
          .read(orderRouteRepositoryProvider)
          .check(widget.orderId);
      if (mounted) setState(() => _last = r);
    } on AppFailure {
      // A missed check is fine; the next one comes soon.
    }
  }

  @override
  Widget build(BuildContext context) {
    final last = _last;
    if (last == null || last.off != true) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: BCard(
        key: const Key('off-route'),
        color: BColors.cream,
        border: BColors.orange,
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const FaIcon(
              FA.triangleExclamation,
              size: 16,
              color: BColors.orangeText,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'You are about ${last.meters ?? 0} m from the suggested '
                'route. That is OK if the road is blocked. The delivery fee '
                'stays the same.',
                style: bText(13, color: BColors.orangeText),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
