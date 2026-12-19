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

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete your account?'),
        content: const Text(
          'Your profile, number and saved addresses will be removed. '
          'Order records are kept without your name for tax rules. '
          'This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: BColors.danger),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete account'),
          ),
        ],
      ),
    );
    if ((yes ?? false) && context.mounted) {
      await runWithMessage(
        context,
        () => ref.read(authRepositoryProvider).deleteAccount(),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ActionButton(
        label: 'Log out',
        icon: Icons.logout_rounded,
        variant: ActionButtonVariant.outline,
        onPressed: () => ref.read(authRepositoryProvider).signOut(),
      ),
      if (allowDelete) ...[
        const SizedBox(height: BSpace.sm),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: BColors.danger),
          onPressed: () => unawaited(_confirmDelete(context, ref)),
          child: const Text('Delete account'),
        ),
      ],
    ],
  );
}
