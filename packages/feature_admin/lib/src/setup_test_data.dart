import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The numbers saved on staging from the last set-up (B365-091). The password
/// is saved there too, but never comes back to the browser.
@immutable
class QaSaved {
  const QaSaved({this.merchant, this.rider, this.hasPassword = false});

  factory QaSaved.fromJson(Map<String, dynamic> j) => QaSaved(
    merchant: j['merchant'] as String?,
    rider: j['rider'] as String?,
    hasPassword: j['has_password'] == true,
  );

  final String? merchant;
  final String? rider;
  final bool hasPassword;
}

/// What the set-up made.
@immutable
class QaResult {
  const QaResult({
    required this.store,
    required this.items,
    required this.merchant,
    required this.rider,
  });

  factory QaResult.fromJson(Map<String, dynamic> j) => QaResult(
    store: j['store'] as String? ?? '',
    items: (j['items'] as num?)?.toInt() ?? 0,
    merchant: j['merchant'] as String? ?? '',
    rider: j['rider'] as String? ?? '',
  );

  final String store;
  final int items;
  final String merchant;
  final String rider;
}

/// The test rider's cash after [QaAccountsRepository.nearCashLimit].
@immutable
class QaRiderCash {
  const QaRiderCash({
    required this.rider,
    required this.orders,
    required this.owed,
    required this.limit,
  });

  factory QaRiderCash.fromJson(Map<String, dynamic> j) => QaRiderCash(
    rider: j['rider'] as String? ?? '',
    orders: (j['orders'] as num?)?.toInt() ?? 0,
    owed: Money((j['owed_centavos'] as num).toInt()),
    limit: Money((j['limit_centavos'] as num).toInt()),
  );

  final String rider;

  /// Completed orders that were added.
  final int orders;
  final Money owed;
  final Money limit;
}

abstract interface class QaAccountsRepository {
  Future<QaSaved> saved();

  /// An empty [password] uses the saved one.
  Future<QaResult> setUp({
    required String merchant,
    required String rider,
    required String password,
  });

  /// Adds completed orders for the test rider, to just under the cash limit
  /// (B365-094, QA M-48).
  Future<QaRiderCash> nearCashLimit();
}

class SupabaseQaAccountsRepository implements QaAccountsRepository {
  SupabaseQaAccountsRepository(this._client);
  final SupabaseClient _client;

  @override
  Future<QaSaved> saved() async =>
      QaSaved.fromJson(await _call({'action': 'status'}));

  @override
  Future<QaResult> setUp({
    required String merchant,
    required String rider,
    required String password,
  }) async => QaResult.fromJson(
    await _call({
      'action': 'setup',
      'merchant': merchant,
      'rider': rider,
      'password': password,
    }),
  );

  @override
  Future<QaRiderCash> nearCashLimit() async =>
      QaRiderCash.fromJson(await _call({'action': 'rider_cash'}));

  Future<Map<String, dynamic>> _call(Map<String, dynamic> body) =>
      callTestTool(_client, 'setup-test-data', body);
}

/// Calls a staging test function and turns its refusal into an [AppFailure].
Future<Map<String, dynamic>> callTestTool(
  SupabaseClient client,
  String name,
  Map<String, dynamic> body,
) async {
  try {
    final r = await client.functions.invoke(name, body: body);
    return Map<String, dynamic>.from(r.data as Map);
  } on FunctionException catch (e) {
    final details = e.details;
    final error = details is Map ? details['error'] : null;
    if (error is Map && error['message'] is String) {
      throw RejectedFailure(
        error['message'] as String,
        code: error['code'] as String? ?? 'refused',
      );
    }
    throw const NetworkFailure();
  } on Exception catch (_) {
    throw const NetworkFailure();
  }
}

final qaAccountsRepositoryProvider = Provider<QaAccountsRepository>(
  (ref) => SupabaseQaAccountsRepository(Supabase.instance.client),
);

/// Asks for the two numbers and the password, then makes the accounts.
class SetUpTestDataDialog extends ConsumerStatefulWidget {
  const SetUpTestDataDialog({super.key});

  @override
  ConsumerState<SetUpTestDataDialog> createState() =>
      _SetUpTestDataDialogState();
}

