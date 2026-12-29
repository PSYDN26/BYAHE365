import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_profile/src/data/profile_providers.dart';
import 'package:feature_profile/src/domain/models.dart';
import 'package:feature_profile/src/domain/repositories.dart';
import 'package:feature_profile/src/kyc_checks/kyc_analyzer.dart';
import 'package:feature_profile/src/kyc_checks/kyc_hints.dart';
import 'package:feature_profile/src/live_selfie/live_selfie_screen.dart';
import 'package:feature_profile/src/media/webp_photo.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Consent shown before each upload (version [kycNoticeVersion]).
const kycConsentText =
    'Your ID and live selfie will be stored privately for authorized '
    'identity reviewers. They turn on cash on delivery or partner '
    'registration. Your phone also checks that the photo is clear, looks '
    'for a face, and reads the ID text to compare the name, age and expiry '
    'with your account. The ID text stays on your phone: we keep only the '
    'results and a protected code of the ID number to stop duplicate '
    'accounts. In the live selfie the app finds your face and checks that '
    'you move and that the light on your face changes. It does not compare '
    'your face with your ID or with other people: no facial recognition is '
    'used. For customers, if every check passes, the system turns on cash on '
    'delivery by itself, with a limit, until our staff look at your ID. In '
    'all other cases a person decides. Contact support for an alternative verification '
    'method or privacy requests.';

/// A picture that Android kept for us after it closed the app mid-upload.
typedef LostKycPhoto = ({KycDocType type, WebpPhoto photo});

/// Partner documents: what is needed, what was sent, what was approved.
class KycScreen extends ConsumerStatefulWidget {
  const KycScreen({
    super.key,
    this.recoverLost = recoverLostKycPhoto,
    this.analyze = analyzeKycPhoto,
    this.liveSelfie = const LiveSelfieScreen(),
  });

  /// Finds an upload that Android cut off by closing the app (tests fake it).
  final Future<LostKycPhoto?> Function() recoverLost;

  /// The free photo checks (tests fake them).
  final Future<KycHints> Function(
    KycDocType type,
    Uint8List bytes, {
    required String? accountName,
    DateTime? today,
  })
  analyze;

  /// The live selfie page (tests fake it).
  final Widget liveSelfie;

  @override
  ConsumerState<KycScreen> createState() => _KycScreenState();
}

/// Android may close the app while the camera is open. The marker set before
/// the camera opened says which document it was; the picture itself comes
/// back from the picker.
Future<LostKycPhoto?> recoverLostKycPhoto() async {
  try {
    final tag = await PhotoPickMarker.read();
    if (tag == null || !tag.startsWith('kyc:')) return null;
    await PhotoPickMarker.clear();
    final type = KycDocType.fromWire(tag.substring(4));
    if (type == null) return null;
    final photo = await recoverLostPhoto(
      type == KycDocType.selfie ? PhotoUse.selfie : PhotoUse.document,
    );
    return photo == null ? null : (type: type, photo: photo);
  } on Object {
    return null;
  }
}

