import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_auth/src/auth_redirect.dart';
import 'package:feature_auth/src/legal/legal_screens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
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
      const LegalLink(),
      if (allowDelete) ...[
        const SizedBox(height: BSpace.sm),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: context.colors.danger),
          onPressed: () => unawaited(context.push(AuthPaths.deleteAccount)),
          child: const Text('Delete account'),
        ),
      ],
    ],
  );
}
