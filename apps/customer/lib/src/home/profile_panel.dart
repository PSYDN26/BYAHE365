import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/feature_orders.dart';
import 'package:feature_profile/feature_profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Profile tab: needs the server; shows a note in offline preview.
class ProfilePanel extends ConsumerWidget {
  const ProfilePanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      ref.watch(backendStatusProvider) == BackendStatus.ready
      ? ProfileView(
          extra: [
            ProfileLinkRow(
              key: const Key('profile-notifications'),
              icon: FontAwesomeIcons.bell,
              title: 'Notifications',
              subtitle: 'Past order updates and messages (30 days)',
              onTap: () => unawaited(context.push(NotificationPaths.list)),
            ),
            ProfileLinkRow(
              key: const Key('profile-support'),
              icon: FontAwesomeIcons.headset,
              title: 'Support',
              subtitle: 'Your help tickets and answers',
              onTap: () => unawaited(context.push(SupportPaths.list)),
            ),
          ],
        )
      : const EmptyView(
          icon: Icons.person_rounded,
          title: 'Offline preview',
          message: 'Log in works when the app is connected to the server.',
        );
}