class _KycScreenState extends ConsumerState<KycScreen> {
  /// While documents wait for review, look again every 30 s so approvals
  /// and requests for a new copy show without a manual refresh.
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_recover()));
    _poll = Timer.periodic(const Duration(seconds: 30), (_) {
      final docs = ref.read(myKycProvider).value;
      if (!mounted || docs == null) return;
      if (docs.any((d) => d.status == KycStatus.submitted)) {
        ref
          ..invalidate(myKycProvider)
          ..invalidate(myCodEligibleProvider);
      }
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _recover() async {
    final lost = await widget.recoverLost();
    if (lost == null || !mounted) return;
    await _send(ScaffoldMessenger.of(context), lost.type, lost.photo);
  }

  Future<void> _send(
    ScaffoldMessengerState messenger,
    KycDocType type,
    WebpPhoto photo, {
    LiveSelfie? live,
  }) async {
    final repo = ref.read(kycRepositoryProvider);
    try {
      final docId = await repo.submit(
        type,
        photo.bytes,
        mimeType: photo.mimeType,
      );
      ref
        ..invalidate(myKycProvider)
        ..invalidate(myCodEligibleProvider);
      messenger.showSnackBar(
        SnackBar(content: Text('${type.text} sent for review.')),
      );
      unawaited(_check(repo, docId, type, photo, live));
    } on AppFailure catch (f) {
      messenger.showSnackBar(SnackBar(content: Text(f.message)));
    }
  }

  /// Free checks after the upload, as hints for the reviewer. Best effort:
  /// a failure here never blocks the upload.
  Future<void> _check(
    KycRepository repo,
    String docId,
    KycDocType type,
    WebpPhoto photo,
    LiveSelfie? live,
  ) async {
    try {
      String? name;
      try {
        name = (await ref.read(myProfileProvider.future)).displayName;
      } on Object {
        name = null;
      }
      var hints = await widget.analyze(
        type,
        live?.first ?? photo.bytes,
        accountName: name,
      );
      if (live != null) {
        hints = hints.merge(
          KycHints(
            face: live.result.oval ? true : null,
            live: live.result.toJson(),
            engine: hints.engine,
          ),
        );
      }
      await repo.saveChecks(docId, hints.toJson(), idNumber: hints.idNumber);
      // When every check passes, the server turns on cash orders now.
      if (mounted) ref.invalidate(myCodEligibleProvider);
    } on Object {
      // Hints are optional.
    }
  }

  Future<void> _upload(KycDocType type) async {
    final messenger = ScaffoldMessenger.of(context);
    final agreed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Identity verification'),
        content: const Text(kycConsentText),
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
    if (agreed != true || !mounted) return;
    final selfie = type == KycDocType.selfie;
    if (selfie) {
      final done = await Navigator.of(context).push<LiveSelfieOutcome>(
        MaterialPageRoute(builder: (_) => widget.liveSelfie),
      );
      if (done == null || !mounted) return;
      if (done case LiveSelfieDone(selfie: final live)) {
        return _send(messenger, type, live.photo, live: live);
      }
    }
    var source = selfie ? PhotoSource.camera : PhotoSource.gallery;
    if (!kIsWeb && !selfie) {
      final chosen = await showModalBottomSheet<PhotoSource>(
        context: context,
        builder: (context) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Choose photo source',
                  style: bText(16, weight: FontWeight.w800),
                ),
                const SizedBox(height: BSpace.md),
                ListTile(
                  leading: const IconTile(FA.camera, size: 38, iconSize: 15),
                  title: const Text('Take a photo'),
                  subtitle: const Text('Use your camera in good light'),
                  onTap: () => Navigator.pop(context, PhotoSource.camera),
                ),
                const SizedBox(height: BSpace.xs),
                ListTile(
                  leading: const IconTile(FA.images, size: 38, iconSize: 15),
                  title: const Text('Choose from gallery'),
                  subtitle: const Text('Select a clear photo from your device'),
                  onTap: () => Navigator.pop(context, PhotoSource.gallery),
                ),
              ],
            ),
          ),
        ),
      );
      if (chosen == null) return;
      source = chosen;
    }
    if (!kIsWeb) await PhotoPickMarker.set(PhotoPickMarker.kyc(type.wire));
    final WebpPhoto? photo;
    try {
      photo = await pickWebp(
        selfie ? PhotoUse.selfie : PhotoUse.document,
        source: source,
      );
    } on Object {
      if (!kIsWeb) await PhotoPickMarker.clear();
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not open the camera or photos.')),
      );
      return;
    }
    if (!kIsWeb) await PhotoPickMarker.clear();
    if (photo == null) return;
    await _send(messenger, type, photo);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(myKycProvider, (prev, next) {
      final before = prev?.value;
      final now = next.value;
      if (before == null || now == null) return;
      for (final d in now) {
        final was = before.where((b) => b.type == d.type).firstOrNull;
        if (was?.status != KycStatus.submitted || d.status == was?.status) {
          continue;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              d.status == KycStatus.approved
                  ? '${d.type.text} approved.'
                  : '${d.type.text}: please send a new copy.',
            ),
          ),
        );
      }
    });
    final role = ref.watch(authSessionProvider).value?.role;
    final docs = ref.watch(myKycProvider);
    final needed = role == null
        ? const <KycDocType>[]
        : KycDocType.requiredFor(role);
    return Scaffold(
      appBar: AppBar(
        title: const Text('My documents'),
        actions: const [
          HeaderStatus(),
          SizedBox(width: BSpace.md),
        ],
      ),
      body: docs.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(
          message: e is AppFailure ? e.message : 'Could not load documents.',
          onRetry: () async => ref.invalidate(myKycProvider),
        ),
        data: (sent) {
          final approvedCount = needed
              .where(
                (t) =>
                    sent.where((d) => d.type == t).firstOrNull?.status ==
                    KycStatus.approved,
              )
              .length;
          // Sent = waiting for review or approved (Dec 23: "0/4" next to
          // four "Waiting for review" lines read as nothing sent).
          final sentCount = needed.where((t) {
            final st = sent.where((d) => d.type == t).firstOrNull?.status;
            return st == KycStatus.submitted || st == KycStatus.approved;
          }).length;
          return RefreshIndicator(
            onRefresh: () async {
              ref
                ..invalidate(myKycProvider)
                ..invalidate(myCodEligibleProvider);
            },
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(BSpace.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _StatusSummaryCard(
                    role: role,
                    approvedCount: approvedCount,
                    totalCount: needed.length,
                    showSelfieNote: needed.contains(KycDocType.selfie),
                  ),
                  const SizedBox(height: BSpace.md),
                  Eyebrow(
                    needed.isEmpty
                        ? 'Documents'
                        : 'Required documents ($sentCount of '
                              '${needed.length} sent, $approvedCount approved)',
                  ),
                  const SizedBox(height: BSpace.sm),
                  for (final type in needed)
                    _DocTile(
                      type: type,
                      latest: sent.where((d) => d.type == type).firstOrNull,
                      onUpload: () => _upload(type),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _StatusSummaryCard extends ConsumerWidget {
  const _StatusSummaryCard({
    required this.role,
    required this.approvedCount,
    required this.totalCount,
    required this.showSelfieNote,
  });

  final AppRole? role;
  final int approvedCount;
  final int totalCount;
  final bool showSelfieNote;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isCustomer = role == AppRole.customer;
    final codAsync = isCustomer ? ref.watch(myCodEligibleProvider) : null;
    final codEligible = codAsync?.value ?? false;
    final codLimits = isCustomer ? ref.watch(myCodLimitsProvider).value : null;
    final allDone =
        (totalCount > 0 && approvedCount == totalCount) || codEligible;
    return BCard(
      padding: const EdgeInsets.all(14),
      color: allDone ? const Color(0xFFF0FDF4) : Colors.white,
      border: allDone ? const Color(0xFFBBF7D0) : BColors.s200,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconTile(
            allDone ? FA.shieldHalved : FA.solidIdCard,
            color: allDone ? BColors.okText : BColors.green,
            background: allDone ? BColors.okBg : BColors.mint,
            size: 40,
            iconSize: 16,
            radius: 12,
          ),
          const SizedBox(width: BSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (isCustomer && codAsync != null) ...[
                  codAsync.when(
                    loading: () => Text(
                      'Checking COD eligibility…',
                      style: bText(14, weight: FontWeight.w800),
                    ),
                    error: (_, _) => Text(
                      'Could not confirm COD eligibility. Try again later.',
                      style: bText(
                        13,
                        weight: FontWeight.w700,
                        color: BColors.orangeText,
                      ),
                    ),
                    data: (eligible) => Row(
                      children: [
                        Expanded(
                          child: Text(
                            eligible
                                ? 'Cash on delivery enabled'
                                : 'COD not yet enabled',
                            style: bText(
                              14,
                              weight: FontWeight.w800,
                              color: eligible ? BColors.okText : BColors.s900,
                            ),
                          ),
                        ),
                        Tag(
                          eligible ? 'Verified' : 'Pending',
                          background: eligible ? BColors.okBg : BColors.cream,
                          foreground: eligible
                              ? BColors.okText
                              : BColors.orangeText,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                ] else ...[
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          allDone
                              ? 'All documents approved'
                              : 'Partner verification',
                          style: bText(
                            14,
                            weight: FontWeight.w800,
                            color: allDone ? BColors.okText : BColors.s900,
                          ),
                        ),
                      ),
                      if (totalCount > 0)
                        Tag(
                          '$approvedCount/$totalCount approved',
                          background: allDone ? BColors.okBg : BColors.mint,
                          foreground: allDone
                              ? BColors.okText
                              : BColors.greenDark,
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                ],
                Text(
                  isCustomer
                      ? 'Verify your identity to enable cash on delivery. '
                            'You can browse before approval.'
                      : 'Send a clear photo of each document. Your ID and selfie are '
                            'checked once and count for all your roles.',
                  style: bText(12, color: BColors.s600, height: 1.45),
                ),
                if (codLimits case final l?) ...[
                  const SizedBox(height: 6),
                  Text(
                    l.text,
                    key: const Key('cod-limits'),
                    style: bText(
                      12,
                      weight: FontWeight.w700,
                      color: BColors.orangeText,
                      height: 1.4,
                    ),
                  ),
                ],
                if (showSelfieNote && !allDone) ...[
                  const SizedBox(height: 6),
                  Text(
                    isCustomer
                        ? 'The selfie is a short live check. You do not hold '
                              'your ID.'
                        : 'The selfie is a short live check. You do not hold '
                              'your ID. Riders also get a short video call or '
                              'meeting with our staff.',
                    style: bText(11, color: BColors.s500, height: 1.4),
                  ),
                ],
              ],
            ),
          ),
        ],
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
    final (icon, fg, bg, text) = switch (status) {
      KycStatus.approved => (
        FA.circleCheck,
        BColors.okText,
        BColors.okBg,
        'Approved',
      ),
      KycStatus.submitted => (
        FA.clock,
        BColors.orangeText,
        BColors.cream,
        'Waiting for review',
      ),
      KycStatus.rejected => (
        FA.circleExclamation,
        BColors.danger,
        const Color(0xFFFEE4E2),
        latest?.reviewNote ?? 'Please send a new photo',
      ),
      null => (FA.fileArrowUp, BColors.s500, BColors.s100, 'Not sent yet'),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: BSpace.sm),
      child: BCard(
        padding: const EdgeInsets.all(14),
        border: status == KycStatus.rejected
            ? const Color(0xFFFECACA)
            : BColors.s100,
        child: Row(
          children: [
            IconTile(icon, color: fg, background: bg, size: 40, iconSize: 16),
            const SizedBox(width: BSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(type.text, style: bText(14, weight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  if (status == KycStatus.rejected)
                    Text(
                      text,
                      style: bText(
                        12,
                        weight: FontWeight.w600,
                        color: BColors.danger,
                      ),
                    )
                  else
                    Tag(text, background: bg, foreground: fg, size: 10),
                ],
              ),
            ),
            if (status != KycStatus.approved) ...[
              const SizedBox(width: BSpace.sm),
              ActionButton(
                label: status == null ? 'Upload' : 'Replace',
                expand: false,
                variant: status == null
                    ? ActionButtonVariant.primary
                    : ActionButtonVariant.outline,
                onPressed: onUpload,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
