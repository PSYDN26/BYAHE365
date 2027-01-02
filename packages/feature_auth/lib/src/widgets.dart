import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Local place photos for the sign-in pages: admin banners
/// (`core.home_banners`, public read) or the bundled photos.
final authSpotsProvider = FutureProvider<List<LocalSpot>>((ref) async {
  if (ref.watch(backendStatusProvider) != BackendStatus.ready) {
    return kSignInSpots;
  }
  final client = ref.watch(supabaseClientProvider);
  try {
    final rows = await client
        .schema('core')
        .from('home_banners')
        .select('title, subtitle, photo_path')
        .order('sort', ascending: true)
        .limit(5);
    final spots = [
      for (final r in rows)
        LocalSpot(
          image: NetworkImage(
            client.storage
                .from('media')
                .getPublicUrl(r['photo_path'] as String),
          ),
          title: r['title'] as String,
          subtitle: r['subtitle'] as String?,
        ),
    ];
    return spots.isEmpty ? kSignInSpots : spots;
  } on Object {
    return kSignInSpots;
  }
});

/// Page of the account screens: local photo, glass sheet or card, outlined
/// logo and word mark, then the form (Sherwin's pictures, 2026-12-30).
class AuthScaffold extends ConsumerWidget {
  const AuthScaffold({
    required this.children,
    this.title,
    this.subtitle,
    this.showBack = true,
    this.solid = false,
    super.key,
  });

  final String? title;
  final String? subtitle;
  final List<Widget> children;
  final bool showBack;

  /// See [GlassPage.solid].
  final bool solid;

  @override
  Widget build(BuildContext context, WidgetRef ref) => GlassPage(
    spots: ref.watch(authSpotsProvider).value ?? kSignInSpots,
    showBack: showBack && Navigator.of(context).canPop(),
    solid: solid,
    child: AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null) ...[
            const SizedBox(height: BSpace.md),
            Text(
              title!,
              textAlign: TextAlign.center,
              style: context.bText(20, weight: FontWeight.w800),
            ),
          ],
          if (subtitle != null) ...[
            const SizedBox(height: BSpace.xs),
            GlassText(subtitle!, size: 14),
          ],
          const SizedBox(height: BSpace.lg),
          ...children,
        ],
      ),
    ),
  );
}

/// Centered body text that stays readable on the see-through card.
class GlassText extends StatelessWidget {
  const GlassText(this.text, {this.size = 12, super.key});

  final String text;
  final double size;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: TextAlign.center,
    style: context.bText(
      size,
      color: GlassScope.text(context, context.colors.s700),
    ),
  );
}

/// Light label above a field, as in the sign-in pictures.
class AuthField extends StatelessWidget {
  const AuthField(this.label, {required this.child, super.key});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        label,
        style: context.bText(
          13,
          color: GlassScope.text(context, context.colors.s700),
        ),
      ),
      const SizedBox(height: 6),
      child,
    ],
  );
}

/// "Question? Link" line under auth forms (link in orange text).
class AuthSwitchLink extends StatelessWidget {
  const AuthSwitchLink({
    required this.question,
    required this.link,
    required this.onTap,
    this.cool = false,
    super.key,
  });

  final String question;
  final String link;
  final VoidCallback onTap;

  /// Teal link instead of orange (Terms and policies).
  final bool cool;

  @override
  Widget build(BuildContext context) {
    final glass = GlassScope.cardOf(context);
    return Padding(
      padding: EdgeInsets.only(top: glass == null ? BSpace.lg : 0),
      child: Center(
        child: TextButton(
          onPressed: onTap,
          child: Text.rich(
            TextSpan(
              text: '$question ',
              style: context.bText(
                13,
                color: glass == null ? context.colors.s500 : BColors.ink,
              ),
              children: [
                TextSpan(
                  text: link,
                  style: context
                      .bText(
                        13,
                        weight: FontWeight.w800,
                        // Orange letters do not read on the see-through card.
                        color: glass ?? false
                            ? (cool ? BColors.sidebarEnd : BColors.ink)
                            : (cool
                                  ? context.colors.green
                                  : context.colors.orangeText),
                      )
                      .copyWith(
                        decoration: glass ?? false
                            ? TextDecoration.underline
                            : null,
                        decorationColor: cool ? BColors.green : BColors.orange,
                        decorationThickness: 2,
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

/// PH mobile number field. Shows +63 and accepts 09.. or 9.. input.
class PhoneField extends StatelessWidget {
  const PhoneField({required this.controller, super.key});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) => AuthField(
    'Mobile number',
    child: TextFormField(
      controller: controller,
      keyboardType: TextInputType.phone,
      autofillHints: const [AutofillHints.telephoneNumber],
      textInputAction: TextInputAction.next,
      decoration: const InputDecoration(
        hintText: '09XX XXX XXXX',
        prefixIcon: Icon(Icons.phone_iphone_rounded, size: 20),
      ),
      validator: (v) => PhoneNumber.tryParse(v ?? '') == null
          ? 'Enter a PH mobile number, like 0917 123 4567.'
          : null,
    ),
  );
}

/// Password field with a show/hide eye.
class PasswordField extends StatefulWidget {
  const PasswordField({
    required this.controller,
    this.label = 'Password',
    this.isNew = false,
    this.onSubmitted,
    super.key,
  });

  final TextEditingController controller;
  final String label;
  final bool isNew;
  final VoidCallback? onSubmitted;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) => AuthField(
    widget.label,
    child: _field(),
  );

  Widget _field() => TextFormField(
    controller: widget.controller,
    obscureText: _hidden,
    autofillHints: [
      if (widget.isNew) AutofillHints.newPassword else AutofillHints.password,
    ],
    onFieldSubmitted: (_) => widget.onSubmitted?.call(),
    decoration: InputDecoration(
      hintText: widget.isNew ? 'At least 8 characters' : 'Enter your password',
      helperText: widget.isNew
          ? 'At least 8 characters, letters and numbers.'
          : null,
      prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20),
      suffixIcon: IconButton(
        tooltip: _hidden ? 'Show password' : 'Hide password',
        icon: Icon(
          _hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
        ),
        onPressed: () => setState(() => _hidden = !_hidden),
      ),
    ),
    validator: (v) => widget.isNew
        ? validatePassword(v ?? '')
        : ((v ?? '').isEmpty ? 'Enter your password.' : null),
  );
}

/// Runs [action] and shows an [AppFailure] message in a snack bar.
Future<bool> runWithMessage(
  BuildContext context,
  Future<void> Function() action,
) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await action();
    return true;
  } on AppFailure catch (f) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(f.message)));
    return false;
  }
}
