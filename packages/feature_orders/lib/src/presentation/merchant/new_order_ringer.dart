import 'dart:async';

import 'package:byahe_notify/byahe_notify.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/src/data/order_providers.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Says "New order" on every page of the store, again and again until the
/// store accepts or declines (B365-072). An order that waits for a deposit
/// or that was accepted automatically rings one time.
class NewOrderRinger extends ConsumerStatefulWidget {
  const NewOrderRinger({
    required this.storeId,
    required this.child,
    this.play = playNewOrder,
    this.every = const Duration(seconds: 12),
    super.key,
  });

  final String storeId;
  final Widget child;
  final Future<void> Function() play;
  final Duration every;

  @override
  ConsumerState<NewOrderRinger> createState() => _NewOrderRingerState();
}

class _NewOrderRingerState extends ConsumerState<NewOrderRinger> {
  Timer? _again;

  /// Orders that already rang. An answered item change rings again.
  Set<String> _known = {};

  @override
  void initState() {
    super.initState();
    checkAlertSound();
    ref.listenManual(
      storeOrdersProvider(widget.storeId),
      (_, next) {
        if (next.value case final orders?) _check(orders);
      },
      fireImmediately: true,
    );
  }

  @override
  void dispose() {
    _again?.cancel();
    super.dispose();
  }

  void _check(List<Order> orders) {
    final waiting = orders.where(
      (o) => o.status == OrderStatus.placed && !o.customerChoosing,
    );
    final now = {
      for (final o in waiting) '${o.id}:${o.changeTurn?.name}',
      for (final o in orders)
        if (o.status == OrderStatus.awaitingDeposit)
          '${o.id}:deposit'
        else if (o.autoAccepted && o.status == OrderStatus.accepted)
          '${o.id}:auto',
    };
    final fresh = now.difference(_known).isNotEmpty;
    _known = now;
    if (waiting.isEmpty) {
      _again?.cancel();
      _again = null;
    } else if (fresh || _again == null) {
      _again?.cancel();
      _again = Timer.periodic(widget.every, (_) => unawaited(widget.play()));
    }
    if (fresh) unawaited(widget.play());
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      ValueListenableBuilder(
        valueListenable: alertSoundBlocked,
        builder: (context, blocked, _) => blocked
            ? Material(
                key: const Key('sound-blocked'),
                color: BColors.orange,
                child: InkWell(
                  onTap: () => unawaited(widget.play()),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.volume_off_rounded,
                          size: 18,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'The new order sound is off. Tap here to turn it '
                            'on.',
                            style: bText(
                              14,
                              weight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            : const SizedBox.shrink(),
      ),
      Expanded(child: widget.child),
    ],
  );
}
