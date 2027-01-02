import 'dart:async';

import 'package:byahe_ui/byahe_ui.dart';
import 'package:clock/clock.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// "2:45 PM" on this phone.
String clockText(BuildContext context, DateTime at) =>
    TimeOfDay.fromDateTime(at.toLocal()).format(context);

/// The arrival window, "2:45 PM – 2:55 PM". Same window as `food.eta_text`.
String arrivalWindow(BuildContext context, DateTime eta) =>
    '${clockText(context, eta)} – '
    '${clockText(context, eta.add(arrivalSpread))}';

const arrivalSpread = Duration(minutes: 10);

/// Whole minutes from now, rounded up. Negative when [at] is in the past.
int minutesUntil(DateTime at) =>
    (at.difference(clock.now()).inSeconds / 60).ceil();

/// Builds again every 20 s, so "ready in 5 min" stays true.
class TimeTicker extends StatefulWidget {
  const TimeTicker({required this.builder, super.key});

  final WidgetBuilder builder;

  @override
  State<TimeTicker> createState() => _TimeTickerState();
}

class _TimeTickerState extends State<TimeTicker> {
  late final Timer _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(
      const Duration(seconds: 20),
      (_) => setState(() {}),
    );
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}

/// Customer: the store's confirmation and when the food arrives (B365-072).
class ArrivalCard extends StatelessWidget {
  const ArrivalCard({required this.order, super.key});

  final Order order;

  @override
  Widget build(BuildContext context) => TimeTicker(builder: _build);

