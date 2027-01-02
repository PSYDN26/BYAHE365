import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_auth/src/auth_config.dart';
import 'package:feature_auth/src/auth_redirect.dart';
import 'package:feature_auth/src/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Start page in the glass style of the log-in page: service chips,
/// "Create account" and "Log in".
class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({this.tagline = 'Your daily journey partner', super.key});

  final String tagline;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(backendStatusProvider);
    final config = ref.watch(authConfigProvider);
    final ready = status == BackendStatus.ready;
    return AuthScaffold(
      subtitle: tagline,
      showBack: false,
      children: [
        const ServiceChips(),
        const SizedBox(height: BSpace.xl),
        if (!ready)
          Padding(
            padding: const EdgeInsets.only(bottom: BSpace.md),
            child: Center(
              child: ConnectionPill(
                ok: false,
                label: status == BackendStatus.notConfigured
                    ? 'Offline preview (no backend key)'
                    : 'Could not reach the server',
              ),
            ),
          ),
        if (config.allowSignUp) ...[
          ActionButton(
            key: const Key('welcome-sign-up'),
            label: config.signUpAs == null
                ? 'Create account'
                : config.signUpTitle,
            variant: ActionButtonVariant.brand,
            onPressed: ready
                ? () async => unawaited(context.push(AuthPaths.signUp))
                : null,
          ),
          const SizedBox(height: BSpace.md),
        ],
        ActionButton(
          key: const Key('welcome-log-in'),
          label: 'Log in',
          variant: config.allowSignUp
              ? ActionButtonVariant.glass
              : ActionButtonVariant.brand,
          onPressed: ready
              ? () async => unawaited(context.push(AuthPaths.signIn))
              : () async => context.go(AuthPaths.home),
        ),
        if (config.app == ByaheApp.web && ready)
          Center(
            child: TextButton(
              key: const Key('welcome-staff-setup'),
              onPressed: () => unawaited(context.push(AuthPaths.staffSetup)),
              child: const Text('First time as staff? Set up your account'),
            ),
          ),
      ],
    );
  }
}
