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
  const ProfileView({
    this.showAddresses = true,
    this.extra = const [],
    super.key,
  });

  final bool showAddresses;

  /// App-specific rows shown above the account actions (e.g. Support).
  final List<Widget> extra;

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
        // The app opened decides the role, not the number's first role.
        final session = ref.watch(authSessionProvider).value;
        final role = session?.role ?? p.role;
        final roles =
            ref.watch(myRolesProvider).value ?? session?.roles ?? const {};
        final others = [
          for (final r in AppRole.values)
            if (r != role && roles[r] != null) (r, roles[r]!),
        ];
        final needsKyc = KycDocType.requiredFor(role).isNotEmpty;
        final customer = role == AppRole.customer;
        final verified = customer
            ? ref.watch(myCodEligibleProvider).value
            : null;
        return RefreshIndicator(
          onRefresh: () async {
            ref
              ..invalidate(myProfileProvider)
              ..invalidate(myRolesProvider)
              ..invalidate(myAddressesProvider)
              ..invalidate(myCodEligibleProvider);
          },
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              _Header(
                profile: p,
                onEditName: () => unawaited(_editName(context, ref, p)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Section(
                      title: 'Account Info',
                      child: Column(
                        children: [
                          _InfoRow(
                            icon: FontAwesomeIcons.phone,
                            label: 'Phone',
                            value: Text(
                              p.phone?.display ?? '—',
                              style: context.bText(
                                13,
                                color: context.colors.s700,
                              ),
                            ),
                          ),
                          _InfoRow(
                            icon: FontAwesomeIcons.idBadge,
                            label: 'Account in this app',
                            value: Text(
                              role.label,
                              key: const Key('profile-role'),
                              style: context.bText(
                                13,
                                weight: FontWeight.w800,
                                color: context.colors.s700,
                              ),
                            ),
                            last: !customer,
                          ),
                          if (customer)
                            _InfoRow(
                              icon: FontAwesomeIcons.shieldHalved,
                              label: 'ID check',
                              value: Tag(
                                switch (verified) {
                                  true => 'Verified',
                                  false => 'Not verified',
                                  null => '…',
                                },
                                background: verified ?? false
                                    ? context.colors.okBg
                                    : context.colors.s100,
                                foreground: verified ?? false
                                    ? context.colors.okText
                                    : context.colors.s600,
                              ),
                              last: true,
                            ),
                        ],
                      ),
                    ),
                    if (others.isNotEmpty) _OtherRoles(others),
                    if (showAddresses) const _Addresses(),
                    if (needsKyc && verified != true)
                      _VerifyCard(
                        customer: customer,
                        onTap: () =>
                            unawaited(context.push(ProfilePaths.documents)),
                      )
                    else if (needsKyc)
                      ProfileLinkRow(
                        icon: FontAwesomeIcons.solidIdCard,
                        title: 'My documents',
                        subtitle: 'ID and selfie checked for cash on delivery',
                        onTap: () =>
                            unawaited(context.push(ProfilePaths.documents)),
                      ),
                    ...extra,
                    const SizedBox(height: 16),
                    const AccountActions(),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.profile, required this.onEditName});

  final Profile profile;
  final VoidCallback onEditName;

  @override
  Widget build(BuildContext context) {
    final name = profile.displayName;
    final initials = (name ?? '?')
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w.characters.first.toUpperCase())
        .join();
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 36, 16, 28),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [BColors.green, BColors.greenDark],
        ),
      ),
      child: Column(
        children: [
          Container(
            width: 80,
            height: 80,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: BColors.orange,
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0x4DFFFFFF), width: 3),
            ),
            child: Text(
              initials.isEmpty ? '?' : initials,
              style: context.bText(
                26,
                weight: FontWeight.w900,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 14),
          InkWell(
            key: const Key('profile-edit-name'),
            borderRadius: BorderRadius.circular(8),
            onTap: onEditName,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      name ?? 'Add your name',
                      overflow: TextOverflow.ellipsis,
                      style: context.bText(
                        20,
                        weight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const FaIcon(
                    FontAwesomeIcons.pen,
                    size: 12,
                    color: Color(0xBFFFFFFF),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            profile.publicId,
            style: context.bText(12, color: const Color(0xBFFFFFFF)),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.child,
    this.trailing,
    super.key,
  });

  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: BCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: context.bText(14, weight: FontWeight.w800),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 6),
          child,
        ],
      ),
    ),
  );
}

/// The other accounts of this number, so a customer sees that the number is
/// also a rider or a merchant, and how each one stands.
class _OtherRoles extends StatelessWidget {
  const _OtherRoles(this.roles);

