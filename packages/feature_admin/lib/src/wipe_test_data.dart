import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_admin/src/setup_test_data.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// What the staging wipe removes, or removed (B365-088).
@immutable
class WipeCounts {
  const WipeCounts({
    required this.accounts,
    required this.staff,
    required this.stores,
    required this.orders,
    required this.files,
    this.filesLeft = 0,
  });

  factory WipeCounts.fromJson(Map<String, dynamic> j) {
    int n(String k) => (j[k] as num?)?.toInt() ?? 0;
    return WipeCounts(
      accounts: n('accounts'),
      staff: n('staff'),
      stores: n('stores'),
      orders: n('orders'),
      files: n('files'),
      filesLeft: n('files_left'),
    );
  }

  /// Customers, riders and merchants.
  final int accounts;

  /// CSR and managers. Super admins are never in the wipe.
  final int staff;
  final int stores;
  final int orders;
  final int files;

  /// Files the storage did not delete. Running the wipe again removes them.
  final int filesLeft;
}

abstract interface class WipeRepository {
  Future<WipeCounts> preview();
  Future<WipeCounts> wipe(String confirm);
}

class SupabaseWipeRepository implements WipeRepository {
  SupabaseWipeRepository(this._client);
  final SupabaseClient _client;

  @override
  Future<WipeCounts> preview() => _call({'action': 'preview'});

  @override
  Future<WipeCounts> wipe(String confirm) =>
      _call({'action': 'wipe', 'confirm': confirm});

  Future<WipeCounts> _call(Map<String, dynamic> body) async =>
      WipeCounts.fromJson(await callTestTool(_client, 'wipe-test-data', body));
}

final wipeRepositoryProvider = Provider<WipeRepository>(
  (ref) => SupabaseWipeRepository(Supabase.instance.client),
);

/// Test tools on the super admin's My account page: set up test accounts, add
/// completed orders for the test rider, and wipe. Staging builds only; the server refuses them everywhere else.
class TestToolsCard extends ConsumerWidget {
  const TestToolsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final staging = ref.watch(appEnvProvider).stage == Stage.staging;
    final role = ref.watch(authSessionProvider).value?.role;
    if (!staging || role != AppRole.superAdmin) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: BSpace.lg),
      child: BCard(
        border: context.colors.s200,
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Test data (staging only)',
              style: context.bText(15, weight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              'Set up makes an approved merchant with a store, and an '
              'approved rider. Wipe removes all accounts, stores, orders and '
              'ID papers. Super admin logins and settings stay.',
              style: context.bText(13, color: context.colors.s600),
            ),
            const SizedBox(height: BSpace.md),
            ActionButton(
              key: const Key('qa-open'),
              label: 'Set up test accounts',
              variant: ActionButtonVariant.outline,
              onPressed: () async {
                showDialog<void>(
                  context: context,
                  barrierDismissible: false,
                  builder: (_) => const SetUpTestDataDialog(),
                );
              },
            ),
            const SizedBox(height: BSpace.sm),
            ActionButton(
              key: const Key('rider-cash-open'),
              label: 'Add completed orders for the rider',
              variant: ActionButtonVariant.outline,
              onPressed: () async {
                showDialog<void>(
                  context: context,
                  barrierDismissible: false,
                  builder: (_) => const RiderCashTestDialog(),
                );
              },
            ),
            const SizedBox(height: BSpace.sm),
            ActionButton(
              key: const Key('wipe-open'),
              label: 'Wipe test data',
              variant: ActionButtonVariant.danger,
              // Not awaited: the button must not look busy behind the dialog.
              onPressed: () async {
                showDialog<void>(
                  context: context,
                  barrierDismissible: false,
                  builder: (_) => const _WipeDialog(),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _WipeDialog extends ConsumerStatefulWidget {
  const _WipeDialog();

  @override
  ConsumerState<_WipeDialog> createState() => _WipeDialogState();
}

class _WipeDialogState extends ConsumerState<_WipeDialog> {
  static const _words = 'WIPE STAGING';
  final _confirm = TextEditingController();
  WipeCounts? _counts;
  WipeCounts? _done;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final c = await ref.read(wipeRepositoryProvider).preview();
      if (mounted) setState(() => _counts = c);
    } on AppFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _wipe() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final d = await ref.read(wipeRepositoryProvider).wipe(_words);
      if (mounted) setState(() => _done = d);
    } on AppFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _row(String label, int n) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Expanded(child: Text(label, style: context.bText(13))),
        Text('$n', style: context.bText(13, weight: FontWeight.w800)),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final done = _done;
    if (done != null) {
      return AlertDialog(
        title: const Text('Test data is wiped'),
        content: SizedBox(
          width: 420,
          child: Text(
            done.filesLeft > 0
                ? 'The records are gone, but ${done.filesLeft} uploaded files '
                      'are still there. Run the wipe again to remove them.'
                : 'Everyone can register again. Reload this page to see the '
                      'empty lists.',
            key: const Key('wipe-done'),
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      );
    }
    final c = _counts;
    return AlertDialog(
      title: const Text('Wipe test data?'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (c == null && _error == null)
                const LinearProgressIndicator(minHeight: 2),
              if (c != null) ...[
                const Text('This cannot be undone. It removes:'),
                const SizedBox(height: BSpace.sm),
                _row('Customer, rider and merchant accounts', c.accounts),
                _row('Staff accounts (CSR and managers)', c.staff),
                _row('Stores', c.stores),
                _row('Orders', c.orders),
                _row('Uploaded files', c.files),
                const SizedBox(height: BSpace.md),
                TextField(
                  key: const Key('wipe-words'),
                  controller: _confirm,
                  enabled: !_busy,
                  autocorrect: false,
                  textCapitalization: TextCapitalization.characters,
                  inputFormatters: [LengthLimitingTextInputFormatter(20)],
                  decoration: const InputDecoration(
                    labelText: 'Type $_words to confirm',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: BSpace.sm),
                Text(
                  _error!,
                  key: const Key('wipe-error'),
                  style: context.bText(13, color: context.colors.danger),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        if (c == null)
          TextButton(
            onPressed: _error == null ? null : _load,
            child: const Text('Retry'),
          )
        else
          FilledButton(
            key: const Key('wipe-go'),
            style: FilledButton.styleFrom(
              backgroundColor: context.colors.danger,
            ),
            onPressed: _busy || _confirm.text.trim() != _words ? null : _wipe,
            child: Text(_busy ? 'Wiping...' : 'Wipe now'),
          ),
      ],
    );
  }
}
