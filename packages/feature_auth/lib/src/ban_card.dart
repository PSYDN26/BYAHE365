import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_auth/src/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Running bans of the signed-in account.
// ignore: specify_nonobvious_property_types, the riverpod type is not exported.
final myBansProvider = FutureProvider.autoDispose<List<AccountBan>>((ref) {
  // A new sign-in must not see the bans of the person before.
  ref.watch(authSessionProvider.select((s) => s.value?.userId));
  return ref.watch(authRepositoryProvider).bans();
});

/// Why [role] is banned, until when, and "Ask for a review" (once per ban).
class BanCard extends ConsumerWidget {
  const BanCard({required this.role, super.key});

  final AppRole? role;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scope = BanScope.ofRole(role);
    final bans = (ref.watch(myBansProvider).value ?? const <AccountBan>[])
        .where((b) => b.scope == BanScope.account || b.scope == scope);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final b in bans)
          Padding(
            padding: const EdgeInsets.only(bottom: BSpace.md),
            child: _Ban(ban: b),
          ),
      ],
    );
  }
}

class _Ban extends ConsumerWidget {
  const _Ban({required this.ban});

  final AccountBan ban;

  Future<void> _ask(BuildContext context, WidgetRef ref) async {
    final text = await showDialog<String>(
      context: context,
      builder: (_) => const _AppealDialog(),
    );
    if (text == null || !context.mounted) return;
    await runWithMessage(
      context,
      () => ref.read(authRepositoryProvider).appealBan(ban.id, text),
    );
    ref.invalidate(myBansProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => BCard(
    key: Key('ban-${ban.scope.wire}'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Reason: ${ban.reason.label}',
          style: context.bText(14, weight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(
          switch (ban.endsAt) {
            final t? => 'The ban ends on ${manilaDateTime(t)}.',
            _ => 'The ban has no end date.',
          },
          style: context.bText(13, color: context.colors.s600),
        ),
        if (ban.cashOwedCentavos > 0) ...[
          const SizedBox(height: BSpace.sm),
          Text(
            'You still hold ${Money(ban.cashOwedCentavos).format()} of '
            'Byahe365 cash. Please hand it in.',
            style: context.bText(
              13,
              weight: FontWeight.w700,
              color: context.colors.orangeText,
            ),
          ),
        ],
        const SizedBox(height: BSpace.md),
        if (ban.appealed)
          Text(
            'You asked for a review. Byahe365 staff will read it. If the ban '
            'is lifted, you can use this app again.',
            key: const Key('ban-appealed'),
            style: context.bText(13, color: context.colors.s600, height: 1.5),
          )
        else
          ActionButton(
            key: const Key('ban-appeal'),
            label: 'Ask for a review',
            icon: Icons.rate_review_rounded,
            variant: ActionButtonVariant.outline,
            // Not awaited: the button must not spin behind the dialog.
            onPressed: () async => unawaited(_ask(context, ref)),
          ),
      ],
    ),
  );
}

class _AppealDialog extends StatefulWidget {
  const _AppealDialog();

  @override
  State<_AppealDialog> createState() => _AppealDialogState();
}

class _AppealDialogState extends State<_AppealDialog> {
  final _text = TextEditingController();
  bool _short = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _send() {
    final t = _text.text.trim();
    if (t.length < 5) {
      setState(() => _short = true);
      return;
    }
    Navigator.pop(context, t);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Ask for a review'),
    content: TextField(
      key: const Key('ban-appeal-text'),
      controller: _text,
      autofocus: true,
      minLines: 3,
      maxLines: 6,
      maxLength: 1000,
      decoration: InputDecoration(
        labelText: 'What happened?',
        helperText: 'You can ask one time for this ban.',
        errorText: _short ? 'Please write a few words.' : null,
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const Key('ban-appeal-send'),
        onPressed: _send,
        child: const Text('Send'),
      ),
    ],
  );
}