  final List<(AppRole, AccountStatus)> roles;

  @override
  Widget build(BuildContext context) => _Section(
    key: const Key('profile-other-roles'),
    title: 'This number is also used as',
    child: Column(
      children: [
        for (final (i, (role, status)) in roles.indexed)
          _InfoRow(
            icon: switch (role) {
              AppRole.customer => FontAwesomeIcons.bagShopping,
              AppRole.deliveryRider => FontAwesomeIcons.motorcycle,
              AppRole.merchant => FontAwesomeIcons.store,
              _ => FontAwesomeIcons.userShield,
            },
            label: role.label,
            value: Tag(
              status.label,
              background: switch (status) {
                AccountStatus.active => context.colors.okBg,
                AccountStatus.pendingReview => context.colors.cream,
                _ => context.colors.s100,
              },
              foreground: switch (status) {
                AccountStatus.active => context.colors.okText,
                AccountStatus.pendingReview => context.colors.orangeText,
                AccountStatus.suspended => context.colors.danger,
                AccountStatus.deleted => context.colors.s600,
              },
            ),
            last: i == roles.length - 1,
          ),
      ],
    ),
  );
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.last = false,
  });

  final FaIconData icon;
  final String label;
  final Widget value;
  final bool last;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 12),
    decoration: BoxDecoration(
      border: last
          ? null
          : Border(bottom: BorderSide(color: context.colors.s100)),
    ),
    child: Row(
      children: [
        FaIcon(icon, size: 13, color: context.colors.green),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            label,
            style: context.bText(13, color: context.colors.s500),
          ),
        ),
        value,
      ],
    ),
  );
}

class _Addresses extends ConsumerWidget {
  const _Addresses();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(myAddressesProvider).value ?? const [];
    void manage() => unawaited(context.push(ProfilePaths.addresses));
    return _Section(
      title: 'Addresses',
      trailing: TextButton(onPressed: manage, child: const Text('Manage')),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final a in list.take(3))
            Container(
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: context.colors.s100)),
              ),
              child: Row(
                children: [
                  FaIcon(
                    switch (a.label) {
                      AddressLabel.home => FontAwesomeIcons.house,
                      AddressLabel.work => FontAwesomeIcons.briefcase,
                      AddressLabel.other => FontAwesomeIcons.locationDot,
                    },
                    size: 14,
                    color: context.colors.green,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              a.label.text,
                              style: context.bText(13, weight: FontWeight.w800),
                            ),
                            if (a.isDefault) ...[
                              const SizedBox(width: 6),
                              const Tag('DEFAULT', size: 9),
                            ],
                          ],
                        ),
                        Text(
                          a.oneLine,
                          style: context.bText(11, color: context.colors.s500),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 14),
          ActionButton(
            key: const Key('profile-manage-addresses'),
            label: list.isEmpty ? 'Add an address' : 'Add / Manage Addresses',
            variant: ActionButtonVariant.outline,
            onPressed: () async => manage(),
          ),
        ],
      ),
    );
  }
}

class _VerifyCard extends StatelessWidget {
  const _VerifyCard({required this.customer, required this.onTap});

  final bool customer;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => BCard(
    key: const Key('profile-verify'),
    color: context.colors.okSoft,
    border: context.colors.okLine,
    radius: 18,
    onTap: onTap,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const IconTile(FontAwesomeIcons.solidIdCard, size: 38, iconSize: 16),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                customer ? 'Verify Your Identity' : 'My documents',
                style: context.bText(13, weight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                customer
                    ? 'Send a photo of your ID and take a live selfie once. Then '
                          'you can order with cash on delivery.'
                    : 'First your ID and a live selfie, then your other '
                          'papers. Our staff check them before you can start.',
                style: context.bText(
                  12,
                  color: context.colors.s600,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
        FaIcon(
          FontAwesomeIcons.chevronRight,
          size: 12,
          color: context.colors.s400,
        ),
      ],
    ),
  );
}

/// A tappable row on the profile page (icon, title, one line).
class ProfileLinkRow extends StatelessWidget {
  const ProfileLinkRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    super.key,
  });

  final FaIconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => BCard(
    onTap: onTap,
    child: Row(
      children: [
        IconTile(icon, size: 38, iconSize: 16),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: context.bText(13, weight: FontWeight.w800)),
              Text(
                subtitle,
                style: context.bText(12, color: context.colors.s500),
              ),
            ],
          ),
        ),
        FaIcon(
          FontAwesomeIcons.chevronRight,
          size: 12,
          color: context.colors.s400,
        ),
      ],
    ),
  );
}
