import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/src/data/order_providers.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:feature_orders/src/presentation/chat_screen.dart';
import 'package:feature_orders/src/presentation/widgets.dart';
import 'package:feature_profile/feature_profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Picks a photo for the QR. Tests replace it.
typedef QrPhotoPicker =
    Future<({List<int> bytes, String mimeType})?> Function();

Future<({List<int> bytes, String mimeType})?> _pickQr() async {
  final p = await pickWebp(PhotoUse.proof);
  return p == null ? null : (bytes: p.bytes, mimeType: p.mimeType);
}

String qrStatusText(QrStatus s) => switch (s) {
  QrStatus.pending => 'Waiting for Byahe365 review',
  QrStatus.approved => 'Approved. Customers see it when a deposit is due.',
  QrStatus.rejected => 'Not approved',
};

/// Merchant: upload the deposit QR and account name (D27).
class DepositQrSection extends ConsumerStatefulWidget {
  const DepositQrSection({
    required this.storeId,
    this.pickPhoto = _pickQr,
    super.key,
  });

  final String storeId;
  final QrPhotoPicker pickPhoto;

  @override
  ConsumerState<DepositQrSection> createState() => _DepositQrSectionState();
}

class _DepositQrSectionState extends ConsumerState<DepositQrSection> {
  final _name = TextEditingController();
  bool _filled = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _name.text.trim();
    if (name.length < 2) {
      showFailure(
        context,
        const RejectedFailure('Write the account name shown in your e-wallet.'),
      );
      return;
    }
    final photo = await pickOrTell(context, widget.pickPhoto);
    if (photo == null || !mounted) return;
    try {
      await ref
          .read(storeRepositoryProvider)
          .submitDepositQr(
            widget.storeId,
            photo.bytes,
            contentType: photo.mimeType,
            accountName: name,
          );
      ref.invalidate(myDepositQrProvider(widget.storeId));
    } on AppFailure catch (e) {
      if (mounted) showFailure(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final qr = ref.watch(myDepositQrProvider(widget.storeId));
    return qr.when(
      loading: () => const SizedBox(height: 60, child: LoadingView()),
      error: (e, _) => ErrorView(
        message: failureText(e, 'Could not load your deposit QR.'),
        onRetry: () async =>
            ref.invalidate(myDepositQrProvider(widget.storeId)),
      ),
      data: (q) {
        if (!_filled && q != null) {
          _filled = true;
          _name.text = q.accountName;
        }
        return Column(
          key: const Key('deposit-qr-section'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Customers pay the deposit to this QR (GCash, Maya or bank). '
              'Byahe365 checks it first. A new picture or name is checked again.',
              style: context.bText(12, color: context.colors.s500),
            ),
            const SizedBox(height: 8),
            if (q?.status != QrStatus.approved)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'Until a QR is approved, customers have to ask you in the '
                  'chat how to pay the deposit.',
                  key: const Key('deposit-qr-missing'),
                  style: context.bText(
                    12,
                    weight: FontWeight.w700,
                    color: context.colors.orangeText,
                  ),
                ),
              ),
            if (q != null) ...[
              Row(
                children: [
                  Tag(
                    qrStatusText(q.status),
                    key: const Key('deposit-qr-status'),
                    background: q.status == QrStatus.approved
                        ? context.colors.mint
                        : q.status == QrStatus.rejected
                        ? context.colors.warmBg
                        : context.colors.s100,
                    foreground: q.status == QrStatus.approved
                        ? context.colors.greenDark
                        : q.status == QrStatus.rejected
                        ? context.colors.orangeText
                        : context.colors.s500,
                    size: 11,
                  ),
                ],
              ),
              if (q.status == QrStatus.rejected && q.reviewNote != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'Reason: ${q.reviewNote}',
                    style: context.bText(12, color: context.colors.orangeText),
                  ),
                ),
              const SizedBox(height: 8),
              _SignedQrImage(path: q.photoPath),
            ],
            FieldLabel(
              'Account name (as shown in the e-wallet)',
              child: TextField(
                key: const Key('deposit-qr-name'),
                controller: _name,
                maxLength: 80,
              ),
            ),
            ActionButton(
              key: const Key('deposit-qr-upload'),
              label: q == null ? 'Upload QR and send for review' : 'Replace QR',
              variant: ActionButtonVariant.outline,
              icon: Icons.qr_code_2_rounded,
              onPressed: _submit,
            ),
          ],
        );
      },
    );
  }
}

class _SignedQrImage extends ConsumerWidget {
  const _SignedQrImage({required this.path});

  final String path;

  @override
  Widget build(BuildContext context, WidgetRef ref) => FutureBuilder<String>(
    future: ref.read(storeRepositoryProvider).depositQrUrl(path),
    builder: (_, snap) => snap.hasData
        ? Center(
            child: Image.network(
              snap.data!,
              height: 180,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          )
        : const SizedBox(height: 8),
  );
}

/// Customer: the store's approved QR on an order waiting for a deposit.
class DepositQrCard extends ConsumerWidget {
  const DepositQrCard({required this.orderId, super.key});

  final String orderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final qr = ref.watch(depositQrForOrderProvider(orderId));
    return qr.when(
      loading: () => const SizedBox.shrink(),
      error: (e, _) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: ErrorView(
          message: failureText(e, 'Could not load how to pay the deposit.'),
          onRetry: () async => ref.invalidate(
            depositQrForOrderProvider(orderId),
          ),
        ),
      ),
      data: (q) => q == null
          ? Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: BCard(
                key: const Key('deposit-qr-none'),
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'How to pay the deposit',
                      style: context.bText(14, weight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'This store has no QR in the app yet.\n'
                      '1. Ask the store in the chat for its GCash, Maya or '
                      'bank details.\n'
                      '2. Pay in your e-wallet or bank app.\n'
                      '3. Send a photo of the receipt in the chat.',
                      style: context.bText(
                        13,
                        color: context.colors.s600,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 10),
                    ActionButton(
                      key: const Key('deposit-ask-store'),
                      label: 'Ask the store in the chat',
                      icon: Icons.chat_bubble_outline_rounded,
                      onPressed: () async =>
                          openOrderChat(context, ref, orderId),
                    ),
                  ],
                ),
              ),
            )
          : Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: BCard(
                key: const Key('deposit-qr-card'),
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    Text(
                      'Pay the deposit to this QR',
                      style: context.bText(14, weight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    Image.network(
                      q.url,
                      height: 220,
                      errorBuilder: (_, _, _) => Text(
                        'The QR picture could not load. Pull to refresh.',
                        style: context.bText(12, color: context.colors.s500),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Account name: ${q.accountName}',
                      style: context.bText(13, weight: FontWeight.w700),
                    ),
                    Text(
                      'Checked by Byahe365. Check the name before you pay, then '
                      'add your proof in the chat.',
                      textAlign: TextAlign.center,
                      style: context.bText(11, color: context.colors.s500),
                    ),
                    const SizedBox(height: 10),
                    ActionButton(
                      key: const Key('deposit-send-proof'),
                      label: 'Send the proof in the chat',
                      variant: ActionButtonVariant.outline,
                      icon: Icons.receipt_long_rounded,
                      onPressed: () async =>
                          openOrderChat(context, ref, orderId),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
