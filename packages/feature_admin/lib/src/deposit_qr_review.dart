import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_admin/src/admin_data.dart';
import 'package:feature_admin/src/admin_screens.dart' show askText;
import 'package:feature_orders/feature_orders.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

// ignore: specify_nonobvious_property_types, Riverpod 3 has no public family type name.
final depositQrsProvider = FutureProvider.autoDispose
    .family<List<DepositQr>, QrStatus>(
      (ref, status) => ref.watch(adminRepositoryProvider).depositQrs(status),
    );

/// Admin: check merchant deposit QRs before customers see them (D27).
class DepositQrReview extends ConsumerStatefulWidget {
  const DepositQrReview({super.key});

  @override
  ConsumerState<DepositQrReview> createState() => _DepositQrReviewState();
}

class _DepositQrReviewState extends ConsumerState<DepositQrReview> {
  QrStatus _status = QrStatus.pending;

  Future<void> _review(DepositQr q, {required bool approve}) async {
    String? note;
    if (!approve) {
      note = await askText(context, 'Reason for rejecting');
      if (note == null || note.trim().length < 3) return;
    }
    try {
      await ref
          .read(adminRepositoryProvider)
          .reviewDepositQr(q.storeId, approve: approve, note: note);
      ref.invalidate(depositQrsProvider);
    } on AppFailure catch (e) {
      if (mounted) showFailure(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(depositQrsProvider(_status));
    return ListView(
      padding: const EdgeInsets.all(BSpace.lg),
      children: [
        BCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Deposit QR',
                style: context.bText(15, weight: FontWeight.w800),
              ),
              Text(
                'Check that the QR and the account name belong to the store '
                'owner before customers can pay to it.',
                style: context.bText(12, color: context.colors.s500),
              ),
              const SizedBox(height: BSpace.md),
              SegmentedButton<QrStatus>(
                key: const Key('qr-filter'),
                segments: const [
                  ButtonSegment(
                    value: QrStatus.pending,
                    label: Text('Waiting'),
                  ),
                  ButtonSegment(
                    value: QrStatus.approved,
                    label: Text('Approved'),
                  ),
                  ButtonSegment(
                    value: QrStatus.rejected,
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
                  message: failureText(e, 'Could not load deposit QRs.'),
                  onRetry: () async => ref.invalidate(depositQrsProvider),
                ),
                data: (rows) => rows.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: BSpace.lg,
                        ),
                        child: Center(
                          child: Text(
                            'Nothing here.',
                            style: context.bText(
                              13,
                              color: context.colors.s500,
                            ),
                          ),
                        ),
                      )
                    : Column(
                        children: [
                          for (final q in rows)
                            _QrRow(
                              key: Key('qr-row-${q.storeId}'),
                              qr: q,
                              onApprove: q.status == QrStatus.approved
                                  ? null
                                  : () => _review(q, approve: true),
                              onReject: q.status == QrStatus.rejected
                                  ? null
                                  : () => _review(q, approve: false),
                            ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _QrRow extends ConsumerWidget {
  const _QrRow({
    required this.qr,
    required this.onApprove,
    required this.onReject,
    super.key,
  });

  final DepositQr qr;
  final Future<void> Function()? onApprove;
  final Future<void> Function()? onReject;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Container(
    padding: const EdgeInsets.symmetric(vertical: 12),
    decoration: BoxDecoration(
      border: Border(top: BorderSide(color: context.colors.s100)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 140,
          height: 140,
          child: FutureBuilder<String>(
            future: ref
                .read(adminRepositoryProvider)
                .depositQrUrl(qr.photoPath),
            builder: (_, snap) => snap.hasData
                ? Image.network(
                    snap.data!,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => ColoredBox(
                      color: context.colors.s100,
                      child: const Center(
                        child: Icon(Icons.broken_image_outlined),
                      ),
                    ),
                  )
                : ColoredBox(color: context.colors.s100),
          ),
        ),
        const SizedBox(width: BSpace.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                qr.storeName ?? 'Store',
                style: context.bText(14, weight: FontWeight.w800),
              ),
              Text(
                'Account name: ${qr.accountName}',
                style: context.bText(13, weight: FontWeight.w600),
              ),
              if (qr.reviewNote != null)
                Text(
                  'Note: ${qr.reviewNote}',
                  style: context.bText(12, color: context.colors.s500),
                ),
              const SizedBox(height: BSpace.sm),
              Wrap(
                spacing: BSpace.sm,
                children: [
                  ActionButton(
                    key: Key('qr-approve-${qr.storeId}'),
                    label: 'Approve',
                    expand: false,
                    onPressed: onApprove,
                  ),
                  ActionButton(
                    key: Key('qr-reject-${qr.storeId}'),
                    label: 'Reject',
                    expand: false,
                    variant: ActionButtonVariant.outline,
                    onPressed: onReject,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
