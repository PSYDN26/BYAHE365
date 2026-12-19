import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_auth/feature_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// White start screen (60 white / 30 teal / 10 orange). Sign-in comes in Phase 1.
class StartScreen extends ConsumerWidget {
  const StartScreen({super.key});

  static const path = '/';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(backendStatusProvider);
    final stage = ref.watch(appEnvProvider).stage.name;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(BSpace.xl),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const LogoMark(size: 96),
                  const SizedBox(height: BSpace.lg),
                  const BrandWord(height: 34),
                  const SizedBox(height: BSpace.md),
                  Text(
                    'Deliver with Byahe365. Earn on your own time.',
                    style: text.bodyMedium?.copyWith(color: BColors.muted),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: BSpace.xl),
                  ConnectionPill(
                    ok: status == BackendStatus.ready,
                    label: switch (status) {
                      BackendStatus.ready => 'Connected to $stage',
                      BackendStatus.notConfigured =>
                        'Offline preview (no backend key)',
                      BackendStatus.failed => 'Could not reach the server',
                    },
                  ),
                  const SizedBox(height: BSpace.xxl),
                  ActionButton(
                    label: 'Get started',
                    variant: ActionButtonVariant.accent,
                    onPressed: () async => context.go(
                      status == BackendStatus.ready
                          ? AuthPaths.signIn
                          : AuthPaths.home,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
