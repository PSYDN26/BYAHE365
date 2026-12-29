import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_auth/src/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Open deletions of the signed-in account (within the 30 days).
// ignore: specify_nonobvious_property_types, the riverpod type is not exported.
final closingsProvider = FutureProvider.autoDispose<List<AccountClosing>>(
  (ref) => ref.watch(authRepositoryProvider).closings(),
);

String closingName(ClosingScope scope) => switch (scope) {
  ClosingScope.account => 'account',
  ClosingScope.rider => 'rider account',
  ClosingScope.merchant => 'store',
};

/// "Your account will be erased on …" with a button to keep it. Shows the
/// whole-account deletion, and the one of role [only] when set (every role
/// when [all]).
class ClosingCard extends ConsumerWidget {
  const ClosingCard({this.only, this.all = false, super.key});

  final ClosingScope? only;
  final bool all;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final closings = (ref.watch(closingsProvider).value ?? const [])
        .where((c) => all || c.scope == ClosingScope.account || c.scope == only)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final c in closings)
          Padding(
            padding: const EdgeInsets.only(bottom: BSpace.md),
            child: BCard(
              key: Key('closing-${c.scope.wire}'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Your ${closingName(c.scope)} will be erased on '
                    '${c.eraseDate}.',
                    style: context.bText(14, weight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    c.cashOwedCentavos > 0
                        ? 'You still hold ${Money(c.cashOwedCentavos).format()} of '
                              'Byahe365 cash. Please hand it in. We erase '
                              'your data after that.'
                        : 'Until then you can change your mind.'
                              '${c.scope == ClosingScope.merchant ? ' Ended '
                                        'promotions do not start again.' : ''}',
                    style: context.bText(
                      13,
                      color: context.colors.s600,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: BSpace.md),
                  ActionButton(
                    key: Key('keep-${c.scope.wire}'),
                    label: 'Keep my ${closingName(c.scope)}',
                    icon: Icons.undo_rounded,
                    onPressed: () async {
                      await runWithMessage(
                        context,
                        () => ref
                            .read(authRepositoryProvider)
                            .keepAccount(c.scope),
                      );
                      ref.invalidate(closingsProvider);
                    },
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
