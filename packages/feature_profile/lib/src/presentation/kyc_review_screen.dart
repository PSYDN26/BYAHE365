import 'dart:async';
import 'dart:typed_data';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_profile/src/domain/models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

final _queue = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final data = await ref
      .watch(supabaseClientProvider)
      .schema('core')
      .rpc<List<dynamic>>('kyc_review_queue');
  return data.cast<Map<String, dynamic>>();
});

/// Restricted reviewer portal; PostgreSQL checks active role and AAL2 again.
class KycReviewScreen extends ConsumerWidget {
  const KycReviewScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Identity reviews'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => ref.invalidate(_queue),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: ref
          .watch(_queue)
          .when(
            loading: () => const LoadingView(),
            error: (_, _) => const Center(
              child: Text('An active KYC reviewer with MFA is required.'),
            ),
            data: (cases) => cases.isEmpty
                ? const Center(
                    child: Text('No complete submissions to review.'),
                  )
                : ListView.builder(
                    itemCount: cases.length,
                    itemBuilder: (context, index) {
                      final item = cases[index];
                      return ListTile(
                        title: Text(item['public_id'] as String),
                        subtitle: Text(item['role'] as String),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () async {
                          await showDialog<void>(
                            context: context,
                            builder: (_) => _CaseDialog(item: item),
                          );
                          ref.invalidate(_queue);
                        },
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
              'p_documents': _docs.map((d) => d['id'] as String).toList(),
              'p_approve': approve,
              'p_document_checked': _documentChecked,
              'p_face_checked': !_merchant && _faceChecked,
              'p_live_checked': !_merchant && _liveChecked,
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
    return FutureBuilder<List<Uint8List>>(
      future: _photos,
      builder: (context, snap) {
        final photos = snap.data;
        final ready = photos != null && photos.length == _docs.length;
        return AlertDialog(
          title: Text('Review ${widget.item['public_id']}'),
          content: SizedBox(
            width: 680,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (snap.hasError)
                    const Text('Evidence could not be loaded. Refresh first.'),
                  if (!snap.hasError && !ready) const LinearProgressIndicator(),
                  if (photos != null)
                    for (var i = 0; i < photos.length; i++) ...[
                      Text(
                        KycDocType.fromWire(_docs[i]['type'])?.text ??
                            'Document',
                      ),
                      Image.memory(photos[i], fit: BoxFit.contain),
                      const Divider(),
                    ],
                  CheckboxListTile(
                    value: _documentChecked,
                    title: const Text('I checked the required documents'),
                    onChanged: ready && !_busy
                        ? (v) => setState(() => _documentChecked = v ?? false)
                        : null,
                  ),
                  if (!_merchant) ...[
                    CheckboxListTile(
                      value: _faceChecked,
                      title: const Text('I manually compared ID and selfie'),
                      onChanged: ready && !_busy
                          ? (v) => setState(() => _faceChecked = v ?? false)
                          : null,
                    ),
                    CheckboxListTile(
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
                      (_merchant || (_faceChecked && _liveChecked))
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
