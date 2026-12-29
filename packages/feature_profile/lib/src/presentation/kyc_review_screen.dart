import 'dart:async';
import 'dart:typed_data';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_profile/src/domain/models.dart';
import 'package:feature_profile/src/kyc_checks/kyc_hints.dart';
import 'package:feature_profile/src/presentation/kyc_hints_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

final _queue = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final data = await ref
      .watch(supabaseClientProvider)
      .schema('core')
      .rpc<List<dynamic>>('kyc_review_queue');
  return data.cast<Map<String, dynamic>>();
});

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
      subtitle: 'Verify submitted IDs and selfies with MFA (AAL2)',
      trailing: OutlinedButton.icon(
        onPressed: () => ref.invalidate(_queue),
        icon: const FaIcon(FA.arrowsRotate, size: 13),
        label: const Text('Refresh'),
      ),
      child: ref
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
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: BSpace.sm),
                    itemBuilder: (context, index) {
                      final item = cases[index];
                      final roleWire = item['role'] as String;
                      final roleLabel =
                          AppRole.fromWire(roleWire)?.label ?? roleWire;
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
                                  Row(
                                    children: [
                                      Text(
                                        item['public_id'] as String,
                                        style: context.bText(
                                          14,
                                          weight: FontWeight.w800,
                                        ),
                                      ),
                                      const SizedBox(width: BSpace.sm),
                                      Tag(roleLabel, size: 10),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '$docs document${docs == 1 ? '' : 's'} submitted',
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
          ),
    );
  }
}

class _CaseDialog extends ConsumerStatefulWidget {
  const _CaseDialog({required this.item});

  final Map<String, dynamic> item;

  @override
  ConsumerState<_CaseDialog> createState() => _CaseDialogState();
}

class _CaseDialogState extends ConsumerState<_CaseDialog> {
  final _reason = TextEditingController();
  late final List<Map<String, dynamic>> _docs;
  late final Future<List<Uint8List>> _photos;
  bool _documentChecked = false;
  bool _faceChecked = false;
  bool _liveChecked = false;
  bool _busy = false;

  bool get _merchant => widget.item['role'] == 'merchant';

  /// Face and live checks only when a new ID or selfie is in the case (an
  /// ID approved for another role of the same number is not shown again).
  bool get _skipFace =>
      _merchant ||
      !_docs.any((d) => d['type'] == 'government_id' || d['type'] == 'selfie');

  @override
  void initState() {
    super.initState();
    _docs = (widget.item['documents'] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    final storage = ref.read(supabaseClientProvider).storage.from('kyc');
    _photos = Future.wait(
      _docs.map((d) => storage.download(d['path'] as String)),
    );
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  /// Reviewer typed the ID number from the photo: the server hashes it and
  /// lists other accounts with the same number.
  Future<Map<String, dynamic>> _checkNumber(String docId, String number) async {
    try {
      final r = await ref
          .read(supabaseClientProvider)
          .schema('core')
          .rpc<Map<String, dynamic>>(
            'kyc_check_id_number',
            params: {'p_doc': docId, 'p_id_number': number},
          );
      return r;
    } on PostgrestException catch (e) {
      throw RejectedFailure(
        e.message == 'bad_id_number'
            ? 'Type 6 to 20 letters or digits, with at least 4 digits.'
            : 'Could not check this number.',
      );
    }
  }

  Future<void> _review(bool approve) async {
    setState(() => _busy = true);
    try {
      await ref
          .read(supabaseClientProvider)
          .schema('core')
          .rpc<void>(
            'review_kyc_case',
            params: {
              'p_user': widget.item['user_id'],
              'p_role': widget.item['role'],
              'p_documents': _docs.map((d) => d['id'] as String).toList(),
              'p_approve': approve,
              'p_document_checked': _documentChecked,
              'p_face_checked': !_skipFace && _faceChecked,
              'p_live_checked': !_skipFace && _liveChecked,
              'p_note': _reason.text.trim(),
            },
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

  @override
  Widget build(BuildContext context) {
    final roleWire = widget.item['role'] as String;
    final roleLabel = AppRole.fromWire(roleWire)?.label ?? roleWire;
    return FutureBuilder<List<Uint8List>>(
      future: _photos,
      builder: (context, snap) {
        final photos = snap.data;
        final ready = photos != null && photos.length == _docs.length;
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
                      roleLabel,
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
                  if (!snap.hasError && !ready)
                    LinearProgressIndicator(color: context.colors.green),
                  if (photos != null)
                    for (var i = 0; i < photos.length; i++) ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: BSpace.md),
                        child: BCard(
                          padding: const EdgeInsets.all(12),
                          border: context.colors.s200,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Eyebrow(
                                KycDocType.fromWire(_docs[i]['type'])?.text ??
                                    'Document',
                              ),
                              const SizedBox(height: BSpace.sm),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: Image.memory(
                                  photos[i],
                                  fit: BoxFit.contain,
                                ),
                              ),
                              const SizedBox(height: BSpace.sm),
                              KycHintsView(
                                checks:
                                    _docs[i]['checks'] as Map<String, dynamic>?,
                                onCheckNumber:
                                    KycDocType.fromWire(
                                          _docs[i]['type'],
                                        )?.isPhotoId ??
                                        false
                                    ? (n) => _checkNumber(
                                        _docs[i]['id'] as String,
                                        n,
                                      )
                                    : null,
                              ),
                            ],
                          ),
                        ),
                      ),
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
                  if (!_skipFace) ...[
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _faceChecked,
                      title: const Text('I manually compared ID and selfie'),
                      onChanged: ready && !_busy
                          ? (v) => setState(() => _faceChecked = v ?? false)
                          : null,
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _liveChecked,
                      title: const Text(
                        'I independently confirmed the live applicant',
                      ),
                      subtitle: const Text(
                        'In-person or live video review, not just a photo.',
                      ),
                      onChanged: ready && !_busy
                          ? (v) => setState(() => _liveChecked = v ?? false)
                          : null,
                    ),
                  ],
                  const SizedBox(height: BSpace.sm),
                  TextField(
                    controller: _reason,
                    maxLength: 300,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Reason for requesting resubmission',
                    ),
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
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: context.colors.danger,
              ),
              onPressed: !_busy && ready && _reason.text.trim().isNotEmpty
                  ? () => unawaited(_review(false))
                  : null,
              child: const Text('Request resubmission'),
            ),
            FilledButton(
              onPressed:
                  !_busy &&
                      ready &&
                      _documentChecked &&
                      (_skipFace || (_faceChecked && _liveChecked))
                  ? () => unawaited(_review(true))
                  : null,
              child: const Text('Approve'),
            ),
          ],
        );
      },
    );
  }
}
