import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Local place photos for the sign-in pages: admin banners
/// (`core.home_banners`, public read) or the bundled photos.
final authSpotsProvider = FutureProvider<List<LocalSpot>>((ref) async {
  if (ref.watch(backendStatusProvider) != BackendStatus.ready) {
    return kFallbackSpots;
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
    return spots.isEmpty ? kFallbackSpots : spots;
  } on Object {
    return kFallbackSpots;
  }
});

/// Approved teal sign-in layout: local place photo on top, white panel with
/// the brand and form (60 white / 30 teal / 10 orange).
class AuthScaffold extends ConsumerWidget {
  const AuthScaffold({
    required this.title,
    required this.children,
    this.subtitle,
    this.showBack = true,
    super.key,
  });

  final String title;
  final String? subtitle;
  final List<Widget> children;
  final bool showBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final spots = ref.watch(authSpotsProvider).value ?? kFallbackSpots;
    final canPop = showBack && Navigator.of(context).canPop();
    return Scaffold(
      backgroundColor: context.colors.surface,
      body: Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 300,
            child: LocalSpots(spots: spots, background: true),
          ),
          SafeArea(
            bottom: false,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: 52,
                    child: canPop
                        ? const Padding(
                            padding: EdgeInsets.fromLTRB(20, 12, 20, 0),
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: BackSquare(),
                            ),
                          )
                        : null,
                  ),
                  const SizedBox(height: 120),
                  WhitePanel(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                          child: AutofillGroup(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Center(child: BrandLockup()),
                                const SizedBox(height: 28),
                                Text(
                                  title,
                                  textAlign: TextAlign.center,
                                  style: context.bText(
                                    22,
                                    weight: FontWeight.w800,
                                  ),
                                ),
                                if (subtitle != null) ...[
                                  const SizedBox(height: BSpace.sm),
                                  Text(
                                    subtitle!,
                                    textAlign: TextAlign.center,
                                    style: context.bText(
                                      14,
                                      color: context.colors.s500,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 28),
                                ...children,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Question? Link" line under auth forms (link in orange text).
class AuthSwitchLink extends StatelessWidget {
  const AuthSwitchLink({
    required this.question,
    required this.link,
    required this.onTap,
    super.key,
  });

  final String question;
  final String link;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: BSpace.lg),
    child: Center(
      child: TextButton(
        onPressed: onTap,
        child: Text.rich(
          TextSpan(
            text: '$question ',
            style: context.bText(13, color: context.colors.s500),
            children: [
              TextSpan(
                text: link,
                style: context.bText(
                  13,
                  weight: FontWeight.w800,
                  color: context.colors.orangeText,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// PH mobile number field. Shows +63 and accepts 09.. or 9.. input.
class PhoneField extends StatelessWidget {
  const PhoneField({required this.controller, super.key});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) => FieldLabel(
    'Mobile number',
    child: TextFormField(
      controller: controller,
      keyboardType: TextInputType.phone,
      autofillHints: const [AutofillHints.telephoneNumber],
      textInputAction: TextInputAction.next,
      decoration: const InputDecoration(hintText: '09XX XXX XXXX'),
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
  Widget build(BuildContext context) => FieldLabel(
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
      suffixIcon: IconButton(
        tooltip: _hidden ? 'Show password' : 'Hide password',
        icon: Icon(
          _hidden ? Icons.visibility_rounded : Icons.visibility_off_rounded,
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
