import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_auth/src/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Log out + Delete account, for Profile pages (stores require in-app delete).
class AccountActions extends ConsumerWidget {
  const AccountActions({this.allowDelete = true, super.key});

  final bool allowDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ActionButton(
        label: 'Log out',
        icon: Icons.logout_rounded,
        variant: ActionButtonVariant.danger,
        onPressed: () => ref.read(authRepositoryProvider).signOut(),
      ),
      if (allowDelete) ...[
        const SizedBox(height: BSpace.sm),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: context.colors.danger),
          onPressed: () => unawaited(confirmAndDeleteAccount(context, ref)),
          child: const Text('Delete account'),
        ),
      ],
    ],
  );
}

/// Asks to confirm, then deletes the signed-in account. True when deleted.
Future<bool> confirmAndDeleteAccount(
  BuildContext context,
  WidgetRef ref,
) async {
  final yes = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Delete your account?'),
      content: const Text(
        'Your name, number and saved addresses are removed and you '
        'are signed out for good. Order records stay without your name '
        '(tax rules). Partner ID documents are kept 1 year, then '
        'removed. This cannot be undone.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: context.colors.danger),
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Delete account'),
        ),
      ],
    ),
  );
  if (!(yes ?? false) || !context.mounted) return false;
  return runWithMessage(
    context,
    () => ref.read(authRepositoryProvider).deleteAccount(),
  );
}
