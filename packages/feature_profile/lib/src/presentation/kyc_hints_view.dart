import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_profile/src/kyc_checks/kyc_hints.dart';
import 'package:material_ui/material_ui.dart';

/// The free checks for one document, shown to the reviewer as hints.
///
/// [checks] is the `checks` object from the review queue (null = none ran).
/// [onCheckNumber] lets the reviewer type the ID number from the photo; it
/// returns the updated checks (with any duplicates).
class KycHintsView extends StatefulWidget {
  const KycHintsView({
    required this.checks,
    this.onCheckNumber,
    super.key,
  });

  final Map<String, dynamic>? checks;
  final Future<Map<String, dynamic>> Function(String number)? onCheckNumber;

  @override
  State<KycHintsView> createState() => _KycHintsViewState();
}

class _KycHintsViewState extends State<KycHintsView> {
  final _number = TextEditingController();
  Map<String, dynamic>? _checks;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _checks = widget.checks;
  }

  @override
  void dispose() {
    _number.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final f = widget.onCheckNumber;
    if (f == null || _number.text.trim().isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final next = await f(_number.text.trim());
      if (mounted) setState(() => _checks = next);
    } on AppFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on Object {
      if (mounted) {
        setState(
          () => _error = 'Could not check. Type 6 to 20 letters or digits.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _checks;
    final h = c == null ? null : KycHints.fromJson(c);
    final dupes = (c?['duplicates'] as List<dynamic>? ?? const [])
        .cast<String>();
    final last4 = c?['id_last4'] as String?;
    final source = c?['id_source'] as String?;
    final tags = <Widget?>[
      if (h != null) ...[
        _tag(h.sharp, 'Clear photo', 'May be blurry'),
        _tag(h.bright, 'Good light', 'Too dark or too bright'),
        _tag(h.face, 'Face found', 'No face found'),
        _tag(
          h.name == null ? null : h.name == NameMatch.match,
          'Name matches account',
          h.name == NameMatch.partial
              ? 'Name partly matches'
              : 'Name does not match',
        ),
        _tag(h.adult, '18 or older', 'Under 18'),
        _tag(h.expired == null ? null : !h.expired!, 'Not expired', 'Expired'),
      ],
      if (last4 != null)
        Tag(
          'ID no. ends $last4 (${source == 'staff' ? 'typed by staff' : 'read by phone'})',
          background: BColors.s100,
          foreground: BColors.s700,
          size: 10,
        ),
    ].nonNulls.toList();
    return Column(
      key: const Key('kyc-hints'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (dupes.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: BSpace.xs),
            child: Text(
              'Same ID number as ${dupes.join(', ')}',
              key: const Key('kyc-duplicate'),
              style: bText(13, weight: FontWeight.w800, color: BColors.danger),
            ),
          ),
        if (tags.isEmpty)
          Text(
            'No automatic checks for this photo.',
            style: bText(12, color: BColors.s500),
          )
        else
          Wrap(spacing: 6, runSpacing: 6, children: tags),
        if (h != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Hints only. Check the photo yourself before deciding.',
              style: bText(11, color: BColors.s500),
            ),
          ),
        if (widget.onCheckNumber != null) ...[
          const SizedBox(height: BSpace.sm),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('kyc-id-number'),
                  controller: _number,
                  enabled: !_busy,
                  decoration: InputDecoration(
                    isDense: true,
                    labelText: 'ID number on the photo',
                    errorText: _error,
                  ),
                  onSubmitted: (_) => unawaited(_check()),
                ),
              ),
              const SizedBox(width: BSpace.sm),
              OutlinedButton(
                key: const Key('kyc-check-number'),
                onPressed: _busy ? null : () => unawaited(_check()),
                child: const Text('Check duplicates'),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget? _tag(bool? ok, String good, String bad) {
    if (ok == null) return null;
    return Tag(
      ok ? good : bad,
      background: ok ? BColors.okBg : const Color(0xFFFEF2F2),
      foreground: ok ? BColors.okText : BColors.danger,
      size: 10,
    );
  }
}
