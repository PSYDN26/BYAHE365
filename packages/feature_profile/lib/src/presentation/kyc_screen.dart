import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_profile/src/data/profile_providers.dart';
import 'package:feature_profile/src/domain/models.dart';
import 'package:feature_profile/src/domain/repositories.dart';
import 'package:feature_profile/src/id_camera/id_camera_screen.dart';
import 'package:feature_profile/src/kyc_checks/kyc_analyzer.dart';
import 'package:feature_profile/src/kyc_checks/kyc_hints.dart';
import 'package:feature_profile/src/live_selfie/live_selfie_screen.dart';
import 'package:feature_profile/src/live_selfie/live_steps.dart';
import 'package:feature_profile/src/media/webp_photo.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Consent shown before each upload (version [kycNoticeVersion]).
const kycConsentText =
    'Your ID and live selfie will be stored privately for authorized '
    'identity reviewers. They turn on cash on delivery or partner '
    'registration. Our own system compares the face on your ID with your '
    'face in the live selfie and gives a score. It also checks that you move '
    'and that the light of your screen shows on your face and in your eyes. '
    'We keep the score, but no description of your face, and we do not look '
    'for you among other people. Your phone checks that the photo is clear '
    'and reads the ID text to compare the name, age and expiry with your '
    'account. The ID text stays on your phone: we keep only the results and '
    'a protected code of the ID number to stop duplicate accounts. On a '
    'phone, Google or Apple also tells us if this is a real phone with the '
    'real Byahe365 app. If the checks pass, you can go on at once. If the '
    'faces do not match, or a photo is not clear, the system asks you to try '
    'again, and after some tries a person checks. In all other cases a '
    'person decides too. Contact support to ask for a person, for another '
    'way to verify, or for privacy requests.';

/// A picture that Android kept for us after it closed the app mid-upload.
typedef LostKycPhoto = ({KycDocType type, WebpPhoto photo});

