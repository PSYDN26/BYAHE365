import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_auth/src/auth_config.dart';
import 'package:feature_auth/src/auth_redirect.dart';
import 'package:feature_auth/src/ban_card.dart';
import 'package:feature_auth/src/closing_card.dart';
import 'package:feature_auth/src/legal/legal_docs.dart';
import 'package:feature_auth/src/legal/legal_screens.dart';
import 'package:feature_auth/src/turnstile/turnstile.dart';
import 'package:feature_auth/src/waiting_room.dart';
import 'package:feature_auth/src/widgets.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

// ---------------------------------------------------------------- Sign in

class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _form = GlobalKey<FormState>();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();

  /// Web only: staff accounts sign in with email.
  bool _staffEmail = false;

  @override
  void dispose() {
    _phone.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final repo = ref.read(authRepositoryProvider);
    if (_staffEmail) {
      final ok = await runWithMessage(
        context,
        () => repo.signInWithEmail(
          email: _email.text,
          password: _password.text,
        ),
      );
      _clearOldErrors(ok);
      return;
    }
    final phone = PhoneNumber.tryParse(_phone.text)!;
    final ok = await runWithMessage(
      context,
      () => repo.signIn(phone: phone, password: _password.text),
    );
    _clearOldErrors(ok);
  }

  /// After a good sign-in, an earlier "wrong password" note must not follow
  /// the person to the home page (Playwright report, Dec 24).
  void _clearOldErrors(bool ok) {
    if (ok && mounted) ScaffoldMessenger.of(context).clearSnackBars();
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(authConfigProvider);
    return AuthScaffold(
      subtitle: 'Log in to your Byahe365 account',
      children: [
        Form(
          key: _form,
          child: Column(
            children: [
              if (_staffEmail)
                AuthField(
                  'Staff email',
                  child: TextFormField(
                    key: const Key('staff-email'),
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    decoration: const InputDecoration(
                      hintText: 'name@company.com',
                      prefixIcon: Icon(Icons.mail_outline_rounded, size: 20),
                    ),
                    validator: (v) =>
                        RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(
                          (v ?? '').trim(),
                        )
                        ? null
                        : 'Enter your staff email.',
                  ),
                )
              else
                PhoneField(controller: _phone),
              const SizedBox(height: BSpace.md),
              PasswordField(controller: _password, onSubmitted: _submit),
            ],
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () => context.push(AuthPaths.forgot),
            child: const Text('Forgot password?'),
          ),
        ),
        const SizedBox(height: BSpace.sm),
        ActionButton(
          label: 'Log in',
          variant: ActionButtonVariant.brand,
          onPressed: _submit,
        ),
        if (config.app == ByaheApp.web)
          Center(
            child: TextButton(
              key: const Key('staff-setup-link'),
              onPressed: () => context.push(AuthPaths.staffSetup),
              child: const Text('First time as staff? Set up your account'),
            ),
          ),
        if (config.app == ByaheApp.web)
          Center(
            child: TextButton(
              key: const Key('staff-email-toggle'),
              onPressed: () => setState(() => _staffEmail = !_staffEmail),
              child: Text(
                _staffEmail
                    ? 'Log in with mobile number'
                    : 'Staff? Log in with email',
              ),
            ),
          ),
        if (config.allowSignUp)
          AuthSwitchLink(
            question: "Don't have an account?",
            link: 'Sign up',
            onTap: () => unawaited(context.push(AuthPaths.signUp)),
          ),
        const LegalLink(),
      ],
    );
  }
}

// ---------------------------------------------------------------- Sign up

class SignUpScreen extends ConsumerStatefulWidget {
  const SignUpScreen({super.key});

  @override
  ConsumerState<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends ConsumerState<SignUpScreen>
    with _Captcha<SignUpScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  bool _agreed = false;
  late final TapGestureRecognizer _termsTap;
  late final TapGestureRecognizer _privacyTap;

