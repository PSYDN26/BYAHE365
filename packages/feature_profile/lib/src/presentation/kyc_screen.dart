import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_profile/src/data/profile_providers.dart';
import 'package:feature_profile/src/domain/models.dart';
import 'package:feature_profile/src/media/webp_photo.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Partner documents: what is needed, what was sent, what was approved.
class KycScreen extends ConsumerWidget {
  const KycScreen({super.key});

  Future<void> _upload(
    BuildContext context,
    WidgetRef ref,
    KycDocType type,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final agreed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Identity verification'),
        content: const Text(
          'Your ID and any selfie will be stored privately for authorized '
          'identity reviewers. Approval enables cash on delivery or '
          'partner registration. No automated facial recognition is used. '
          'Contact support for an alternative verification method or '
          'privacy requests.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (agreed != true || !context.mounted) return;
    final selfie = type == KycDocType.selfie;
    var source = selfie ? PhotoSource.camera : PhotoSource.gallery;
    if (!kIsWeb && !selfie) {
      final chosen = await showModalBottomSheet<PhotoSource>(
        context: context,
        builder: (context) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_camera_rounded),
                title: const Text('Take a photo'),
                onTap: () => Navigator.pop(context, PhotoSource.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_rounded),
                title: const Text('Choose from gallery'),
                onTap: () => Navigator.pop(context, PhotoSource.gallery),
              ),
            ],
          ),
        ),
      );
      if (chosen == null) return;
      source = chosen;
    }
    final photo = await pickWebp(
      selfie ? PhotoUse.selfie : PhotoUse.document,
      source: source,
    );
    if (photo == null) return;
    try {
      await ref
          .read(kycRepositoryProvider)
          .submit(type, photo.bytes, mimeType: photo.mimeType);
      ref
        ..invalidate(myKycProvider)
        ..invalidate(myCodEligibleProvider);
      messenger.showSnackBar(
        SnackBar(content: Text('${type.text} sent for review.')),
      );
    } on AppFailure catch (f) {
      messenger.showSnackBar(SnackBar(content: Text(f.message)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(authSessionProvider).value?.role;
    final docs = ref.watch(myKycProvider);
    final needed = role == null
        ? const <KycDocType>[]
        : KycDocType.requiredFor(role);
    return Scaffold(
      appBar: AppBar(title: const Text('My documents')),
      body: docs.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(
          message: e is AppFailure ? e.message : 'Could not load documents.',
          onRetry: () async => ref.invalidate(myKycProvider),
        ),
        data: (sent) => ListView(
          padding: const EdgeInsets.all(BSpace.lg),
          children: [
            Text(
              role == AppRole.customer
                  ? 'Verify your identity to enable cash on delivery. '
                        'You can browse before approval.'
                  : 'Send a clear photo of each required document for review.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (role == AppRole.customer)
              ref
                  .watch(myCodEligibleProvider)
                  .when(
                    loading: () => const Text('Checking COD eligibility…'),
                    error: (_, _) => const Text(
                      'Could not confirm COD eligibility. Try again later.',
                    ),
                    data: (eligible) => Text(
                      eligible
                          ? 'Cash on delivery enabled'
                          : 'COD not yet enabled',
                    ),
                  ),
            if (needed.contains(KycDocType.selfie))
              const Text(
                'Take a clear selfie holding your ID. A reviewer will '
                'compare the photos and arrange a live identity check. '
                'A selfie alone is not proof of liveness.',
              ),
            const SizedBox(height: BSpace.md),
            for (final type in needed)
              _DocTile(
                type: type,
                latest: sent.where((d) => d.type == type).firstOrNull,
                onUpload: () => _upload(context, ref, type),
              ),
          ],
        ),
      ),
    );
  }
}

class _DocTile extends StatelessWidget {
  const _DocTile({
    required this.type,
    required this.latest,
    required this.onUpload,
  });

  final KycDocType type;
  final KycDocument? latest;
  final Future<void> Function() onUpload;

  @override
  Widget build(BuildContext context) {
    final status = latest?.status;
    final (icon, color, text) = switch (status) {
      KycStatus.approved => (
        Icons.check_circle_rounded,
        BColors.ok,
        'Approved',
      ),
      KycStatus.submitted => (
        Icons.hourglass_top_rounded,
        BColors.orangeText,
        'Waiting for review',
      ),
      KycStatus.rejected => (
        Icons.error_rounded,
        BColors.danger,
        latest?.reviewNote ?? 'Please send a new photo',
      ),
      null => (Icons.upload_file_rounded, BColors.muted, 'Not sent yet'),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: BSpace.sm),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(BSpace.md),
          child: Row(
            children: [
              Icon(icon, color: color),
              const SizedBox(width: BSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      type.text,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(text, style: TextStyle(color: color, fontSize: 12)),
                  ],
                ),
              ),
              if (status != KycStatus.approved)
                ActionButton(
                  label: status == null ? 'Upload' : 'Replace',
                  expand: false,
                  variant: ActionButtonVariant.outline,
                  onPressed: onUpload,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
