import 'dart:async';
import 'dart:typed_data';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_profile/src/domain/models.dart';
import 'package:feature_profile/src/kyc_checks/kyc_hints.dart';
import 'package:feature_profile/src/presentation/face_check_card.dart';
import 'package:feature_profile/src/presentation/kyc_auto_card.dart';
import 'package:feature_profile/src/presentation/kyc_hints_view.dart';
import 'package:feature_profile/src/presentation/number_history.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show PostgrestException, SupabaseClient;

/// Why staff send a paper back. It decides who checks the next ID or selfie
/// (B365-083). Same names as `kyc_private.send_backs.code`. The person sees
/// only the feedback text, never the code.
enum SendBackReason {
  photo(
    'photo',
    'Photo problem',
    'The photo is not clear. Please take it again in good light, with the '
        'whole card in the picture.',
  ),
  wrongPaper(
    'wrong_paper',
    'Wrong or expired',
    'This is not the right paper, or it is expired. Please send a valid one.',
  ),
  suspicious(
    'suspicious',
    'Suspicious',
    'We could not accept this. Please send it again. Our staff will check it.',
  );

  const SendBackReason(this.wire, this.label, this.feedback);
  final String wire;
  final String label;

  final String feedback;

  /// Filled in for staff, who can change it.
  String feedbackFor(KycDocType? type) =>
      this == photo && type == KycDocType.selfie
      ? 'We can not see your face well. Please take the live selfie again in '
            'good light, without a cap, mask or glasses.'
      : feedback;
}

/// What the reviewer page needs from the server (tests fake it).
class KycReviewRepository {
  const KycReviewRepository(this._db);

  final SupabaseClient _db;

  /// One entry per person: `roles`, the new `documents`, and `compare` (the
  /// approved ID or selfie to hold next to the new one).
  Future<List<Map<String, dynamic>>> queue() async {
    final data = await _db
        .schema('core')
        .rpc<List<dynamic>>('kyc_review_queue');
    return data.cast<Map<String, dynamic>>();
  }

  Future<Uint8List> photo(String path) =>
      _db.storage.from('kyc').download(path);

  /// A link that works for one minute, for the full-screen photo.
  Future<String> photoUrl(String path) =>
      _db.storage.from('kyc').createSignedUrl(path, 60);

  /// [sendBack] = document id to feedback, [reasons] = document id to the
  /// reason from the list. All other [documents] are approved.
  Future<void> review({
    required String userId,
    required List<String> documents,
    required Map<String, String> sendBack,
    required Map<String, SendBackReason> reasons,
    required bool documentChecked,
    required bool faceChecked,
    required bool liveChecked,
  }) => _db
      .schema('core')
      .rpc<void>(
        'review_kyc_person',
        params: {
          'p_user': userId,
          'p_documents': documents,
          'p_send_back': sendBack,
          'p_document_checked': documentChecked,
          'p_face_checked': faceChecked,
          'p_live_checked': liveChecked,
          'p_codes': {for (final e in reasons.entries) e.key: e.value.wire},
        },
      );

  /// The automatic check of the ID and selfie (B365-081, B365-082).
  Future<KycAutoSettings> autoSettings() async {
    final r = await _db
        .schema('core')
        .from('kyc_auto_settings')
        .select(
          'enabled, max_order_centavos, max_open_orders, hold_repeat_numbers, '
          'face_pass, face_reject, max_face_tries, need_eyes, '
          'need_phone',
        )
        .single();
    return KycAutoSettings(
      enabled: r['enabled'] as bool,
      maxOrder: Money((r['max_order_centavos'] as num).toInt()),
      maxOpenOrders: (r['max_open_orders'] as num).toInt(),
      holdRepeatNumbers: r['hold_repeat_numbers'] as bool,
      facePass: (r['face_pass'] as num).toDouble(),
      faceReject: (r['face_reject'] as num).toDouble(),
      maxFaceTries: (r['max_face_tries'] as num).toInt(),
      needEyes: r['need_eyes'] as bool,
      needPhone: r['need_phone'] as bool,
    );
  }

