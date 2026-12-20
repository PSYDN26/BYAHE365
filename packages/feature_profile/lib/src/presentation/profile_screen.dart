import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_auth/feature_auth.dart';
import 'package:feature_profile/src/data/profile_providers.dart';
import 'package:feature_profile/src/domain/models.dart';
import 'package:feature_profile/src/presentation/profile_routes.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Profile tab body: name, number, id, addresses/documents, log out, delete.
class ProfileView extends ConsumerWidget {
  const ProfileView({this.showAddresses = true, super.key});

  final bool showAddresses;

  Future<void> _editName(BuildContext context, WidgetRef ref, Profile p) async {
    final controller = TextEditingController(text: p.displayName ?? '');
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Your name'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 80,
          textCapitalization: TextCapitalization.words,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.trim().isEmpty || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(profileRepositoryProvider).updateName(name);
      ref.invalidate(myProfileProvider);
    } on AppFailure catch (f) {
      messenger.showSnackBar(SnackBar(content: Text(f.message)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(myProfileProvider);
    return profile.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(
        message: e is AppFailure ? e.message : 'Could not load your profile.',
        onRetry: () async => ref.invalidate(myProfileProvider),
      ),
      data: (p) {
        final needsKyc = KycDocType.requiredFor(p.role).isNotEmpty;
        final text = Theme.of(context).textTheme;
        return ListView(
          padding: const EdgeInsets.all(BSpace.lg),
          children: [
            Card(
              child: ListTile(
                contentPadding: const EdgeInsets.all(BSpace.lg),
                leading: CircleAvatar(
                  radius: 26,
                  backgroundColor: BColors.mint,
                  child: Text(
                    (p.displayName ?? '?').characters.first.toUpperCase(),
                    style: text.titleLarge?.copyWith(color: BColors.green),
                  ),
                ),
                title: Text(p.displayName ?? 'Add your name'),
                subtitle: Text(
                  [
                    p.phone?.display,
                    p.publicId,
                  ].whereType<String>().join('  •  '),
                ),
                trailing: IconButton(
                  tooltip: 'Edit name',
                  icon: const Icon(Icons.edit_rounded),
                  onPressed: () => unawaited(_editName(context, ref, p)),
                ),
              ),
            ),
            const SizedBox(height: BSpace.md),
            Card(
              child: Column(
                children: [
                  if (showAddresses)
                    ListTile(
                      leading: const Icon(
                        Icons.location_on_rounded,
                        color: BColors.green,
                      ),
                      title: const Text('Saved addresses'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () =>
                          unawaited(context.push(ProfilePaths.addresses)),
                    ),
                  if (needsKyc)
                    ListTile(
                      leading: const Icon(
                        Icons.badge_rounded,
                        color: BColors.green,
                      ),
                      title: Text(
                        p.role == AppRole.customer
                            ? 'Verify for cash on delivery'
                            : 'My documents',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () =>
                          unawaited(context.push(ProfilePaths.documents)),
                    ),
                ],
              ),
            ),
            const SizedBox(height: BSpace.xl),
            const AccountActions(),
          ],
        );
      },
    );
  }
}
