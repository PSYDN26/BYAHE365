import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_profile/src/presentation/kyc_review_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// The automatic check of ID and selfie: when it passes, waits for staff or
/// sends back, and how much a customer can order before staff look.
@immutable
class KycAutoSettings {
  const KycAutoSettings({
    required this.enabled,
    required this.maxOrder,
    required this.maxOpenOrders,
    this.holdRepeatNumbers = true,
    this.facePass = 0.5,
    this.faceReject = 0.25,
    this.maxFaceTries = 3,
    this.needEyes = false,
    this.needPhone = false,
  });

  final bool enabled;
  final Money maxOrder;
  final int maxOpenOrders;

  /// A number with a second account or deletion waits for staff.
  final bool holdRepeatNumbers;

  /// Face score from here: pass. Under [faceReject]: send back. Between the
  /// two: staff decide.
  final double facePass;
  final double faceReject;

  /// After this many automatic "send again" in a day, staff decide.
  final int maxFaceTries;

  /// Also ask for the screen color in the eyes.
  final bool needEyes;

  /// Pass only when Google or Apple says it is a real phone with our app.
  final bool needPhone;
}

final kycAutoSettingsProvider = FutureProvider<KycAutoSettings>(
  (ref) => ref.watch(kycReviewRepositoryProvider).autoSettings(),
);

/// Shows the rule to reviewers. A super admin can change it.
class KycAutoCard extends ConsumerWidget {
  const KycAutoCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(kycAutoSettingsProvider).value;
    if (s == null) return const SizedBox.shrink();
    final canEdit =
        ref.watch(authSessionProvider).value?.role == AppRole.superAdmin;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        BSpace.lg,
        BSpace.lg,
        BSpace.lg,
        0,
      ),
      child: BCard(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.enabled
                        ? 'Automatic ID and face check is on'
                        : 'Automatic check is off',
                    style: context.bText(14, weight: FontWeight.w800),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    s.enabled
                        ? 'Face score ${s.facePass.toStringAsFixed(2)} or more '
                              'passes, under '
                              '${s.faceReject.toStringAsFixed(2)} is sent '
                              'back, between waits for you. Cash orders up to '
                              '${s.maxOrder.format()}, ${s.maxOpenOrders} open '
                              'at a time, until you check the ID.'
                        : 'Everyone waits for staff.',
                    key: const Key('kyc-auto'),
                    style: context.bText(12, color: context.colors.s500),
                  ),
                ],
              ),
            ),
            if (canEdit)
              TextButton(
                key: const Key('kyc-auto-edit'),
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => _AutoDialog(current: s),
                ),
                child: const Text('Change'),
              ),
          ],
        ),
      ),
    );
  }
}

class _AutoDialog extends ConsumerStatefulWidget {
  const _AutoDialog({required this.current});

  final KycAutoSettings current;

  @override
  ConsumerState<_AutoDialog> createState() => _AutoDialogState();
}

class _AutoDialogState extends ConsumerState<_AutoDialog> {
  late bool _on = widget.current.enabled;
  late bool _hold = widget.current.holdRepeatNumbers;
  late final _pesos = TextEditingController(
    text: '${widget.current.maxOrder.centavos ~/ 100}',
  );
  late final _open = TextEditingController(
    text: '${widget.current.maxOpenOrders}',
  );
  late final _pass = TextEditingController(
    text: widget.current.facePass.toStringAsFixed(2),
  );
  late final _reject = TextEditingController(
    text: widget.current.faceReject.toStringAsFixed(2),
  );
  late final _tries = TextEditingController(
    text: '${widget.current.maxFaceTries}',
  );
  late bool _eyes = widget.current.needEyes;
  late bool _phone = widget.current.needPhone;
  String? _error;