  Widget _build(BuildContext context) {
    final o = order;
    final eta = o.etaAt!;
    final from = minutesUntil(eta);
    final late = minutesUntil(eta.add(arrivalSpread)) <= 0;
    final kitchenLate = o.isCooking && minutesUntil(o.readyDueAt!) <= 0;
    final text = switch (o.status) {
      OrderStatus.pickedUp => 'Your food is on the way.',
      OrderStatus.ready =>
        o.riderId == null
            ? 'Your food is ready. We are finding a rider.'
            : 'Your food is ready. The rider is picking it up.',
      _ when kitchenLate => 'The store needs a little more time.',
      _ =>
        'The store confirmed your order. Preparation: about '
            '${o.prepMinutes} minutes, ready at '
            '${clockText(context, o.readyDueAt!)}.',
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: BCard(
        key: const Key('arrival-card'),
        color: context.colors.mint,
        border: context.colors.green,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Estimated arrival',
              style: context.bText(12, color: context.colors.s600),
            ),
            const SizedBox(height: 2),
            Text(
              late
                  ? 'Any minute now'
                  : from <= 0
                  ? 'In a few minutes'
                  : '$from–${from + arrivalSpread.inMinutes} min',
              key: const Key('arrival-minutes'),
              style: context.bText(
                24,
                weight: FontWeight.w900,
                color: context.colors.green,
              ),
            ),
            Text(
              late
                  ? 'This takes longer than planned '
                        '(${arrivalWindow(context, eta)}).'
                  : arrivalWindow(context, eta),
              style: context.bText(13, weight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              text,
              style: context.bText(
                13,
                color: context.colors.s700,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Customer: when and where to collect a pick-up order (B365-073).
class CollectCard extends StatelessWidget {
  const CollectCard({required this.order, super.key});

  final Order order;

  @override
  Widget build(BuildContext context) => switch (order.status) {
    OrderStatus.accepted ||
    OrderStatus.preparing ||
    OrderStatus.ready => TimeTicker(builder: _build),
    _ => const SizedBox.shrink(),
  };

  Widget _build(BuildContext context) {
    final o = order;
    final ready = o.status == OrderStatus.ready;
    final due = o.readyDueAt;
    final left = due == null ? null : minutesUntil(due);
    final head = ready
        ? 'Ready now'
        : left == null
        ? 'Being prepared'
        : left <= 0
        ? 'Any minute now'
        : 'Ready in $left min';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: BCard(
        key: const Key('collect-card'),
        color: context.colors.mint,
        border: context.colors.green,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'You collect this order',
              style: context.bText(12, color: context.colors.s600),
            ),
            const SizedBox(height: 2),
            Text(
              head,
              style: context.bText(
                24,
                weight: FontWeight.w900,
                color: context.colors.green,
              ),
            ),
            if (!ready && left != null && left > 0)
              Text(
                'About ${clockText(context, due!)}',
                style: context.bText(13, weight: FontWeight.w700),
              ),
            const SizedBox(height: 8),
            Text(
              ready
                  ? 'Go to ${o.pickupText}. Show #${o.code} and pay '
                        '${o.cashDue.format()} in cash.'
                  : 'We tell you when it is ready. Then show #${o.code} at '
                        '${o.pickupText} and pay ${o.cashDue.format()} in '
                        'cash.',
              style: context.bText(
                13,
                color: context.colors.s700,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Store, rider and staff: when the food is ready, or how late it is.
class KitchenTime extends StatelessWidget {
  const KitchenTime(this.readyDueAt, {super.key});

  final DateTime readyDueAt;

  @override
  Widget build(BuildContext context) => TimeTicker(
    builder: (context) {
      final left = minutesUntil(readyDueAt);
      final late = left <= 0;
      return Tag(
        late
            ? (left == 0 ? 'Ready time is now' : '${-left} min late')
            : 'Ready in $left min · ${clockText(context, readyDueAt)}',
        background: late ? context.colors.warmSoft : null,
        foreground: late ? context.colors.orangeText : null,
      );
    },
  );
}

/// The store picks how long the food takes. Nothing is chosen at first, so
/// the time is always a real answer.
class PrepTimeField extends StatefulWidget {
  const PrepTimeField({
    required this.onChanged,
    this.pickup = false,
    super.key,
  });

  /// The customer collects it, so no rider is called.
  final bool pickup;

  /// Null while there is no valid time.
  final ValueChanged<int?> onChanged;

  static const choices = [5, 10, 15, 20, 25];
  static const max = 120;

  @override
  State<PrepTimeField> createState() => _PrepTimeFieldState();
}

class _PrepTimeFieldState extends State<PrepTimeField> {
  final _custom = TextEditingController();
  int _index = -1;

  bool get _isCustom => _index == PrepTimeField.choices.length;

  @override
  void dispose() {
    _custom.dispose();
    super.dispose();
  }

  int? get _typed {
    final n = int.tryParse(_custom.text);
    return n != null && n >= 1 && n <= PrepTimeField.max ? n : null;
  }

  @override
  Widget build(BuildContext context) => BCard(
    key: const Key('prep-time'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'How long to prepare?',
          style: context.bText(14, weight: FontWeight.w800),
        ),
        const SizedBox(height: 2),
        Text(
          widget.pickup
              ? 'The customer sees this time and comes to collect the order.'
              : 'The customer sees this time. Riders are called near the end, '
                    'or when you mark the order ready.',
          style: context.bText(12, color: context.colors.s600, height: 1.4),
        ),
        ChipRow(
          [
            for (final m in PrepTimeField.choices) '$m min',
            'Custom',
          ],
          _index,
          (i) {
            setState(() => _index = i);
            widget.onChanged(_isCustom ? _typed : PrepTimeField.choices[i]);
          },
          padding: const EdgeInsets.only(top: 10),
        ),
        if (_isCustom)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: TextField(
              key: const Key('prep-custom'),
              controller: _custom,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(3),
              ],
              decoration: InputDecoration(
                labelText: 'Minutes (1 to ${PrepTimeField.max})',
                errorText: _custom.text.isNotEmpty && _typed == null
                    ? 'Type 1 to ${PrepTimeField.max}'
                    : null,
              ),
              onChanged: (_) {
                setState(() {});
                widget.onChanged(_typed);
              },
            ),
          ),
      ],
    ),
  );
}

/// The store confirms the time before the customer is told.
Future<bool> confirmPrepTime(
  BuildContext context,
  Order order,
  int minutes,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Accept #${order.code}?'),
        content: Text(
          'Preparation: $minutes ${minutes == 1 ? 'minute' : 'minutes'}. '
          'Ready at '
          '${clockText(context, clock.now().add(Duration(minutes: minutes)))}. '
          'The customer gets this confirmation now.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Go back'),
          ),
          FilledButton(
            key: const Key('prep-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Accept order'),
          ),
        ],
      ),
    ) ??
    false;
