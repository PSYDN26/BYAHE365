import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_admin/src/admin_data.dart';
import 'package:feature_orders/feature_orders.dart'
    show OrderPaths, failureText;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Late orders (B365-030). [LateOrdersPanel] refreshes it every minute.
// ignore: specify_nonobvious_property_types, Riverpod 3 has no public autoDispose type name.
final lateOrdersProvider = FutureProvider.autoDispose<List<LateOrder>>(
  (ref) => ref.watch(adminRepositoryProvider).lateOrders(),
);

// ignore: specify_nonobvious_property_types, Riverpod 3 has no public family type name.
final riderChoicesProvider = FutureProvider.autoDispose
    .family<List<RiderChoice>, String>(
      (ref, orderId) =>
          ref.watch(adminRepositoryProvider).riderChoices(orderId),
    );

/// Opens the assign-rider dialog; true when a rider was saved.
Future<bool> showAssignRider(
  BuildContext context, {
  required String orderId,
  required String code,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (_) => AssignRiderDialog(orderId: orderId, code: code),
    ) ??
    false;

/// Red cards for orders past their time limit, shown above the order list.
class LateOrdersPanel extends ConsumerStatefulWidget {
  const LateOrdersPanel({this.onChanged, super.key});

  /// Called every minute and after staff change a rider, so the parent list
  /// refreshes together with this panel.
  final VoidCallback? onChanged;

  @override
  ConsumerState<LateOrdersPanel> createState() => _LateOrdersPanelState();
}

class _LateOrdersPanelState extends ConsumerState<LateOrdersPanel> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(
      const Duration(minutes: 1),
      (_) {
        ref.invalidate(lateOrdersProvider);
        // The list below must not say "No active orders" under late ones.
        widget.onChanged?.call();
      },
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final onChanged = widget.onChanged;
    final late = ref.watch(lateOrdersProvider);
    return late.when(
      // Keep the order list usable: no spinner or error block here.
      loading: () => const SizedBox.shrink(),
      error: (e, _) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Text(
          failureText(e, 'Could not check for late orders.'),
          key: const Key('late-error'),
          style: context.bText(12, color: context.colors.orangeText),
        ),
      ),
      data: (rows) {
        if (rows.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: BCard(
            key: const Key('late-panel'),
            color: context.colors.dangerBg,
            border: context.colors.danger,
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    FaIcon(
                      FA.triangleExclamation,
                      size: 14,
                      color: context.colors.danger,
                    ),
                    const SizedBox(width: BSpace.sm),
                    Text(
                      rows.length == 1
                          ? '1 late order'
                          : '${rows.length} late orders',
                      style: context.bText(
                        14,
                        weight: FontWeight.w800,
                        color: context.colors.danger,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: BSpace.sm),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 220),
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final o in rows)
                        _LateRow(order: o, onChanged: onChanged),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _LateRow extends ConsumerWidget {
  const _LateRow({required this.order, this.onChanged});

  final LateOrder order;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) => InkWell(
    key: Key('late-${order.code}'),
    onTap: () => unawaited(context.push(OrderPaths.order(order.orderId))),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: order.code,
                    style: context.bText(13, weight: FontWeight.w800),
                  ),
                  TextSpan(
                    text: '  ${order.reason} · ${order.minutes} min',
                    style: context.bText(13, color: context.colors.s600),
                  ),
                ],
              ),
            ),
          ),
          if (order.canAssign)
            TextButton(
              key: Key('late-assign-${order.code}'),
              onPressed: () async {
                final saved = await showAssignRider(
                  context,
                  orderId: order.orderId,
                  code: order.code,
                );
                if (saved) {
                  ref.invalidate(lateOrdersProvider);
                  onChanged?.call();
                }
              },
              child: Text(
                order.riderId == null ? 'Assign rider' : 'Change rider',
              ),
            ),
        ],
      ),
    ),
  );
}

/// Pick a free rider and write why. Riders online and nearest come first.
class AssignRiderDialog extends ConsumerStatefulWidget {
  const AssignRiderDialog({
    required this.orderId,
    required this.code,
    super.key,
  });

  final String orderId;
  final String code;

  @override
  ConsumerState<AssignRiderDialog> createState() => _AssignRiderDialogState();
}

class _AssignRiderDialogState extends ConsumerState<AssignRiderDialog> {
  final _reason = TextEditingController();
  String? _picked;
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final rider = _picked;
    if (rider == null) {
      setState(() => _error = 'Pick a rider.');
      return;
    }
    if (_reason.text.trim().length < 3) {
      setState(() => _error = 'Write why you are changing the rider.');
      return;
    }
    try {
      await ref
          .read(adminRepositoryProvider)
          .assignRider(widget.orderId, rider, reason: _reason.text.trim());
      if (mounted) Navigator.of(context).pop(true);
    } on AppFailure catch (e) {
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final choices = ref.watch(riderChoicesProvider(widget.orderId));
    return AlertDialog(
      title: Text('Rider for ${widget.code}'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Flexible(
              child: choices.when(
                loading: () =>
                    const SizedBox(height: 120, child: LoadingView()),
                error: (e, _) => ErrorView(
                  message: failureText(e, 'Could not load riders.'),
                  onRetry: () async =>
                      ref.invalidate(riderChoicesProvider(widget.orderId)),
                ),
                data: (riders) => riders.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 16),
                        child: Text(
                          'No rider can take this order right now. Riders who '
                          'have a job, placed this order or own the store '
                          'are not listed.',
                          key: Key('assign-empty'),
                        ),
                      )
                    : RadioGroup<String>(
                        groupValue: _picked,
                        onChanged: (v) => setState(() {
                          _picked = v;
                          _error = null;
                        }),
                        child: ListView(
                          shrinkWrap: true,
                          children: [
                            for (final r in riders)
                              RadioListTile<String>(
                                key: Key('assign-${r.publicId}'),
                                value: r.riderId,
                                title: Text(r.name),
                                subtitle: Text(
                                  [
                                    r.publicId,
                                    if (r.online) 'Online' else 'Offline',
                                    if (r.km != null)
                                      '${r.km!.toStringAsFixed(1)} km away',
                                  ].join(' · '),
                                ),
                              ),
                          ],
                        ),
                      ),
              ),
            ),
            const SizedBox(height: BSpace.sm),
            TextField(
              key: const Key('assign-reason'),
              controller: _reason,
              maxLength: 200,
              decoration: const InputDecoration(
                labelText: 'Why (saved in the audit log)',
              ),
            ),
            if (_error case final e?)
              Text(
                e,
                key: const Key('assign-error'),
                style: context.bText(13, color: context.colors.orangeText),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        ActionButton(
          key: const Key('assign-save'),
          label: 'Give the job',
          expand: false,
          onPressed: _save,
        ),
      ],
    );
  }
}