  @override
  void dispose() {
    _pass.dispose();
    _reject.dispose();
    _tries.dispose();
    _pesos.dispose();
    _open.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final pesos = int.tryParse(_pesos.text) ?? 0;
    final open = int.tryParse(_open.text) ?? 0;
    if (pesos < 100 || pesos > 10000 || open < 1 || open > 10) {
      setState(() => _error = 'Use ₱100 to ₱10,000, and 1 to 10 open orders.');
      return;
    }
    final pass = double.tryParse(_pass.text) ?? 0;
    final reject = double.tryParse(_reject.text) ?? -1;
    final tries = int.tryParse(_tries.text) ?? 0;
    if (pass < 0.36 || pass > 0.9 || reject < 0 || reject > 0.36) {
      setState(
        () => _error = 'Use 0.36 to 0.90 to pass, and 0 to 0.36 to send back.',
      );
      return;
    }
    if (tries < 1 || tries > 10) {
      setState(() => _error = 'Use 1 to 10 tries.');
      return;
    }
    try {
      await ref
          .read(kycReviewRepositoryProvider)
          .saveAutoSettings(
            KycAutoSettings(
              enabled: _on,
              maxOrder: Money(pesos * 100),
              maxOpenOrders: open,
              holdRepeatNumbers: _hold,
              facePass: pass,
              faceReject: reject,
              maxFaceTries: tries,
              needEyes: _eyes,
              needPhone: _phone,
            ),
          );
      ref.invalidate(kycAutoSettingsProvider);
      if (mounted) Navigator.of(context).pop();
    } on Object {
      if (mounted) setState(() => _error = 'Not saved. Please try again.');
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Automatic check'),
    content: SizedBox(
      width: 360,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SwitchListTile(
              key: const Key('kyc-auto-on'),
              contentPadding: EdgeInsets.zero,
              value: _on,
              title: const Text('Pass people without waiting for staff'),
              subtitle: const Text(
                'Only when the face score and every check are good. Off also '
                'stops people who passed before.',
              ),
              onChanged: (v) => setState(() => _on = v),
            ),
            Row(
              children: [
                for (final (key, label, c) in [
                  ('kyc-face-pass', 'Pass from', _pass),
                  ('kyc-face-reject', 'Send back under', _reject),
                ]) ...[
                  Expanded(
                    child: TextField(
                      key: Key(key),
                      controller: c,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp('[0-9.]')),
                      ],
                      decoration: InputDecoration(labelText: label),
                    ),
                  ),
                  const SizedBox(width: BSpace.md),
                ],
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Face score, 0 to 1. In our small test one person got 0.54 or '
              'more, and two people 0.40 or less.',
              style: context.bText(12, color: context.colors.s500),
            ),
            TextField(
              key: const Key('kyc-face-tries'),
              controller: _tries,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Failed tries in a day, then staff decide',
              ),
            ),
            SwitchListTile(
              key: const Key('kyc-need-eyes'),
              contentPadding: EdgeInsets.zero,
              value: _eyes,
              title: const Text('Screen color must also show in the eyes'),
              subtitle: const Text(
                'Stricter. Turn on after you see good results in the reviews.',
              ),
              onChanged: (v) => setState(() => _eyes = v),
            ),
            SwitchListTile(
              key: const Key('kyc-need-phone'),
              contentPadding: EdgeInsets.zero,
              value: _phone,
              title: const Text('Only a real phone with our app passes'),
              subtitle: const Text(
                'Google or Apple must confirm it. Others, and people on the '
                'web, wait for staff. iPhones pass without it until the Apple '
                'team ID is set. Turn on after you see good results in the '
                'reviews.',
              ),
              onChanged: (v) => setState(() => _phone = v),
            ),
            TextField(
              key: const Key('kyc-auto-pesos'),
              controller: _pesos,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                prefixText: '₱ ',
                labelText: 'Most per order, fees included',
              ),
            ),
            const SizedBox(height: BSpace.md),
            TextField(
              key: const Key('kyc-auto-open'),
              controller: _open,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Open orders at a time',
              ),
            ),
            SwitchListTile(
              key: const Key('kyc-auto-hold'),
              contentPadding: EdgeInsets.zero,
              value: _hold,
              title: const Text('Numbers used again wait for staff'),
              subtitle: const Text(
                'A second account or a second account deletion on one number.',
              ),
              onChanged: (v) => setState(() => _hold = v),
            ),
            if (_error case final e?)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  e,
                  style: context.bText(13, color: context.colors.orangeText),
                ),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      ActionButton(
        key: const Key('kyc-auto-save'),
        label: 'Save',
        expand: false,
        onPressed: _save,
      ),
    ],
  );
}
