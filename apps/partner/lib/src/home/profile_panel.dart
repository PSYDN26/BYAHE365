import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_auth/feature_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Profile tab: account id, log out, delete account.
class ProfilePanel extends ConsumerWidget {
  const ProfilePanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ready = ref.watch(backendStatusProvider) == BackendStatus.ready;
    if (!ready) {
      return const EmptyView(
        icon: Icons.person_rounded,
        title: 'Offline preview',
        message: 'Log in works when the app is connected to the server.',
      );
    }
    final session = ref.watch(authSessionProvider).value;
    return ListView(
      padding: const EdgeInsets.all(BSpace.xl),
      children: [
        const Center(child: LogoMark(size: 56)),
        const SizedBox(height: BSpace.md),
        Center(
          child: Text(
            session?.publicId ?? '',
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        const SizedBox(height: BSpace.xl),
        const AccountActions(),
      ],
    );
  }
}
