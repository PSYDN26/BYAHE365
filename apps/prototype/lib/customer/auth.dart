import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../widgets/ui.dart';
import 'home.dart';

/// React SplashPage: dark green gradient, glass logo, service chips, glass CTA card.
class SplashPage extends StatelessWidget {
  final VoidCallback? onLogin;
  final String title, email;
  const SplashPage({super.key, this.onLogin, this.title = 'Your daily journey partner', this.email = 'juan@example.com'});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment(-0.3, -1),
            end: Alignment(0.3, 1),
            colors: [BColors.green, Color(0xFF033D35), Color(0xFF02241F)],
            stops: [0, 0.55, 1],
          ),
        ),
        child: Stack(
          children: [
            Positioned(top: -80, right: -60, child: _circle(300, const Color(0x0AFFFFFF))),
            Positioned(top: 60, right: -110, child: _circle(180, const Color(0x08FFFFFF))),
            Positioned(bottom: 180, left: -60, child: _circle(220, BColors.orange.withValues(alpha: 0.08))),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    const Spacer(flex: 2),
                    Container(
                      width: 96,
                      height: 96,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0x1AFFFFFF),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: const Color(0x26FFFFFF)),
                      ),
                      child: const LogoMark(66, white: true),
                    ),
                    const SizedBox(height: 14),
                    Text.rich(
                      const TextSpan(
                        text: 'Byahe',
                        children: [TextSpan(text: '365', style: TextStyle(color: BColors.orange))],
                      ),
                      style: ts(42, w: w9, color: Colors.white, ls: -1),
                    ),
                    const SizedBox(height: 4),
                    Text(title, style: ts(14, color: const Color(0xA6FFFFFF))),
                    const SizedBox(height: 24),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        for (final c in const [(FA.carSide, 'Rides'), (FA.utensils, 'Food'), (FA.basketShopping, 'Mart'), (FA.receipt, 'Bills')])
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            decoration: BoxDecoration(
                              color: const Color(0x1AFFFFFF),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: const Color(0x26FFFFFF)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                fa(c.$1, size: 12, color: BColors.orange),
                                const SizedBox(width: 6),
                                Text(c.$2, style: ts(12, w: w7, color: const Color(0xD9FFFFFF))),
                              ],
                            ),
                          ),
                      ],
                    ),
                    const Spacer(flex: 3),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: BackdropFilter(
                        filter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                        child: Container(
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            color: const Color(0x12FFFFFF),
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: const Color(0x1FFFFFFF)),
                          ),
                          child: Column(
                            children: [
                              Text('Get started today', style: ts(20, w: w8, color: Colors.white)),
                              const SizedBox(height: 8),
                              Text('Join thousands of riders across the Philippines', textAlign: TextAlign.center, style: ts(13, color: const Color(0x99FFFFFF))),
                              const SizedBox(height: 22),
                              GreenButton(
                                'Create Account',
                                height: 56,
                                gradient: orangeGrad,
                                onTap: () => Navigator.of(context).push(instant(RegisterPage(onDone: onLogin))),
                              ),
                              const SizedBox(height: 12),
                              GestureDetector(
                                onTap: () => Navigator.of(context).push(instant(LoginPage(onDone: onLogin, email: email))),
                                child: Container(
                                  height: 56,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: const Color(0x40FFFFFF), width: 1.5),
                                  ),
                                  child: Text('Sign In', style: ts(16, w: w8, color: Colors.white)),
                                ),
                              ),
                            ],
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
      ),
    );
  }

  Widget _circle(double s, Color c) => Container(
    width: s,
    height: s,
    decoration: BoxDecoration(color: c, shape: BoxShape.circle),
  );
}

class _AuthCard extends StatelessWidget {
  final List<Widget> children;
  const _AuthCard({required this.children});
  @override
  Widget build(BuildContext context) => Scaffold(
    body: Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFF8FAFC), Color(0xFFEEF2F1)]),
      ),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 400),
            padding: const EdgeInsets.fromLTRB(32, 40, 32, 40),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 40, offset: Offset(0, 8))],
            ),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
        ),
      ),
    ),
  );
}

Widget _head(String title, String sub) => Column(
  children: [
    const Center(child: Wordmark(logo: 40, text: 24)),
    const SizedBox(height: 28),
    Text(title, textAlign: TextAlign.center, style: ts(22, w: w8)),
    const SizedBox(height: 8),
    Text(sub, textAlign: TextAlign.center, style: ts(14, color: BColors.s500)),
    const SizedBox(height: 28),
  ],
);

Widget _switch(String q, String link, VoidCallback onTap) => Padding(
  padding: const EdgeInsets.only(top: 20),
  child: Center(
    child: GestureDetector(
      onTap: onTap,
      child: Text.rich(
        TextSpan(
          text: '$q ',
          children: [TextSpan(text: link, style: ts(13, w: w8, color: BColors.green))],
        ),
        style: ts(13, color: BColors.s500),
      ),
    ),
  ),
);

/// React LoginPage (email + password, own login only: no social sign-in).
class LoginPage extends StatelessWidget {
  final VoidCallback? onDone;
  final String email;
  const LoginPage({super.key, this.onDone, this.email = 'juan@example.com'});
  @override
  Widget build(BuildContext context) => _AuthCard(
    children: [
      _head('Welcome back', 'Sign in to your Byahe365 account'),
      Field(label: 'Email', hint: 'your@email.com', initial: email),
      const SizedBox(height: 16),
      const Field(label: 'Password', hint: 'Enter your password', obscure: true, initial: 'password'),
      const SizedBox(height: 24),
      GreenButton('Sign In', onTap: () => _enter(context, onDone)),
      _switch("Don't have an account?", 'Create one', () => Navigator.of(context).pushReplacement(instant(RegisterPage(onDone: onDone)))),
    ],
  );
}

class RegisterPage extends StatelessWidget {
  final VoidCallback? onDone;
  const RegisterPage({super.key, this.onDone});
  @override
  Widget build(BuildContext context) => _AuthCard(
    children: [
      _head('Create your account', 'Join Byahe365 — your daily journey partner'),
      const Field(label: 'Full Name', hint: 'Juan dela Cruz'),
      const SizedBox(height: 14),
      const Field(label: 'Email', hint: 'your@email.com'),
      const SizedBox(height: 14),
      const Field(label: 'Phone (optional)', hint: '09XX XXX XXXX'),
      const SizedBox(height: 14),
      const Field(label: 'Password', hint: 'Min 6 characters', obscure: true),
      const SizedBox(height: 14),
      const Field(label: 'Confirm Password', hint: 'Re-enter password', obscure: true),
      const SizedBox(height: 24),
      GreenButton('Create Account', onTap: () => _enter(context, onDone)),
      _switch('Already have an account?', 'Sign in', () => Navigator.of(context).pushReplacement(instant(LoginPage(onDone: onDone)))),
    ],
  );
}

void _enter(BuildContext context, VoidCallback? onDone) {
  if (onDone != null) return onDone();
  Navigator.of(context).pushAndRemoveUntil(instant(const HomePage()), (r) => false);
}
