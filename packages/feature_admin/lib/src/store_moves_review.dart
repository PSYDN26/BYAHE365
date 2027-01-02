import 'dart:async';
import 'dart:math' as math;

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_maps/byahe_maps.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_admin/src/admin_data.dart';
import 'package:feature_admin/src/admin_screens.dart' show askText;
import 'package:feature_orders/feature_orders.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

// ignore: specify_nonobvious_property_types, Riverpod 3 has no public family type name.
final storeMovesProvider = FutureProvider.autoDispose
    .family<List<StoreMoveRow>, StoreMoveStatus>(
      (ref, status) => ref.watch(adminRepositoryProvider).storeMoves(status),
    );

/// Admin → Stores → Moves: old and new pin, approve or reject (B365-070).
class StoreMovesReview extends ConsumerStatefulWidget {
  const StoreMovesReview({super.key});

  @override
  ConsumerState<StoreMovesReview> createState() => _StoreMovesReviewState();
}

class _StoreMovesReviewState extends ConsumerState<StoreMovesReview> {
  StoreMoveStatus _status = StoreMoveStatus.pending;

  Future<void> _review(StoreMoveRow m, {required bool approve}) async {
    String? note;
    if (!approve) {
      note = await askText(context, 'Why is this move not approved?');
      if (note == null || note.trim().length < 3) return;
    }
    try {
      await ref
          .read(adminRepositoryProvider)
          .reviewStoreMove(m.id, approve: approve, note: note);
    } on AppFailure catch (e) {
      if (mounted) showFailure(context, e);
    }
    // Also after a refusal: open orders or the request may have changed.
    ref
      ..invalidate(storeMovesProvider)
      ..invalidate(adminCountsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(storeMovesProvider(_status));
    return ListView(
      padding: const EdgeInsets.all(BSpace.lg),
      children: [
        SegmentedButton<StoreMoveStatus>(
          segments: const [
            ButtonSegment(
              value: StoreMoveStatus.pending,
              label: Text('Waiting'),
            ),
            ButtonSegment(
              value: StoreMoveStatus.approved,
              label: Text('Approved'),
            ),
            ButtonSegment(
              value: StoreMoveStatus.rejected,
              label: Text('Rejected'),
            ),
          ],
          selected: {_status},
          onSelectionChanged: (v) => setState(() => _status = v.first),
        ),
        const SizedBox(height: BSpace.md),
        list.when(
          loading: () => const SizedBox(height: 80, child: LoadingView()),
          error: (e, _) => ErrorView(
            message: failureText(e, 'Could not load store moves.'),
            onRetry: () async => ref.invalidate(storeMovesProvider),
          ),
          data: (rows) => rows.isEmpty
              ? const EmptyView(
                  icon: Icons.local_shipping_outlined,
                  title: 'No store moves here',
                )
              : Column(
                  children: [
                    for (final m in rows)
                      Padding(
                        padding: const EdgeInsets.only(bottom: BSpace.md),
                        child: _MoveCard(
                          key: Key('move-${m.id}'),
                          move: m,
                          onApprove: () => _review(m, approve: true),
                          onReject: () => _review(m, approve: false),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _MoveCard extends StatelessWidget {
  const _MoveCard({
    required this.move,
    required this.onApprove,
    required this.onReject,
    super.key,
  });

  final StoreMoveRow move;
  final Future<void> Function() onApprove;
  final Future<void> Function() onReject;

  @override
  Widget build(BuildContext context) {
    final m = move;
    final pending = m.status == StoreMoveStatus.pending;
    final from = LatLng(m.from.lat, m.from.lng);
    final to = LatLng(m.to.lat, m.to.lng);
    final blocked = !m.inServiceArea || m.openOrders > 0;
    final note = context.bText(12, color: context.colors.s500);
    final warn = context.bText(
      12,
      weight: FontWeight.w700,
      color: context.colors.orangeText,
    );
    Widget spot(String label, StoreSpot s, Color color) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.location_on_rounded, color: color, size: 20),
        const SizedBox(width: 6),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: note),
              Text(
                '${s.street}, ${s.place}',
                style: context.bText(13, weight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ],
    );
    return BCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(m.storeName, style: context.bText(15, weight: FontWeight.w800)),
          Text('Reason: ${m.reason}', style: note),
          const SizedBox(height: BSpace.sm),
          spot('Old address', m.from, context.colors.s400),
          const SizedBox(height: 4),
          spot('New address', m.to, BColors.orange),
          const SizedBox(height: BSpace.sm),
          SizedBox(
            height: 240,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(BRadius.control),
              child: ByaheMap(
                center: LatLng(
                  (from.latitude + to.latitude) / 2,
                  (from.longitude + to.longitude) / 2,
                ),
                zoom: _zoomFor(m.movedM),
                children: [
                  pinsLayer([
                    (
                      at: from,
                      color: BColors.s500,
                      icon: Icons.location_on_rounded,
                    ),
                    (
                      at: to,
                      color: BColors.orange,
                      icon: Icons.location_on_rounded,
                    ),
                  ]),
                ],
              ),
            ),
          ),
          const SizedBox(height: BSpace.sm),
          Text(
            'The pin moves ${_distance(m.movedM)} (straight line).',
            style: note,
          ),
          if (m.reviewNote != null) Text('Note: ${m.reviewNote}', style: note),
          if (pending) ...[
            if (!m.inServiceArea)
              Text(
                'The new pin is outside our service area. It cannot be '
                'approved.',
                style: warn,
              ),
            if (m.openOrders > 0)
              Text(
                '${m.openOrders} open order${m.openOrders == 1 ? '' : 's'}. '
                'You can approve when they are finished.'
                '${m.acceptingOrders ? ' Ask the store to stop taking '
                          'orders first.' : ''}',
                key: Key('move-open-orders-${m.id}'),
                style: warn,
              ),
            const SizedBox(height: BSpace.sm),
            Wrap(
              spacing: BSpace.sm,
              runSpacing: BSpace.xs,
              children: [
                ActionButton(
                  key: Key('move-approve-${m.id}'),
                  label: 'Approve move',
                  expand: false,
                  onPressed: blocked ? null : onApprove,
                ),
                ActionButton(
                  key: Key('move-reject-${m.id}'),
                  label: 'Reject',
                  expand: false,
                  variant: ActionButtonVariant.outline,
                  onPressed: onReject,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

String _distance(int m) =>
    m < 1000 ? '$m m' : '${(m / 1000).toStringAsFixed(1)} km';

/// Zoom that shows both pins in about 160 pixels.
double _zoomFor(int meters) =>
    (math.log(152500 * 160 / math.max(meters, 1)) / math.ln2).clamp(8, 17);
