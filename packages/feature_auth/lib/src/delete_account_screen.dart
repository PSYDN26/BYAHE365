import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_auth/src/account_actions.dart';
import 'package:feature_auth/src/auth_redirect.dart';
import 'package:feature_auth/src/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Public page to delete a Byahe365 account: `/#/delete-account` on the
/// customer web. Google Play asks for a web link as well as the in-app
/// button. Signed out: explains and asks to log in first (to prove the
/// number is theirs). Signed in: the same confirm and delete as Profile.
class DeleteAccountScreen extends ConsumerStatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  ConsumerState<DeleteAccountScreen> createState() =>
      _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends ConsumerState<DeleteAccountScreen> {
  bool _deleted = false;

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(authSessionProvider).value;
    final line = context.bText(13, color: context.colors.s600, height: 1.5);
    return AuthScaffold(
      title: 'Delete your account',
      subtitle: 'Byahe365 customer and partner accounts',
      showBack: false,
      children: [
        if (_deleted)
          BCard(
            key: const Key('delete-done'),
            color: context.colors.okBg,
            border: context.colors.okBg,
            child: Text(
              'Your account was deleted. You are signed out.',
              style: context.bText(
                14,
                weight: FontWeight.w700,
                color: context.colors.okText,
              ),
            ),
          )
        else ...[
          BCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'What is removed',
                  style: context.bText(14, weight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  '• Your name and mobile number\n'
                  '• Saved addresses and app sign-ins\n'
                  '• Customer ID photos\n'
                  '• Your rider or merchant roles (your store is paused)',
                  style: line,
                ),
                const SizedBox(height: BSpace.md),
                Text(
                  'What is kept',
                  style: context.bText(14, weight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  '• Order records, without your name, as tax law requires\n'
                  '• Rider and merchant ID documents: 1 year, then removed\n'
                  '• Chat and reports only as our Privacy Policy says',
                  style: line,
                ),
                const SizedBox(height: BSpace.md),
                Text(
                  'Finish or cancel open orders first. Deleting cannot be '
                  'undone.',
                  style: context.bText(
                    12,
                    color: context.colors.s500,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: BSpace.lg),
          if (session == null) ...[
            Text(
              'Log in with your mobile number and password to prove the '
              'account is yours. You come back here after.',
              style: line,
            ),
            const SizedBox(height: BSpace.md),
            ActionButton(
              key: const Key('delete-login'),
              label: 'Log in to delete',
              icon: Icons.login_rounded,
              onPressed: () async => context.go(
                '${AuthPaths.signIn}?next=${AuthPaths.deleteAccount}',
              ),
            ),
            const SizedBox(height: BSpace.sm),
            TextButton(
              onPressed: () => context.go(AuthPaths.forgot),
              child: const Text('Forgot your password?'),
            ),
          ] else ...[
            if (session.publicId != null)
              Center(child: Chip(label: Text('Your ID: ${session.publicId}'))),
            const SizedBox(height: BSpace.md),
            ActionButton(
              key: const Key('delete-confirm'),
              label: 'Delete my account',
              icon: Icons.delete_forever_rounded,
              variant: ActionButtonVariant.danger,
              onPressed: () async {
                final ok = await confirmAndDeleteAccount(context, ref);
                if (ok && mounted) setState(() => _deleted = true);
              },
            ),
            const SizedBox(height: BSpace.sm),
            TextButton(
              onPressed: () => unawaited(
                ref.read(authRepositoryProvider).signOut(),
              ),
              child: const Text('Not now, log out'),
            ),
          ],
        ],
      ],
    );
  }
}
