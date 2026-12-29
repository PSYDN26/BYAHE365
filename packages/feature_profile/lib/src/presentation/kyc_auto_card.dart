import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_profile/src/presentation/kyc_review_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Cash orders for customers whose phone checks all passed, before staff look.
@immutable
class KycAutoSettings {
  const KycAutoSettings({
    required this.enabled,
    required this.maxOrder,
    required this.maxOpenOrders,
    this.holdRepeatNumbers = true,
  });

  final bool enabled;
  final Money maxOrder;
  final int maxOpenOrders;

  /// A number with a second account or deletion waits for staff.
  final bool holdRepeatNumbers;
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
                        ? 'Automatic check is on for customers'
                        : 'Automatic check is off',
                    style: context.bText(14, weight: FontWeight.w800),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    s.enabled
                        ? 'Cash orders up to ${s.maxOrder.format()}, '
                              '${s.maxOpenOrders} open at a time, until you '
                              'check the ID.'
                        : 'Customers wait for staff before they can order.',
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
  String? _error;

  @override
  void dispose() {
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
    try {
      await ref
          .read(kycReviewRepositoryProvider)
          .saveAutoSettings(
            KycAutoSettings(
              enabled: _on,
              maxOrder: Money(pesos * 100),
              maxOpenOrders: open,
              holdRepeatNumbers: _hold,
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
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile(
            key: const Key('kyc-auto-on'),
            contentPadding: EdgeInsets.zero,
            value: _on,
            title: const Text('Turn on cash orders without waiting for staff'),
            subtitle: const Text(
              'Customers only, when every phone check passes. Off also stops '
              'customers who passed before.',
            ),
            onChanged: (v) => setState(() => _on = v),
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
