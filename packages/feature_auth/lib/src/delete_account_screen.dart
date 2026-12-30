import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_auth/src/auth_redirect.dart';
import 'package:feature_auth/src/closing_card.dart';
import 'package:feature_auth/src/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Page to delete a Byahe365 account or only its rider or merchant role:
/// Profile → Delete account in every app, and `/#/delete-account` on the web
/// (Google Play asks for a public link). Signed out it explains and asks to
/// log in first, to prove the number is theirs.
///
/// What is erased and kept here must match docs/legal/02 Privacy Policy.md
/// section 5 (decision D44).
class DeleteAccountScreen extends ConsumerStatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  ConsumerState<DeleteAccountScreen> createState() =>
      _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends ConsumerState<DeleteAccountScreen> {
  final _password = TextEditingController();
  ClosingScope _scope = ClosingScope.account;
  AccountClosing? _done;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    if (_password.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter your password first.')),
      );
      return;
    }
    AccountClosing? closing;
    final ok = await runWithMessage(context, () async {
      closing = await ref
          .read(authRepositoryProvider)
          .deleteAccount(scope: _scope, password: _password.text);
    });
    if (!mounted) return;
    _password.clear();
    if (ok) {
      ref.invalidate(closingsProvider);
      setState(() {
        _done = closing;
        _scope = ClosingScope.account;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(authSessionProvider).value;
    final signedIn = session != null;
    final closings = signedIn
        ? ref.watch(closingsProvider).value ?? const <AccountClosing>[]
        : const <AccountClosing>[];
    final closing = {for (final c in closings) c.scope};
    // Partner roles that can close alone: another role must stay.
    final roles = session?.roles ?? const <AppRole, AccountStatus>{};
    final open = [
      for (final e in roles.entries)
        if (e.value != AccountStatus.deleted) e.key,
    ];
    final alone = open.length < 2
        ? const <ClosingScope>[]
        : [for (final r in open) ?ClosingScope.ofRole(r)];
    final staff = roles.keys.any((r) => r.isStaff);
    final canPop = signedIn && Navigator.of(context).canPop();
    return AuthScaffold(
      title: 'Delete your account',
      subtitle: 'Byahe365 customer and partner accounts',
      showBack: canPop,
      solid: true,
      children: [
        if (_done case final done?) ...[
          BCard(
            key: const Key('delete-done'),
            color: context.colors.okBg,
            border: context.colors.okBg,
            child: Text(
              done.scope == ClosingScope.account
                  ? 'Your account is closed and you are signed out. We erase '
                        'it on ${done.eraseDate}. To keep it, log in before '
                        'that date.'
                  : 'Your ${closingName(done.scope)} is closed. We erase it '
                        'on ${done.eraseDate}. You can keep it until then.',
              style: context.bText(
                14,
                weight: FontWeight.w700,
                color: context.colors.okText,
              ),
            ),
          ),
          const SizedBox(height: BSpace.lg),
        ],
        if (closings.isNotEmpty) const ClosingCard(all: true),
        if (staff)
          BCard(
            key: const Key('delete-staff'),
            child: Text(
              'Staff accounts are removed by the super admin.',
              style: context.bText(13, color: context.colors.s600, height: 1.5),
            ),
          )
        else if (!closing.contains(ClosingScope.account) &&
            (signedIn || _done == null)) ...[
          if (alone.isNotEmpty) ...[
            for (final s in [...alone, ClosingScope.account])
              _Choice(
                scope: s,
                selected: _scope == s,
                onTap: () => setState(() => _scope = s),
              ),
            const SizedBox(height: BSpace.sm),
          ],
          _WhatHappens(scope: _scope),
          const SizedBox(height: BSpace.lg),
          if (!signedIn) ...[
            Text(
              'Log in with your mobile number and password to prove the '
              'account is yours. You come back here after.',
              style: context.bText(13, color: context.colors.s600, height: 1.5),
            ),
            const SizedBox(height: BSpace.md),
            ActionButton(
              key: const Key('delete-login'),
              label: 'Log in to delete',
              icon: Icons.login_rounded,
              onPressed: () async => context.go(
                '${AuthPaths.signIn}?next=${AuthPaths.deleteAccount}',
              ),
            ),
            const SizedBox(height: BSpace.sm),
            TextButton(
              onPressed: () => context.go(AuthPaths.forgot),
              child: const Text('Forgot your password?'),
            ),
          ] else ...[
            if (session.publicId != null)
              Center(child: Chip(label: Text('Your ID: ${session.publicId}'))),
            const SizedBox(height: BSpace.md),
            PasswordField(
              key: const Key('delete-password'),
              controller: _password,
              label: 'Your password, to confirm',
            ),
            const SizedBox(height: BSpace.md),
            ActionButton(
              key: const Key('delete-confirm'),
              label: switch (_scope) {
                ClosingScope.account => 'Delete my whole account',
                ClosingScope.rider => 'Stop being a rider',
                ClosingScope.merchant => 'Close my store',
              },
              icon: Icons.delete_forever_rounded,
              variant: ActionButtonVariant.danger,
              onPressed: _delete,
            ),
          ],
        ],
        if (signedIn) ...[
          const SizedBox(height: BSpace.sm),
          TextButton(
            onPressed: () => canPop
                ? Navigator.of(context).pop()
                : unawaited(ref.read(authRepositoryProvider).signOut()),
            child: Text(canPop ? 'Back' : 'Log out'),
          ),
        ],
      ],
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.scope,
    required this.selected,
    required this.onTap,
  });

  final ClosingScope scope;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (title, note) = switch (scope) {
      ClosingScope.rider => (
        'Stop being a rider',
        'Your other Byahe365 use stays.',
      ),
      ClosingScope.merchant => (
        'Close my store',
        'Your other Byahe365 use stays.',
      ),
      ClosingScope.account => (
        'Delete my whole account',
        'Customer, rider and merchant use all end.',
      ),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: BSpace.sm),
      child: Semantics(
        button: true,
        selected: selected,
        child: InkWell(
          key: Key('scope-${scope.wire}'),
          onTap: onTap,
          child: BCard(
            border: selected ? context.colors.danger : null,
            child: Row(
              children: [
                Icon(
                  selected
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  color: selected ? context.colors.danger : context.colors.s500,
                ),
                const SizedBox(width: BSpace.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: context.bText(14, weight: FontWeight.w800),
                      ),
                      Text(
                        note,
                        style: context.bText(12, color: context.colors.s500),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WhatHappens extends StatelessWidget {
  const _WhatHappens({required this.scope});

  final ClosingScope scope;

  @override
  Widget build(BuildContext context) {
    final account = scope == ClosingScope.account;
    final rider = scope != ClosingScope.merchant;
    final merchant = scope != ClosingScope.rider;
    final now = switch (scope) {
      ClosingScope.account => [
        'Your account closes and you are signed out',
        'If you have a store, it is hidden and its promotions end',
      ],
      ClosingScope.rider => ['You get no more jobs'],
      ClosingScope.merchant => [
        'Your store is hidden from customers',
        'Its promotions end and do not start again',
      ],
    };
    final erased = [
      if (account) ...[
        'Your name, mobile number and password',
        'Saved addresses, and the exact address on old orders',
        'Customer ID photos',
      ],
      if (scope == ClosingScope.rider) 'Your rider profile and last location',
      if (merchant) 'Store page, menu, pictures and deposit QR, if any',
    ];
    final cash = rider ? ' and rider cash records' : '';
    final nameless = account ? ', without your name' : '';
    final who = switch (scope) {
      ClosingScope.account => 'Rider and merchant',
      ClosingScope.rider => 'Rider',
      ClosingScope.merchant => 'Merchant',
    };
    const bans =
        'If you were banned: the reason and dates, and a scrambled code of '
        'your number and ID, 5 years';
    const uses =
        'How often your number made and deleted an account, with a scrambled '
        'code of the number: 2 years';
    final kept = [
      'Orders$cash: 7 years, for tax$nameless',
      '$who ID photos: 1 year',
      '$who name, number and business details: 2 years, for claims',
      'Order chat: 180 days. Chat photos: 90 days',
      'Support tickets and reports: 2 years after closing',
      bans,
      uses,
    ];
    return BCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _part(context, 'Right away', now),
          _part(context, 'Erased after 30 days', erased),
          _part(context, 'Kept, then erased', kept),
          Text(
            'Finish or cancel open orders first. You can change your mind '
            'within 30 days. After that it cannot be undone.'
            '${rider ? ' If you hold Byahe365 cash as a rider, hand it in: '
                      'we erase your data after that.' : ''}',
            style: context.bText(12, color: context.colors.s500, height: 1.45),
          ),
        ],
      ),
    );
  }

  Widget _part(BuildContext context, String title, List<String> lines) =>
      Padding(
        padding: const EdgeInsets.only(bottom: BSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: context.bText(14, weight: FontWeight.w800)),
            const SizedBox(height: 4),
            for (final l in lines)
              Text(
                '• $l',
                style: context.bText(
                  13,
                  color: context.colors.s600,
                  height: 1.5,
                ),
              ),
          ],
        ),
      );
}