class _SetUpTestDataDialogState extends ConsumerState<SetUpTestDataDialog> {
  final _merchant = TextEditingController();
  final _rider = TextEditingController();
  final _password = TextEditingController();
  QaSaved? _saved;
  QaResult? _done;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _merchant.dispose();
    _rider.dispose();
    _password.dispose();
    super.dispose();
  }

  static String _shown(String? e164) => e164 == null
      ? ''
      : PhoneNumber.tryParse(e164)?.display.replaceAll(' ', '') ?? '';

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final s = await ref.read(qaAccountsRepositoryProvider).saved();
      if (!mounted) return;
      _merchant.text = _shown(s.merchant);
      _rider.text = _shown(s.rider);
      setState(() => _saved = s);
    } on AppFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  String? _problem(QaSaved saved) {
    final m = PhoneNumber.tryParse(_merchant.text);
    final r = PhoneNumber.tryParse(_rider.text);
    if (m == null) return "Enter the merchant's mobile number.";
    if (r == null) return "Enter the rider's mobile number.";
    if (m == r) return 'Use two different numbers.';
    final p = _password.text;
    if (p.isEmpty ? !saved.hasPassword : p.length < 6) {
      return 'The password needs 6 characters or more.';
    }
    return null;
  }

  Future<void> _go(QaSaved saved) async {
    final problem = _problem(saved);
    setState(() => _error = problem);
    if (problem != null) return;
    setState(() => _busy = true);
    try {
      final d = await ref
          .read(qaAccountsRepositoryProvider)
          .setUp(
            merchant: _merchant.text,
            rider: _rider.text,
            password: _password.text,
          );
      if (mounted) setState(() => _done = d);
    } on AppFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final done = _done;
    if (done != null) {
      return AlertDialog(
        title: const Text('Test accounts are ready'),
        content: SizedBox(
          width: 420,
          child: Text(
            '${done.merchant} has the open store ${done.store} with '
            '${done.items} items. ${done.rider} is an approved rider.\n\n'
            'Before a test order, sign in to the Rider app and switch on '
            "Online. To order, sign in to the Customer app with the merchant's "
            'number and tap Add customer account. It is approved already.',
            key: const Key('qa-done'),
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
    final saved = _saved;
    return AlertDialog(
      title: const Text('Set up test accounts'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (saved == null && _error == null)
                const LinearProgressIndicator(minHeight: 2),
              if (saved != null) ...[
                const Text(
                  'Makes an approved merchant with an open store and items, '
                  'and an approved rider. No SMS is sent. A number that has '
                  'an account gets this password.',
                ),
                const SizedBox(height: BSpace.md),
                TextField(
                  key: const Key('qa-merchant'),
                  controller: _merchant,
                  enabled: !_busy,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Merchant mobile number',
                  ),
                ),
                const SizedBox(height: BSpace.md),
                TextField(
                  key: const Key('qa-rider'),
                  controller: _rider,
                  enabled: !_busy,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Rider mobile number',
                  ),
                ),
                const SizedBox(height: BSpace.md),
                TextField(
                  key: const Key('qa-password'),
                  controller: _password,
                  enabled: !_busy,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    labelText: 'Password for both',
                    helperText: saved.hasPassword
                        ? 'Leave empty to use the saved one.'
                        : 'Saved on staging, so you type it only once.',
                  ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: BSpace.sm),
                Text(
                  _error!,
                  key: const Key('qa-error'),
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
        if (saved == null)
          TextButton(
            onPressed: _error == null ? null : _load,
            child: const Text('Retry'),
          )
        else
          FilledButton(
            key: const Key('qa-go'),
            onPressed: _busy ? null : () => _go(saved),
            child: Text(_busy ? 'Setting up...' : 'Set up'),
          ),
      ],
    );
  }
}

/// Adds completed orders for the test rider, then says what to try.
class RiderCashTestDialog extends ConsumerStatefulWidget {
  const RiderCashTestDialog({super.key});

  @override
  ConsumerState<RiderCashTestDialog> createState() =>
      _RiderCashTestDialogState();
}

class _RiderCashTestDialogState extends ConsumerState<RiderCashTestDialog> {
  QaRiderCash? _done;
  String? _error;
  bool _busy = false;

  Future<void> _go() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final d = await ref.read(qaAccountsRepositoryProvider).nearCashLimit();
      if (mounted) setState(() => _done = d);
    } on AppFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final done = _done;
    return AlertDialog(
      title: Text(
        done == null
            ? 'Add completed orders?'
            : 'The rider is near the cash limit',
      ),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              done == null
                  ? 'Adds delivered cash orders for the test rider, until one '
                        'more delivery reaches the cash limit. A higher limit '
                        'needs more orders. Nothing is changed or removed.'
                  : 'Added ${done.orders} completed orders. ${done.rider} now holds ${done.owed.format()} of '
                        '${done.limit.format()}.\n\n'
                        'Deliver one cash order to reach the limit. New cash '
                        'jobs then stop until staff record cash on the Rider '
                        'cash page.',
              key: Key(done == null ? 'rider-cash-ask' : 'rider-cash-done'),
            ),
            if (_error != null) ...[
              const SizedBox(height: BSpace.sm),
              Text(
                _error!,
                key: const Key('rider-cash-error'),
                style: context.bText(13, color: context.colors.danger),
              ),
            ],
          ],
        ),
      ),
      actions: done != null
          ? [
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('OK'),
              ),
            ]
          : [
              TextButton(
                onPressed: _busy ? null : () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              FilledButton(
                key: const Key('rider-cash-go'),
                onPressed: _busy ? null : _go,
                child: Text(_busy ? 'Please wait...' : 'Continue'),
              ),
            ],
    );
  }
}
