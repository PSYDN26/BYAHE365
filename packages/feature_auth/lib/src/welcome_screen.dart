import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_auth/src/auth_config.dart';
import 'package:feature_auth/src/auth_redirect.dart';
import 'package:feature_auth/src/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Approved teal welcome page: full local photo, brand on a see-through
/// white band, service chips, "Create account" (orange) and "Log in".
class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({this.tagline = 'Your daily journey partner', super.key});

  final String tagline;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(backendStatusProvider);
    final config = ref.watch(authConfigProvider);
    final spots = ref.watch(authSpotsProvider).value ?? kFallbackSpots;
    final ready = status == BackendStatus.ready;
    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          Positioned.fill(child: LocalSpots(spots: spots, background: true)),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  height: 56,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x00FFFFFF), Color(0xC7FFFFFF)],
                    ),
                  ),
                ),
                Container(
                  color: const Color(0xC7FFFFFF),
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Column(
                    children: [
                      const LogoMark(size: 56),
                      const SizedBox(height: BSpace.md),
                      const BrandWord(height: 38),
                      const SizedBox(height: 6),
                      Text(
                        tagline,
                        style: bText(
                          14,
                          weight: FontWeight.w700,
                          color: BColors.greenDark,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  height: 28,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xC7FFFFFF), Colors.white],
                    ),
                  ),
                ),
                ColoredBox(
                  color: Colors.white,
                  child: SafeArea(
                    top: false,
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 440),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const ServiceChips(),
                              const SizedBox(height: 28),
                              if (!ready)
                                Padding(
                                  padding: const EdgeInsets.only(
                                    bottom: BSpace.md,
                                  ),
                                  child: Center(
                                    child: ConnectionPill(
                                      ok: false,
                                      label:
                                          status == BackendStatus.notConfigured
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
                                  variant: ActionButtonVariant.accent,
                                  onPressed: ready
                                      ? () async => unawaited(
                                          context.push(AuthPaths.signUp),
                                        )
                                      : null,
                                ),
                                const SizedBox(height: 10),
                              ],
                              ActionButton(
                                key: const Key('welcome-log-in'),
                                label: 'Log in',
                                variant: config.allowSignUp
                                    ? ActionButtonVariant.outline
                                    : ActionButtonVariant.primary,
                                onPressed: ready
                                    ? () async => unawaited(
                                        context.push(AuthPaths.signIn),
                                      )
                                    : () async => context.go(AuthPaths.home),
                              ),
                              if (config.app == ByaheApp.web && ready)
                                Center(
                                  child: TextButton(
                                    key: const Key('welcome-staff-setup'),
                                    onPressed: () => unawaited(
                                      context.push(AuthPaths.staffSetup),
                                    ),
                                    child: const Text(
                                      'First time as staff? Set up your account',
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
