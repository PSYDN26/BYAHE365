import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_profile/feature_profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Profile tab: needs the server; shows a note in offline preview.
class ProfilePanel extends ConsumerWidget {
  const ProfilePanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      ref.watch(backendStatusProvider) == BackendStatus.ready
      ? const ProfileView(showAddresses: false)
      : const EmptyView(
          icon: Icons.person_rounded,
          title: 'Offline preview',
          message: 'Log in works when the app is connected to the server.',
        );
}
