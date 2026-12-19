import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:material_ui/material_ui.dart';

/// White page with the logo on top (60 white / 30 teal / 10 orange).
class AuthScaffold extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: showBack
          ? AppBar(backgroundColor: Colors.white, scrolledUnderElevation: 0)
          : null,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(BSpace.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Center(child: LogoMark(size: 64)),
                    const SizedBox(height: BSpace.lg),
                    Text(
                      title,
                      style: text.headlineMedium?.copyWith(fontSize: 24),
                      textAlign: TextAlign.center,
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: BSpace.sm),
                      Text(
                        subtitle!,
                        style: text.bodyMedium?.copyWith(color: BColors.muted),
                        textAlign: TextAlign.center,
                      ),
                    ],
                    const SizedBox(height: BSpace.xl),
                    ...children,
                  ],
                ),
              ),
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
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    keyboardType: TextInputType.phone,
    autofillHints: const [AutofillHints.telephoneNumber],
    textInputAction: TextInputAction.next,
    decoration: const InputDecoration(
      labelText: 'Mobile number',
      hintText: '0917 123 4567',
      prefixIcon: Icon(Icons.phone_iphone_rounded),
    ),
    validator: (v) => PhoneNumber.tryParse(v ?? '') == null
        ? 'Enter a PH mobile number, like 0917 123 4567.'
        : null,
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
  Widget build(BuildContext context) => TextFormField(
    controller: widget.controller,
    obscureText: _hidden,
    autofillHints: [
      if (widget.isNew) AutofillHints.newPassword else AutofillHints.password,
    ],
    onFieldSubmitted: (_) => widget.onSubmitted?.call(),
    decoration: InputDecoration(
      labelText: widget.label,
      helperText: widget.isNew
          ? 'At least 8 characters, letters and numbers.'
          : null,
      prefixIcon: const Icon(Icons.lock_rounded),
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