  /// Executives and up (the server checks).
  Future<void> saveAutoSettings(KycAutoSettings s) => _db
      .schema('core')
      .rpc<void>(
        'admin_save_kyc_auto',
        params: {
          'p_enabled': s.enabled,
          'p_max_order_centavos': s.maxOrder.centavos,
          'p_max_open_orders': s.maxOpenOrders,
          'p_hold_repeat_numbers': s.holdRepeatNumbers,
          'p_face_pass': s.facePass,
          'p_face_reject': s.faceReject,
          'p_max_face_tries': s.maxFaceTries,
          'p_need_eyes': s.needEyes,
          'p_need_phone': s.needPhone,
        },
      );

  /// The server hashes the number and lists other accounts that use it.
  Future<Map<String, dynamic>> checkNumber(String docId, String number) async {
    try {
      return await _db
          .schema('core')
          .rpc<Map<String, dynamic>>(
            'kyc_check_id_number',
            params: {'p_doc': docId, 'p_id_number': number},
          );
    } on PostgrestException catch (e) {
      throw RejectedFailure(
        e.message == 'bad_id_number'
            ? 'Type 6 to 20 letters or digits, with at least 4 digits.'
            : 'Could not check this number.',
      );
    }
  }
}

final kycReviewRepositoryProvider = Provider<KycReviewRepository>(
  (ref) => KycReviewRepository(ref.watch(supabaseClientProvider)),
);

final _queue = FutureProvider<List<Map<String, dynamic>>>(
  (ref) => ref.watch(kycReviewRepositoryProvider).queue(),
);

List<String> _roleLabels(Map<String, dynamic> item) => [
  for (final r in item['roles'] as List<dynamic>)
    AppRole.fromWire(r as String)?.label ?? r,
];

/// Restricted reviewer portal; PostgreSQL checks active role and AAL2 again.
/// New submissions appear by themselves (checked every 20 s).
class KycReviewScreen extends ConsumerStatefulWidget {
  const KycReviewScreen({super.key});

  @override
  ConsumerState<KycReviewScreen> createState() => _KycReviewScreenState();
}

