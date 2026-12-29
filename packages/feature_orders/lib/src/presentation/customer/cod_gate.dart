import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_profile/feature_profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Shows the order button only when the server says COD is allowed.
///
/// The server (food.place_order) checks again; this only saves a wasted tap.
class CodGate extends ConsumerWidget {
  const CodGate({required this.child, super.key});

  /// The real order button.
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(myCodEligibleProvider)
        .when(
          loading: () => const LinearProgressIndicator(),
          error: (_, _) => child,
          data: (ok) => ok
              ? switch (ref.watch(myCodLimitsProvider).value) {
                  null => child,
                  final limits => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        limits.text,
                        key: const Key('cod-limits'),
                        style: context.bText(12, color: context.colors.s600),
                      ),
                      const SizedBox(height: BSpace.sm),
                      child,
                    ],
                  ),
                }
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Verify your ID once to use cash on delivery.',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: BSpace.sm),
                    ActionButton(
                      key: const Key('verify-for-cod'),
                      label: 'Verify my ID',
                      onPressed: () async {
                        await context.push(ProfilePaths.documents);
                        ref.invalidate(myCodEligibleProvider);
                      },
                    ),
                  ],
                ),
        );
  }
}