/// Partner documents: what is needed, what was sent, what was approved.
class KycScreen extends ConsumerStatefulWidget {
  const KycScreen({
    super.key,
    this.recoverLost = recoverLostKycPhoto,
    this.analyze = analyzeKycPhoto,
    this.liveSelfie = const LiveSelfieScreen(),
    this.idCamera,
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

  /// The ID camera (tests fake it).
  final Widget? idCamera;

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

  /// Photo checks still running. The face check waits for them, because the
  /// server also looks at their results.
  int _photoChecks = 0;
  bool _faceRunning = false;
  bool _faceFailed = false;

  /// Photos that did not arrive, with the way to send the same one again. A
  /// live selfie or ID photo is not taken twice for a bad connection.
  final Map<KycDocType, Future<void> Function()> _unsent = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _recover();
      // Both papers were sent, but the app closed before the check.
      await _faceCheck();
    });
    _poll = Timer.periodic(const Duration(seconds: 30), (_) {
      final docs = ref.read(myKycProvider).value;
      if (!mounted || docs == null) return;
      if (docs.any((d) => d.status == KycStatus.submitted)) {
        _reload();
      }
    });
  }

  void _reload() => ref
    ..invalidate(myKycProvider)
    ..invalidate(myIdentityProvider)
    ..invalidate(myCodEligibleProvider);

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
    Uint8List? read,
    bool askStaff = false,
  }) async {
    final repo = ref.read(kycRepositoryProvider);
    try {
      final docId = await repo.submit(
        type,
        photo.bytes,
        mimeType: photo.mimeType,
      );
      _faceFailed = false;
      if (mounted) setState(() => _unsent.remove(type));
      _reload();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            type.isIdentity
                ? '${type.text} sent.'
                : '${type.text} sent for review.',
          ),
        ),
      );
      unawaited(
        _check(
          repo,
          docId,
          type,
          read ?? live?.first ?? photo.bytes,
          live?.result ?? (askStaff ? const LiveResult(staff: true) : null),
        ),
      );
    } on AppFailure catch (f) {
      if (mounted) {
        setState(
          () => _unsent[type] = () => _send(
            messenger,
            type,
            photo,
            live: live,
            read: read,
            askStaff: askStaff,
          ),
        );
      }
      messenger.showSnackBar(SnackBar(content: Text(f.message)));
    }
  }

  /// Free checks after the upload, as hints for the reviewer. Best effort:
  /// a failure here never blocks the upload.
  Future<void> _check(
    KycRepository repo,
    String docId,
    KycDocType type,
    Uint8List picture,
    LiveResult? live,
  ) async {
    _photoChecks++;
    try {
      String? name;
      try {
        name = (await ref.read(myProfileProvider.future)).displayName;
      } on Object {
        name = null;
      }
      var hints = await widget.analyze(
        type,
        picture,
        accountName: name,
      );
      if (live != null) {
        hints = hints.merge(
          KycHints(
            face: live.oval ? true : null,
            live: live.toJson(),
            engine: hints.engine,
          ),
        );
      }
      await repo.saveChecks(docId, hints.toJson(), idNumber: hints.idNumber);
    } on Object {
      // Hints are optional.
    } finally {
      _photoChecks--;
    }
    if (type.isIdentity) await _faceCheck();
  }

  /// Step 1: the server compares the ID with the live selfie, once both are
  /// there. Staff see the papers in any case, so a failure stops nobody.
  Future<void> _faceCheck() async {
    if (!mounted || _faceRunning || _photoChecks > 0) return;
    final repo = ref.read(kycRepositoryProvider);
    _faceRunning = true;
    var failed = false;
    try {
      if (await repo.identity() != IdentityState.checking) return;
      if (!mounted) return;
      ref.invalidate(myIdentityProvider);
      await repo.checkFaces();
    } on Object {
      failed = true;
    } finally {
      _faceRunning = false;
      if (mounted) {
        setState(() => _faceFailed = failed);
        _reload();
      }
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
    if (type.isPhotoId) {
      final done = await Navigator.of(context).push<IdCameraOutcome>(
        MaterialPageRoute(
          builder: (_) =>
              widget.idCamera ??
              IdCameraScreen(allowPassport: type == KycDocType.governmentId),
        ),
      );
      if (done == null || !mounted) return;
      if (done case IdCameraDone(:final id)) {
        return _send(messenger, type, id.photo, read: id.read);
      }
    } else if (!kIsWeb && !selfie) {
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
    await _send(messenger, type, photo, askStaff: selfie);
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
    ref.listen(myIdentityProvider, (prev, next) {
      if ((prev?.value?.done ?? true) || !(next.value?.done ?? false)) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('You are verified.')));
    });
    final session = ref.watch(authSessionProvider).value;
    final role = session?.role;
    final identity = ref.watch(myIdentityProvider).value;
    // An active rider or store may still need to send a paper again.
    final papersOpen =
        (identity?.done ?? false) || session?.status == AccountStatus.active;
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
            onRefresh: () async => _reload(),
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
                  if (needed.isNotEmpty) ...[
                    _StepTitle(
                      number: needed.any((t) => !t.isIdentity) ? 1 : null,
                      text: 'Verify yourself',
                    ),
                    _IdentityCard(
                      state: identity,
                      failed: _faceFailed,
                      partner: role != AppRole.customer,
                      onRetry: _faceCheck,
                    ),
                  ],
                  for (final type in needed.where((t) => t.isIdentity))
                    _DocTile(
                      type: type,
                      latest: sent.where((d) => d.type == type).firstOrNull,
                      verified: identity?.done ?? false,
                      onUpload: () => _upload(type),
                      onSendAgain: _unsent[type],
                    ),
                  if (needed.any((t) => !t.isIdentity)) ...[
                    const SizedBox(height: BSpace.sm),
                    const _StepTitle(number: 2, text: 'Send your other papers'),
                    Padding(
                      padding: const EdgeInsets.only(bottom: BSpace.sm),
                      child: Text(
                        papersOpen
                            ? 'Our staff check these papers.'
                            : 'These open when step 1 is done. Our staff check '
                                  'them.',
                        style: bText(12, color: BColors.s600, height: 1.45),
                      ),
                    ),
                  ],
                  for (final type in needed.where((t) => !t.isIdentity))
                    _DocTile(
                      type: type,
                      latest: sent.where((d) => d.type == type).firstOrNull,
                      locked: !papersOpen,
                      onUpload: () => _upload(type),
                      onSendAgain: _unsent[type],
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

class _StepTitle extends StatelessWidget {
  const _StepTitle({required this.number, required this.text});

  final int? number;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: BSpace.sm),
    child: Text(
      number == null ? text : 'Step $number: $text',
      style: bText(15, weight: FontWeight.w800),
    ),
  );
}