  @override
  void initState() {
    super.initState();
    _termsTap = TapGestureRecognizer()
      ..onTap = () => openLegal(context, LegalDoc.terms);
    _privacyTap = TapGestureRecognizer()
      ..onTap = () => openLegal(context, LegalDoc.privacy);
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _password.dispose();
    _termsTap.dispose();
    _privacyTap.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    if (!_agreed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please agree to the Terms and Privacy Policy.'),
        ),
      );
      return;
    }
    if (!_captchaReady()) return;
    final phone = PhoneNumber.tryParse(_phone.text)!;
    final config = ref.read(authConfigProvider);
    final captcha = _spendCaptcha();
    final ok = await runWithMessage(
      context,
      () => ref
          .read(authRepositoryProvider)
          .signUp(
            phone: phone,
            password: _password.text,
            displayName: _name.text,
            signUpAs: config.signUpAs,
            captchaToken: captcha,
          ),
    );
    if (ok && mounted) {
      unawaited(
        context.push(
          Uri(
            path: AuthPaths.otp,
            queryParameters: {'phone': phone.e164, 'purpose': 'signUp'},
          ).toString(),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(authConfigProvider);
    return AuthScaffold(
      title: config.signUpTitle,
      subtitle: config.signUpAs == null
          ? 'We will send an SMS code to check your number.'
          : 'After the SMS code, upload your documents. We review new partners before the first job.',
      children: [
        Form(
          key: _form,
          child: Column(
            children: [
              AuthField(
                'Full name',
                child: TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  autofillHints: const [AutofillHints.name],
                  textInputAction: TextInputAction.next,
                  maxLength: 80,
                  decoration: const InputDecoration(
                    hintText: 'Juan dela Cruz',
                    counterText: '',
                    prefixIcon: Icon(Icons.person_outline_rounded, size: 20),
                  ),
                  validator: (v) =>
                      (v ?? '').trim().isEmpty ? 'Enter your name.' : null,
                ),
              ),
              const SizedBox(height: BSpace.md),
              PhoneField(controller: _phone),
              const SizedBox(height: BSpace.md),
              PasswordField(controller: _password, isNew: true),
            ],
          ),
        ),
        const SizedBox(height: BSpace.md),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Checkbox(
              value: _agreed,
              onChanged: (v) => setState(() => _agreed = v ?? false),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Builder(
                  builder: (context) {
                    final small = context.bText(
                      12,
                      color: GlassScope.text(context, context.colors.muted),
                    );
                    final link = small.copyWith(
                      color: GlassScope.text(context, context.colors.green),
                      fontWeight: FontWeight.w700,
                      decoration: TextDecoration.underline,
                    );
                    return Text.rich(
                      TextSpan(
                        style: small,
                        children: [
                          const TextSpan(
                            text: 'I am 18 or older and I agree to the ',
                          ),
                          TextSpan(
                            text: 'Terms',
                            style: link,
                            recognizer: _termsTap,
                          ),
                          const TextSpan(text: ' and the '),
                          TextSpan(
                            text: 'Privacy Policy',
                            style: link,
                            recognizer: _privacyTap,
                          ),
                          const TextSpan(
                            text: '. Byahe365 uses my data to run my orders, as the Data Privacy Act of 2012 allows.',
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
        _captchaField(),
        const SizedBox(height: BSpace.lg),
        ActionButton(
          label: 'Send SMS code',
          variant: ActionButtonVariant.brand,
          onPressed: _submit,
        ),
        AuthSwitchLink(
          question: 'Already have an account?',
          link: 'Log in',
          onTap: () => context.go(AuthPaths.signIn),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- OTP

class OtpScreen extends ConsumerStatefulWidget {
  const OtpScreen({required this.phone, required this.purpose, super.key});

  final PhoneNumber phone;
  final OtpPurpose purpose;

  @override
  ConsumerState<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends ConsumerState<OtpScreen>
    with _Captcha<OtpScreen> {
  static const _resendAfter = 60;
  final _code = TextEditingController();
  Timer? _timer;
  int _wait = _resendAfter;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _wait = _resendAfter);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_wait <= 1) t.cancel();
      if (mounted) setState(() => _wait--);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final code = _code.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter the 6-digit code.')),
      );
      return;
    }
    final ok = await runWithMessage(
      context,
      () => ref
          .read(authRepositoryProvider)
          .verifyOtp(phone: widget.phone, code: code, purpose: widget.purpose),
    );
    if (ok && mounted && widget.purpose == OtpPurpose.passwordReset) {
      context.go(AuthPaths.newPassword);
    }
    // Sign-up: the session appears and the router moves on by itself.
  }

  Future<void> _resend() async {
    if (!_captchaReady()) return;
    final captcha = _spendCaptcha();
    final ok = await runWithMessage(
      context,
      () => ref
          .read(authRepositoryProvider)
          .resendOtp(
            phone: widget.phone,
            purpose: widget.purpose,
            captchaToken: captcha,
          ),
    );
    if (ok && mounted) _startTimer();
  }

  @override
  Widget build(BuildContext context) => AuthScaffold(
    title: 'Enter the SMS code',
    subtitle: 'We sent a 6-digit code to ${widget.phone.display}.',
    children: [
      TextField(
        controller: _code,
        keyboardType: TextInputType.number,
        autofillHints: const [AutofillHints.oneTimeCode],
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(6),
        ],
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 28,
          letterSpacing: 12,
          fontWeight: FontWeight.w700,
        ),
        decoration: const InputDecoration(hintText: '••••••', counterText: ''),
        onSubmitted: (_) => unawaited(_verify()),
      ),
      const SizedBox(height: BSpace.xl),
      ActionButton(
        label: 'Confirm',
        variant: ActionButtonVariant.brand,
        onPressed: _verify,
      ),
      const SizedBox(height: BSpace.md),
      if (_wait <= 0) _captchaField(),
      Center(
        child: TextButton(
          onPressed: _wait > 0 ? null : () => unawaited(_resend()),
          child: Text(
            _wait > 0 ? 'Send a new code in $_wait s' : 'Send a new code',
          ),
        ),
      ),
      const SizedBox(height: BSpace.sm),
      const GlassText('Never share this code, even with Byahe365 staff.'),
    ],
  );
}

// ---------------------------------------------------------------- Staff set-up

/// First staff sign-in (web): email + one-time set-up code from a super
/// admin, then the person chooses their own password here.
class StaffSetupScreen extends ConsumerStatefulWidget {
  const StaffSetupScreen({super.key});

  @override
  ConsumerState<StaffSetupScreen> createState() => _StaffSetupScreenState();
}

class _StaffSetupScreenState extends ConsumerState<StaffSetupScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _again = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    _again.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    await runWithMessage(
      context,
      () => ref
          .read(authRepositoryProvider)
          .setUpStaff(
            email: _email.text,
            code: _code.text,
            password: _password.text,
          ),
    );
  }

  @override
  Widget build(BuildContext context) => AuthScaffold(
    title: 'Set up your staff account',
    subtitle:
        'Enter your work email and the one-time code from your super admin, '
        'then choose your password.',
    children: [
      Form(
        key: _form,
        child: Column(
          children: [
            TextFormField(
              key: const Key('setup-email'),
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              decoration: const InputDecoration(labelText: 'Work email'),
              validator: (v) =>
                  RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(
                    (v ?? '').trim(),
                  )
                  ? null
                  : 'Enter your work email.',
            ),
            const SizedBox(height: BSpace.md),
            TextFormField(
              key: const Key('setup-code'),
              controller: _code,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Set-up code',
                hintText: 'ABCDE-FGHJK',
              ),
              validator: (v) =>
                  (v ?? '').replaceAll(RegExp('[^A-Za-z0-9]'), '').length == 10
                  ? null
                  : 'The code has 10 letters and numbers.',
            ),
            const SizedBox(height: BSpace.md),
            PasswordField(
              key: const Key('setup-password'),
              controller: _password,
              label: 'New password',
              isNew: true,
            ),
            const SizedBox(height: BSpace.md),
            TextFormField(
              key: const Key('setup-again'),
              controller: _again,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'New password again',
              ),
              validator: (v) =>
                  v == _password.text ? null : 'The passwords do not match.',
              onFieldSubmitted: (_) => unawaited(_submit()),
            ),
          ],
        ),
      ),
      const SizedBox(height: BSpace.xl),
      ActionButton(
        key: const Key('setup-submit'),
        label: 'Save password and log in',
        variant: ActionButtonVariant.brand,
        onPressed: _submit,
      ),
    ],
  );
}

// ---------------------------------------------------------------- Forgot

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen>
    with _Captcha<ForgotPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _phone = TextEditingController();

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    if (!_captchaReady()) return;
    final phone = PhoneNumber.tryParse(_phone.text)!;
    final captcha = _spendCaptcha();
    final ok = await runWithMessage(
      context,
      () => ref
          .read(authRepositoryProvider)
          .requestPasswordReset(phone, captchaToken: captcha),
    );
    if (ok && mounted) {
      unawaited(
        context.push(
          Uri(
            path: AuthPaths.otp,
            queryParameters: {'phone': phone.e164, 'purpose': 'passwordReset'},
          ).toString(),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => AuthScaffold(
    title: 'Forgot password',
    subtitle: 'Enter your number. We will send an SMS code.',
    children: [
      Form(
        key: _form,
        child: PhoneField(controller: _phone),
      ),
      const SizedBox(height: BSpace.lg),
      _captchaField(),
      const SizedBox(height: BSpace.md),
      ActionButton(
        label: 'Send SMS code',
        variant: ActionButtonVariant.brand,
        onPressed: _submit,
      ),
    ],
  );
}

// ---------------------------------------------------------------- New password

class NewPasswordScreen extends ConsumerStatefulWidget {
  const NewPasswordScreen({super.key});

  @override
  ConsumerState<NewPasswordScreen> createState() => _NewPasswordScreenState();
}

class _NewPasswordScreenState extends ConsumerState<NewPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final ok = await runWithMessage(
      context,
      () => ref.read(authRepositoryProvider).setNewPassword(_password.text),
    );
    if (ok && mounted) context.go(AuthPaths.home);
  }

  @override
  Widget build(BuildContext context) => AuthScaffold(
    title: 'Set a new password',
    showBack: false,
    children: [
      Form(
        key: _form,
        child: PasswordField(
          controller: _password,
          label: 'New password',
          isNew: true,
        ),
      ),
      const SizedBox(height: BSpace.xl),
      ActionButton(
        label: 'Save password',
        variant: ActionButtonVariant.brand,
        onPressed: _submit,
      ),
    ],
  );
}

// ---------------------------------------------------------------- Wrong app / pending

/// The account has no role for this app yet. Offers to add it: customer at
/// once, rider or merchant as an application (one number, several roles).
class WrongAppScreen extends ConsumerStatefulWidget {
  const WrongAppScreen({super.key});

  @override
  ConsumerState<WrongAppScreen> createState() => _WrongAppScreenState();
}

class _WrongAppScreenState extends ConsumerState<WrongAppScreen> {
  bool _busy = false;
  String? _error;

  Future<void> _add(AppRole role) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authRepositoryProvider).addRole(role);
    } on AppFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on Object {
      if (mounted) setState(() => _error = const UnexpectedFailure().message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(authSessionProvider).value;
    final app = ref.watch(authConfigProvider).app;
    final staff = session?.roles.keys.any((r) => r.isStaff) ?? false;
    final addable = staff ? null : addableRoleFor(app);
    final (title, subtitle, label) = switch (addable) {
      AppRole.customer => (
        'Use this number as a customer?',
        'This number already has a Byahe365 account. Add the customer role '
            'to order with the same number and password. No code needed.',
        'Add customer account',
      ),
      AppRole.deliveryRider => (
        'Apply as a rider?',
        'This number already has a Byahe365 account. Apply as a rider with '
            'the same number and password. We check your documents first.',
        'Apply as rider',
      ),
      AppRole.merchant => (
        'Apply as a merchant?',
        'This number already has a Byahe365 account. Apply as a merchant '
            'with the same number and password. We check your documents first.',
        'Apply as merchant',
      ),
      _ => (
        'Use the other app',
        staff
            ? 'Staff numbers cannot be used for customer, rider or merchant '
                  'accounts. Please use another number.'
            : 'This account cannot use this app.',
        null,
      ),
    };
    return AuthScaffold(
      title: title,
      subtitle: subtitle,
      showBack: false,
      children: [
        if (_error != null) ...[
          Text(
            _error!,
            key: const Key('wrong-app-error'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          const SizedBox(height: BSpace.md),
        ],
        if (addable != null && label != null) ...[
          ActionButton(
            key: const Key('add-role'),
            label: label,
            variant: ActionButtonVariant.brand,
            onPressed: _busy ? null : () => _add(addable),
          ),
          const SizedBox(height: BSpace.md),
        ],
        ActionButton(
          label: 'Log out',
          variant: ActionButtonVariant.glass,
          onPressed: () => ref.read(authRepositoryProvider).signOut(),
        ),
        const LegalLink(),
      ],
    );
  }
}

/// The role a person may add from [app] (web adds merchant; staff are
/// made by a super admin).
AppRole addableRoleFor(ByaheApp app) => switch (app) {
  ByaheApp.customer => AppRole.customer,
  ByaheApp.partner => AppRole.deliveryRider,
  ByaheApp.web => AppRole.merchant,
};

/// Shown while the account cannot use the app yet.
///
/// The access token carries role and status. It is refreshed when this page
/// opens and when the app comes back to the front, so a new customer or a
/// newly approved partner goes on without logging out.
class PendingScreen extends ConsumerStatefulWidget {
  const PendingScreen({super.key});

  @override
  ConsumerState<PendingScreen> createState() => _PendingScreenState();
}

class _PendingScreenState extends ConsumerState<PendingScreen>
    with WidgetsBindingObserver {
  bool _checking = false;

  /// Looks again every 30 s, so an approval shows without signing out.
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_check());
      unawaited(_resumeUpload());
    });
    _poll = Timer.periodic(
      const Duration(seconds: 30),
      (_) => unawaited(_check()),
    );
  }

  /// Android closed the app while the camera was open for a document: go
  /// back to the documents page, which finishes that upload.
  Future<void> _resumeUpload() async {
    final tag = await PhotoPickMarker.read();
    if (tag == null || !tag.startsWith('kyc:') || !mounted) return;
    unawaited(context.push(AuthPaths.documents));
  }

  @override
  void dispose() {
    _poll?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_check());
  }

  Future<void> _check() async {
    if (_checking || !mounted) return;
    setState(() => _checking = true);
    // The app-wide messenger outlives this page, so the welcome note stays
    // on screen after the router moves on to home.
    final messenger = ScaffoldMessenger.maybeOf(context);
    final before = ref.read(authSessionProvider).value;
    try {
      await ref.read(authRepositoryProvider).refreshSession();
      final app = ref.read(authConfigProvider).app;
      final after = ref.read(authRepositoryProvider).current?.forApp(app);
      if (before?.status == AccountStatus.pendingReview &&
          after != null &&
          after.isActive &&
          after.role != null) {
        messenger?.showSnackBar(
          SnackBar(
            key: const Key('approved-note'),
            duration: const Duration(seconds: 8),
            content: Text(
              'You are approved as ${after.role!.label.toLowerCase()}. '
              'Welcome to Byahe365!',
            ),
          ),
        );
      }
      final role = before?.role;
      if (mounted && role != null && before?.status == after?.status) {
        // Still waiting: show any new review notes on the application.
        refreshApplication(ref, role);
      }
    } on Object {
      // Offline or token revoked: the page stays and the user can retry.
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  bool _allSent(AppRole? role) {
    if (role != AppRole.deliveryRider && role != AppRole.merchant) {
      return false;
    }
    final a = ref.watch(applicationProvider(role!)).value;
    return a != null && a.allSent && !a.anyRejected;
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(authSessionProvider).value;
    // A total ban closes every role.
    final everything =
        session?.roles.values.every((s) => s == AccountStatus.suspended) ??
        true;
    final (title, message) = switch (session?.status) {
      AccountStatus.suspended => (
        switch (session?.role) {
          AppRole.deliveryRider when !everything => 'You are banned as a rider',
          AppRole.merchant when !everything =>
            'You are banned as a store owner',
          _ => 'Your account is banned',
        },
        everything
            ? 'You cannot use Byahe365 with this number.'
            : 'You cannot use this app with this number. Your other Byahe365 '
                  'accounts still work.',
      ),
      AccountStatus.deleted => (
        'You deleted this account',
        'You can still keep it until the date below.',
      ),
      AccountStatus.pendingReview => (
        'We are checking your application',
        'We will send you a message when your account is approved.',
      ),
      _ => (
        'Setting up your account',
        'This takes a few seconds. Tap Check again if it stays here.',
      ),
    };
    return AuthScaffold(
      title: title,
      subtitle: message,
      solid: true,
      showBack: false,
      children: [
        if (session?.publicId != null)
          Center(
            child: Chip(label: Text('Your ID: ${session!.publicId}')),
          ),
        const SizedBox(height: BSpace.lg),
        if (session?.status == AccountStatus.suspended) ...[
          BanCard(role: session?.role),
          const SizedBox(height: BSpace.lg),
        ],
        if (session?.status == AccountStatus.deleted) ...[
          ClosingCard(only: ClosingScope.ofRole(session?.role)),
          const SizedBox(height: BSpace.lg),
        ],
        if (session?.status == AccountStatus.pendingReview &&
            (session?.role == AppRole.deliveryRider ||
                session?.role == AppRole.merchant)) ...[
          WaitingRoom(role: session!.role!),
          const SizedBox(height: BSpace.lg),
        ],
        if (session?.status == AccountStatus.pendingReview) ...[
          // All sent and none sent back: nothing to send, so only offer to
          // look (Dec 23: "Send my documents" stayed after 4 of 4 sent).
          if (_allSent(session?.role))
            ActionButton(
              key: const Key('pending-view-docs'),
              label: 'View my documents',
              icon: Icons.folder_open_rounded,
              variant: ActionButtonVariant.glass,
              onPressed: () async => context.push(AuthPaths.documents),
            )
          else
            ActionButton(
              key: const Key('pending-send-docs'),
              label: 'Send my documents',
              icon: Icons.upload_file_rounded,
              onPressed: () async => context.push(AuthPaths.documents),
            ),
          const SizedBox(height: BSpace.md),
        ],
        ActionButton(
          key: const Key('pending-check-again'),
          label: 'Check again',
          icon: Icons.refresh_rounded,
          variant: ActionButtonVariant.glass,
          onPressed: _checking ? null : _check,
        ),
        const SizedBox(height: BSpace.md),
        TextButton(
          onPressed: () => ref.read(authRepositoryProvider).signOut(),
          child: const Text('Log out'),
        ),
        const LegalLink(),
      ],
    );
  }
}

/// Turnstile state for screens that send an SMS code (web only).
mixin _Captcha<T extends StatefulWidget> on State<T> {
  String? _captcha;
  int _captchaRound = 0;

  /// False (with a message) when web still needs the security check.
  bool _captchaReady() {
    if (!turnstileRequired || _captcha != null) return true;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Please complete the security check.')),
    );
    return false;
  }

  /// A token works once. Show a fresh box after each try.
  String? _spendCaptcha() {
    final token = _captcha;
    if (turnstileRequired) {
      setState(() {
        _captcha = null;
        _captchaRound++;
      });
    }
    return token;
  }

  Widget _captchaField() => TurnstileField(
    key: ValueKey(_captchaRound),
    onToken: (t) => setState(() => _captcha = t),
  );
}
