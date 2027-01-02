import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/src/data/order_providers.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:feature_orders/src/presentation/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Live orders header: new orders accept themselves (B365-118). Switching on
/// asks for the preparing time, because nobody types it per order any more.
class AutoAcceptSwitch extends ConsumerStatefulWidget {
  const AutoAcceptSwitch(this.store, {super.key});

  final Store store;

  @override
  ConsumerState<AutoAcceptSwitch> createState() => _AutoAcceptSwitchState();
}

class _AutoAcceptSwitchState extends ConsumerState<AutoAcceptSwitch> {
  bool _saving = false;

  Future<void> _change(bool on) async {
    final store = widget.store;
    final changes = <String, Object?>{'auto_accept': on};
    if (on) {
      final minutes = await showDialog<int>(
        context: context,
        builder: (_) => _TurnOnDialog(store),
      );
      if (minutes == null || !mounted) return;
      if (store.kind == StoreKind.restaurant) changes['prep_minutes'] = minutes;
    }
    setState(() => _saving = true);
    try {
      await ref.read(storeRepositoryProvider).updateMyStore(store.id, changes);
      ref.invalidate(myStoreProvider);
      await ref.read(myStoreProvider.future);
    } on AppFailure catch (e) {
      if (mounted) showFailure(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.store.autoAccept;
    return MergeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              'Auto accept',
              textAlign: TextAlign.right,
              style: bText(
                11,
                weight: FontWeight.w800,
                color: on ? BColors.green : BColors.s500,
              ),
            ),
          ),
          SizedBox(
            width: 44,
            height: 28,
            child: FittedBox(
              child: Switch(
                key: const Key('auto-accept'),
                value: on,
                onChanged: _saving ? null : _change,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Answers the preparing time in minutes, or null for Go back.
class _TurnOnDialog extends StatefulWidget {
  const _TurnOnDialog(this.store);

  final Store store;

  @override
  State<_TurnOnDialog> createState() => _TurnOnDialogState();
}

class _TurnOnDialogState extends State<_TurnOnDialog> {
  late final _prep = TextEditingController(text: '${widget.store.prepMinutes}');

  @override
  void dispose() {
    _prep.dispose();
    super.dispose();
  }

  /// The limits of `food.stores.prep_minutes`.
  int? get _minutes {
    final n = int.tryParse(_prep.text);
    return n != null && n >= 5 && n <= 120 ? n : null;
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Accept new orders automatically?'),
    content: SizedBox(
      width: 400,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.store.kind == StoreKind.restaurant) ...[
              const SizedBox(height: 6),
              TextField(
                key: const Key('auto-accept-prep'),
                controller: _prep,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(3),
                ],
                decoration: InputDecoration(
                  labelText: 'Preparing time for each order (minutes)',
                  errorText: _minutes == null ? 'Type 5 to 120' : null,
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),
            ],
            const Text(
              'New orders go straight to In progress, and the sound plays one '
              'time.\n\n'
              'You cannot mark an item as missing after that, so switch off '
              'sold-out items in Menu first.\n\n'
              'Keep this page open. When it is closed, orders wait for you to '
              'accept them. Orders with a deposit wait until you confirm the '
              'money.',
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Go back'),
      ),
      FilledButton(
        key: const Key('auto-accept-on'),
        onPressed: _minutes == null
            ? null
            : () => Navigator.pop(context, _minutes),
        child: const Text('Turn on'),
      ),
    ],
  );
}