/// What happens with the ID and selfie, in one line.
class _IdentityCard extends StatelessWidget {
  const _IdentityCard({
    required this.state,
    required this.failed,
    required this.partner,
    required this.onRetry,
  });

  final IdentityState? state;

  /// The face check could not run just now.
  final bool failed;
  final bool partner;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final s = state;
    if (s == null) return const SizedBox.shrink();
    final (icon, color, background, text) = switch (s) {
      IdentityState.todo => (
        FA.solidIdCard,
        BColors.green,
        BColors.mint,
        'Send a photo of your ID, then take a live selfie. The system '
            'compares the two faces.',
      ),
      IdentityState.checking when failed => (
        FA.clock,
        BColors.orangeText,
        BColors.cream,
        'We could not run the face check now. Our staff will check your '
            'papers, or you can try again.',
      ),
      IdentityState.checking => (
        FA.clock,
        BColors.green,
        BColors.mint,
        'Checking your ID and selfie. This takes a few seconds…',
      ),
      IdentityState.staff => (
        FA.clock,
        BColors.orangeText,
        BColors.cream,
        'Our staff are checking your ID and selfie. You see the result here.',
      ),
      IdentityState.passed || IdentityState.approved => (
        FA.circleCheck,
        BColors.okText,
        BColors.okBg,
        partner ? 'You are verified. Go on with step 2.' : 'You are verified.',
      ),
    };
    return Padding(
      key: Key('identity-${s.name}'),
      padding: const EdgeInsets.only(bottom: BSpace.sm),
      child: BCard(
        padding: const EdgeInsets.all(14),
        color: background,
        border: background,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (s == IdentityState.checking && !failed)
                  const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  FaIcon(icon, size: 16, color: color),
                const SizedBox(width: BSpace.md),
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      text,
                      style: bText(
                        13,
                        weight: FontWeight.w700,
                        color: color,
                        height: 1.4,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (s == IdentityState.checking && failed) ...[
              const SizedBox(height: BSpace.sm),
              ActionButton(
                key: const Key('face-retry'),
                label: 'Try again',
                variant: ActionButtonVariant.outline,
                onPressed: onRetry,
              ),
            ],
          ],
        ),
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
                      ? 'Verify yourself once to order with cash on delivery. '
                            'You can browse before that.'
                      : 'First verify yourself, then send your other papers. '
                            'Your ID and selfie are checked once and count '
                            'for all your roles.',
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
    this.onSendAgain,
    this.verified = false,
    this.locked = false,
  });

  final KycDocType type;
  final KycDocument? latest;

  /// Step 1 is done, also when staff did not look yet.
  final bool verified;

  /// Step 1 is not done, so the server refuses this paper.
  final bool locked;
  final Future<void> Function() onUpload;

  /// The last photo did not arrive: sends the same photo again.
  final Future<void> Function()? onSendAgain;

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
      KycStatus.submitted when verified => (
        FA.circleCheck,
        BColors.okText,
        BColors.okBg,
        'Checked',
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
      null when locked => (
        FA.lock,
        BColors.s500,
        BColors.s100,
        'Opens after step 1',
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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                IconTile(
                  icon,
                  color: fg,
                  background: bg,
                  size: 40,
                  iconSize: 16,
                ),
                const SizedBox(width: BSpace.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        type.text,
                        style: bText(14, weight: FontWeight.w800),
                      ),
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
                if (status != KycStatus.approved && !verified && !locked) ...[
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
            if (onSendAgain != null && !locked && !verified) ...[
              const SizedBox(height: BSpace.md),
              Semantics(
                liveRegion: true,
                child: Text(
                  'Your photo did not arrive. We kept it on this page, so you '
                  'do not need to take it again.',
                  key: Key('unsent-${type.wire}'),
                  style: bText(
                    12,
                    weight: FontWeight.w700,
                    color: BColors.danger,
                    height: 1.4,
                  ),
                ),
              ),
              const SizedBox(height: BSpace.sm),
              ActionButton(
                key: Key('send-again-${type.wire}'),
                label: 'Send the same photo again',
                onPressed: onSendAgain,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