class _KycReviewScreenState extends ConsumerState<KycReviewScreen> {
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _poll = Timer.periodic(const Duration(seconds: 20), (_) {
      // Keep the list as it is while a case is open or a load is running.
      if (mounted && !ref.read(_queue).isLoading) ref.invalidate(_queue);
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return WebPage(
      title: 'Identity reviews',
      subtitle: 'One review per person. Send back only the bad papers.',
      trailing: OutlinedButton.icon(
        onPressed: () => ref.invalidate(_queue),
        icon: const FaIcon(FA.arrowsRotate, size: 13),
        label: const Text('Refresh'),
      ),
      child: Column(
        children: [
          const KycAutoCard(),
          Expanded(child: _list()),
        ],
      ),
    );
  }

  Widget _list() => ref
      .watch(_queue)
      .when(
        loading: () => const LoadingView(),
        error: (_, _) => const EmptyView(
          icon: Icons.verified_user_rounded,
          title: 'An active KYC reviewer with MFA is required.',
        ),
        data: (cases) => cases.isEmpty
            ? const EmptyView(
                icon: Icons.verified_user_rounded,
                title: 'No complete submissions to review.',
              )
            : ListView.separated(
                padding: const EdgeInsets.all(BSpace.lg),
                itemCount: cases.length,
                separatorBuilder: (_, _) => const SizedBox(height: BSpace.sm),
                itemBuilder: (context, index) {
                  final item = cases[index];
                  final docs = (item['documents'] as List<dynamic>).length;
                  return BCard(
                    padding: const EdgeInsets.all(14),
                    onTap: () async {
                      await showDialog<void>(
                        context: context,
                        builder: (_) => _CaseDialog(item: item),
                      );
                      ref.invalidate(_queue);
                    },
                    child: Row(
                      children: [
                        const IconTile(
                          FA.solidIdCard,
                          size: 40,
                          iconSize: 16,
                        ),
                        const SizedBox(width: BSpace.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: BSpace.sm,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    item['public_id'] as String,
                                    style: context.bText(
                                      14,
                                      weight: FontWeight.w800,
                                    ),
                                  ),
                                  for (final label in _roleLabels(item))
                                    Tag(label, size: 10),
                                  if (item['auto_passed'] == true)
                                    Tag(
                                      'Cash orders on, with limit',
                                      background: context.colors.okBg,
                                      foreground: context.colors.okText,
                                      size: 10,
                                    )
                                  else if ((item['face'] as Map?)?['score']
                                      case final num score)
                                    Tag(
                                      'Face score ${score.toStringAsFixed(2)}',
                                      background: context.colors.cream,
                                      foreground: context.colors.orangeText,
                                      size: 10,
                                    ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '$docs new document${docs == 1 ? '' : 's'} to check',
                                style: context.bText(
                                  12,
                                  color: context.colors.s500,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Tag(
                          'Review',
                          background: context.colors.cream,
                          foreground: context.colors.orangeText,
                        ),
                        const SizedBox(width: BSpace.sm),
                        FaIcon(
                          FA.chevronRight,
                          size: 12,
                          color: context.colors.s400,
                        ),
                      ],
                    ),
                  );
                },
              ),
      );
}

class _CaseDialog extends ConsumerStatefulWidget {
  const _CaseDialog({required this.item});

  final Map<String, dynamic> item;

  @override
  ConsumerState<_CaseDialog> createState() => _CaseDialogState();
}

class _CaseDialogState extends ConsumerState<_CaseDialog> {
  late final List<Map<String, dynamic>> _docs;
  late final Map<String, dynamic>? _compare;
  late final Future<List<Uint8List>> _photos;

  /// Papers to send back, each with its reason.
  final Map<String, TextEditingController> _back = {};
  final Map<String, SendBackReason> _why = {};
  bool _documentChecked = false;
  bool _faceChecked = false;
  bool _liveChecked = false;
  bool _busy = false;

  Iterable<Map<String, dynamic>> get _approving =>
      _docs.where((d) => !_back.containsKey(d['id']));

  /// Compare the face when this review leaves both the ID and the selfie
  /// approved, and at least one of them is new (the server checks this too).
  bool get _needsFace {
    const both = {'government_id', 'selfie'};
    final fresh = _approving.map((d) => d['type']).where(both.contains).toSet();
    return fresh.isNotEmpty && {...fresh, ?_compare?['type']}.length == 2;
  }

  /// Riders always need a video call or meeting; others only when the live
  /// steps of the new selfie are not complete. The server decides the same.
  bool get _needsLive {
    final live = widget.item['live'] as Map<String, dynamic>?;
    final selfieBack = _docs.any(
      (d) => d['type'] == 'selfie' && _back.containsKey(d['id']),
    );
    if (live == null || selfieBack || _approving.isEmpty) return false;
    return live['rider'] == true || (_needsFace && live['doubtful'] == true);
  }

  bool get _complete =>
      _back.values.every((c) => c.text.trim().isNotEmpty) &&
      _back.keys.every(_why.containsKey) &&
      (_approving.isEmpty ||
          (_documentChecked &&
              (!_needsFace || _faceChecked) &&
              (!_needsLive || _liveChecked)));

  @override
  void initState() {
    super.initState();
    _docs = (widget.item['documents'] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    _compare = widget.item['compare'] as Map<String, dynamic>?;
    final repo = ref.read(kycReviewRepositoryProvider);
    _photos = Future.wait([
      for (final d in [..._docs, ?_compare]) repo.photo(d['path'] as String),
    ]);
  }

  @override
  void dispose() {
    for (final c in _back.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _toggleBack(String id) => setState(() {
    final had = _back.remove(id);
    _why.remove(id);
    if (had == null) {
      _back[id] = TextEditingController();
    } else {
      // The field is still on screen in this frame.
      WidgetsBinding.instance.addPostFrameCallback((_) => had.dispose());
    }
  });

  void _pickReason(String id, KycDocType? type, SendBackReason reason) =>
      setState(() {
        final text = _back[id]!;
        // Keep words that staff typed themselves.
        if (text.text.trim().isEmpty ||
            text.text == _why[id]?.feedbackFor(type)) {
          text.text = reason.feedbackFor(type);
        }
        _why[id] = reason;
      });

  Future<void> _review() async {
    setState(() => _busy = true);
    try {
      await ref
          .read(kycReviewRepositoryProvider)
          .review(
            userId: widget.item['user_id'] as String,
            documents: [for (final d in _docs) d['id'] as String],
            sendBack: {
              for (final e in _back.entries) e.key: e.value.text.trim(),
            },
            reasons: _why,
            documentChecked: _documentChecked,
            faceChecked: _needsFace && _faceChecked,
            liveChecked: _needsLive && _liveChecked,
          );
      if (mounted) Navigator.pop(context);
    } on Object {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Review not saved. Refresh and check the evidence.'),
        ),
      );
    }
  }

  Widget _photoCard(
    Map<String, dynamic> doc,
    Uint8List photo, {
    required bool isNew,
  }) {
    final id = doc['id'] as String;
    final type = KycDocType.fromWire(doc['type']);
    final reason = _back[id];
    return Padding(
      padding: const EdgeInsets.only(bottom: BSpace.md),
      child: BCard(
        padding: const EdgeInsets.all(12),
        border: reason == null
            ? context.colors.s200
            : context.colors.dangerLine,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Eyebrow(type?.text ?? 'Document')),
                if (!isNew)
                  Tag(
                    'Approved before',
                    background: context.colors.okBg,
                    foreground: context.colors.okText,
                    size: 10,
                  ),
              ],
            ),
            const SizedBox(height: BSpace.sm),
            Tooltip(
              message: 'Open and zoom',
              child: InkWell(
                key: Key('zoom-${doc['type']}'),
                onTap: () => showPhotoViewer(
                  context,
                  title: type?.text ?? 'Document',
                  loadUrl: () => ref
                      .read(kycReviewRepositoryProvider)
                      .photoUrl(doc['path'] as String),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.memory(photo, fit: BoxFit.contain),
                ),
              ),
            ),
            if (type == KycDocType.selfie &&
                (doc['checks'] as Map?)?['live'] != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Big: straight. Top right: closer, then head turned. Below: '
                  'the face under each screen color. The bars show which '
                  'color was on.',
                  style: context.bText(11, color: context.colors.s500),
                ),
              ),
            if (isNew) ...[
              const SizedBox(height: BSpace.sm),
              KycHintsView(
                checks: doc['checks'] as Map<String, dynamic>?,
                onCheckNumber: type?.isPhotoId ?? false
                    ? (n) => ref
                          .read(kycReviewRepositoryProvider)
                          .checkNumber(id, n)
                    : null,
              ),
              CheckboxListTile(
                key: Key('send-back-${doc['type']}'),
                contentPadding: EdgeInsets.zero,
                value: reason != null,
                title: const Text('Send this one back'),
                onChanged: _busy ? null : (_) => _toggleBack(id),
              ),
              if (reason != null) ...[
                Wrap(
                  spacing: BSpace.sm,
                  runSpacing: 4,
                  children: [
                    for (final r in SendBackReason.values)
                      if (r != SendBackReason.wrongPaper ||
                          type != KycDocType.selfie)
                        ChoiceChip(
                          key: Key('why-${r.wire}-${doc['type']}'),
                          label: Text(r.label),
                          selected: _why[id] == r,
                          onSelected: _busy
                              ? null
                              : (_) => _pickReason(id, type, r),
                        ),
                  ],
                ),
                if (_why[id] case final why? when type?.isIdentity ?? false)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      why == SendBackReason.suspicious
                          ? 'The next one always comes to staff. The person '
                                'does not see this reason.'
                          : 'The system checks the next one and can pass it. '
                                'After too many tries in a day it comes to '
                                'staff.',
                      style: context.bText(12, color: context.colors.s600),
                    ),
                  ),
                TextField(
                  key: Key('reason-${doc['type']}'),
                  controller: reason,
                  maxLength: 300,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'What is wrong? The applicant sees this',
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Uint8List>>(
      future: _photos,
      builder: (context, snap) {
        final photos = snap.data;
        final ready = photos != null && photos.length >= _docs.length;
        return AlertDialog(
          title: Row(
            children: [
              const IconTile(FA.userShield, size: 36, iconSize: 15),
              const SizedBox(width: BSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Review ${widget.item['public_id']}',
                      style: context.bText(17, weight: FontWeight.w800),
                    ),
                    Text(
                      _roleLabels(widget.item).join(', '),
                      style: context.bText(12, color: context.colors.s500),
                    ),
                  ],
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 680,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  NumberHistoryCard(userId: widget.item['user_id'] as String),
                  const SizedBox(height: BSpace.md),
                  if (snap.hasError)
                    BCard(
                      color: context.colors.dangerSoft,
                      border: context.colors.dangerLine,
                      child: Text(
                        'Evidence could not be loaded. Refresh first.',
                        style: context.bText(
                          13,
                          weight: FontWeight.w600,
                          color: context.colors.danger,
                        ),
                      ),
                    ),
                  if (widget.item['auto_passed'] == true)
                    Padding(
                      padding: const EdgeInsets.only(bottom: BSpace.md),
                      child: Text(
                        'The automatic check passed, so cash orders are '
                        'already on with a limit. It can not tell if the ID '
                        'is real. Approve to remove the limit, or send a '
                        'paper back to stop cash orders.',
                        style: context.bText(13, color: context.colors.s600),
                      ),
                    ),
                  if (widget.item['face'] case final Map<String, dynamic> face)
                    Padding(
                      padding: const EdgeInsets.only(bottom: BSpace.md),
                      child: FaceCheckCard(face: face),
                    ),
                  if (!snap.hasError && !ready)
                    LinearProgressIndicator(color: context.colors.green),
                  if (photos != null) ...[
                    if (_compare case final old?)
                      _photoCard(old, photos.last, isNew: false),
                    for (final (i, doc) in _docs.indexed)
                      _photoCard(doc, photos[i], isNew: true),
                  ],
                  const Eyebrow('Reviewer attestations'),
                  const SizedBox(height: BSpace.xs),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _documentChecked,
                    title: const Text('I checked the required documents'),
                    onChanged: ready && !_busy
                        ? (v) => setState(() => _documentChecked = v ?? false)
                        : null,
                  ),
                  if (_needsFace) ...[
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _faceChecked,
                      title: const Text('I manually compared ID and selfie'),
                      onChanged: ready && !_busy
                          ? (v) => setState(() => _faceChecked = v ?? false)
                          : null,
                    ),
                  ],
                  if (_needsLive)
                    CheckboxListTile(
                      key: const Key('live-checked'),
                      contentPadding: EdgeInsets.zero,
                      value: _liveChecked,
                      title: const Text(
                        'I independently confirmed the live applicant',
                      ),
                      subtitle: Text(
                        (widget.item['live'] as Map?)?['rider'] == true
                            ? 'In person or in a video call. Every rider '
                                  'needs this.'
                            : 'In person or in a video call. The live steps '
                                  'or the color test of this selfie are not '
                                  'complete.',
                      ),
                      onChanged: ready && !_busy
                          ? (v) => setState(() => _liveChecked = v ?? false)
                          : null,
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: _busy ? null : () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: !_busy && ready && _complete
                  ? () => unawaited(_review())
                  : null,
              child: Text(
                _back.isEmpty
                    ? 'Approve'
                    : _approving.isEmpty
                    ? 'Send back'
                    : 'Approve ${_approving.length}, '
                          'send back ${_back.length}',
              ),
            ),
          ],
        );
      },
    );
  }
}
