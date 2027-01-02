import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../widgets/ui.dart';
import 'home.dart';

/// React SplashPage: dark green gradient, glass logo, service chips, glass CTA card.
class SplashPage extends StatelessWidget {
  final VoidCallback? onLogin;
  final String title, email;
  const SplashPage({
    super.key,
    this.onLogin,
    this.title = 'Your daily journey partner',
    this.email = 'juan@example.com',
  });
  @override
  Widget build(BuildContext context) {
    if (tealPalette) {
      return _WhiteSplash(onLogin: onLogin, title: title, email: email);
    }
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
            Positioned(
              top: -80,
              right: -60,
              child: _circle(300, const Color(0x0AFFFFFF)),
            ),
            Positioned(
              top: 60,
              right: -110,
              child: _circle(180, const Color(0x08FFFFFF)),
            ),
            Positioned(
              bottom: 180,
              left: -60,
              child: _circle(220, BColors.orange.withValues(alpha: 0.08)),
            ),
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
                    if (tealPalette)
                      const BrandWord(46)
                    else
                      Text.rich(
                        const TextSpan(
                          text: 'Byahe',
                          children: [
                            TextSpan(
                              text: '365',
                              style: TextStyle(color: BColors.orange),
                            ),
                          ],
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
                        for (final c in const [
                          (FA.utensils, 'Food'),
                          (FA.boxOpen, 'Express'),
                          (FA.gift, 'Pasalubong'),
                        ])
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0x1AFFFFFF),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: const Color(0x26FFFFFF),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                fa(c.$1, size: 12, color: BColors.orange),
                                const SizedBox(width: 6),
                                Text(
                                  c.$2,
                                  style: ts(
                                    12,
                                    w: w7,
                                    color: const Color(0xD9FFFFFF),
                                  ),
                                ),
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
                              Text(
                                'Get started today',
                                style: ts(20, w: w8, color: Colors.white),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Join thousands of riders across the Philippines',
                                textAlign: TextAlign.center,
                                style: ts(13, color: const Color(0x99FFFFFF)),
                              ),
                              const SizedBox(height: 22),
                              GreenButton(
                                'Create Account',
                                height: 56,
                                gradient: orangeGrad,
                                onTap: () => Navigator.of(
                                  context,
                                ).push(instant(RegisterPage(onDone: onLogin))),
                              ),
                              const SizedBox(height: 12),
                              GestureDetector(
                                onTap: () => Navigator.of(context).push(
                                  instant(
                                    LoginPage(onDone: onLogin, email: email),
                                  ),
                                ),
                                child: Container(
                                  height: 56,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: const Color(0x40FFFFFF),
                                      width: 1.5,
                                    ),
                                  ),
                                  child: Text(
                                    'Sign In',
                                    style: ts(16, w: w8, color: Colors.white),
                                  ),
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
  Widget build(BuildContext context) => tealPalette
      ? Scaffold(
          backgroundColor: Colors.white,
          body: Stack(
            children: [
              const Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 300,
                child: LocalSpots(background: true),
              ),
              SafeArea(
                bottom: false,
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Padding(
                        padding: EdgeInsets.fromLTRB(20, 12, 20, 0),
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: BackBtn(),
                        ),
                      ),
                      const SizedBox(height: 120),
                      WhitePanel(
                        feather: 64,
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 420),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: children,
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
        )
      : Scaffold(
          body: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFF8FAFC), Color(0xFFEEF2F1)],
              ),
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
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x14000000),
                        blurRadius: 40,
                        offset: Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: children,
                  ),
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
    Text(
      title,
      textAlign: TextAlign.center,
      style: ts(22, w: w8),
    ),
    const SizedBox(height: 8),
    Text(
      sub,
      textAlign: TextAlign.center,
      style: ts(14, color: BColors.s500),
    ),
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
          children: [
            TextSpan(
              text: link,
              style: ts(
                13,
                w: w8,
                color: tealPalette ? BColors.orangeText : BColors.green,
              ),
            ),
          ],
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
      const Field(
        label: 'Password',
        hint: 'Enter your password',
        obscure: true,
        initial: 'password',
      ),
      const SizedBox(height: 24),
      GreenButton('Sign In', onTap: () => _enter(context, onDone)),
      _switch(
        "Don't have an account?",
        'Create one',
        () =>
            Navigator.of(context)
                .pushReplacement(instant(RegisterPage(onDone: onDone))),
      ),
    ],
  );
}

class RegisterPage extends StatelessWidget {
  final VoidCallback? onDone;
  const RegisterPage({super.key, this.onDone});
  @override
  Widget build(BuildContext context) => _AuthCard(
    children: [
      _head(
        'Create your account',
        'Join Byahe365 — your daily journey partner',
      ),
      const Field(label: 'Full Name', hint: 'Juan dela Cruz'),
      const SizedBox(height: 14),
      const Field(label: 'Email', hint: 'your@email.com'),
      const SizedBox(height: 14),
      const Field(label: 'Phone (optional)', hint: '09XX XXX XXXX'),
      const SizedBox(height: 14),
      const Field(label: 'Password', hint: 'Min 6 characters', obscure: true),
      const SizedBox(height: 14),
      const Field(
        label: 'Confirm Password',
        hint: 'Re-enter password',
        obscure: true,
      ),
      const SizedBox(height: 24),
      GreenButton('Create Account', onTap: () => _enter(context, onDone)),
      _switch(
        'Already have an account?',
        'Sign in',
        () =>
            Navigator.of(context)
                .pushReplacement(instant(LoginPage(onDone: onDone))),
      ),
    ],
  );
}

void _enter(BuildContext context, VoidCallback? onDone) {
  if (onDone != null) return onDone();
  Navigator.of(context)
      .pushAndRemoveUntil(instant(const HomePage()), (r) => false);
}

// ---------------------------------------------------------------------------
// White sign-in style (Dec 18, teal palette): 60% white, 30% teal, 10% orange.
// The top photo shows culture and tourist spots near the user's location.

/// Sample spots per city. The real app loads them by the user's city (PSGC).
const localSpots = {
  'Calapan City': [
    ('assets/photos/hero_beach.jpg', 'Calapan Bay', 'Sunset by the bay'),
    (
      'assets/photos/hero_mountain.jpg',
      'Mt. Halcon',
      'Highest peak of Mindoro',
    ),
    ('assets/photos/hero_food.jpg', 'Local food', 'Taste of Oriental Mindoro'),
  ],
};

class LocalSpots extends StatefulWidget {
  final double height;
  final bool compact;
  final String city;

  /// Full-screen background: photo on top, fades to white so the form stays readable.
  final bool background;
  const LocalSpots({
    super.key,
    this.height = 300,
    this.compact = false,
    this.city = 'Calapan City',
    this.background = false,
  });
  @override
  State<LocalSpots> createState() => _LocalSpotsState();
}

class _LocalSpotsState extends State<LocalSpots> {
  int i = 0;
  late final _t = Stream.periodic(const Duration(milliseconds: 4500))
      .listen((_) => setState(() => i++));
  @override
  void initState() {
    super.initState();
    _t;
  }

  @override
  void dispose() {
    _t.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final spots = localSpots[widget.city]!;
    final s = spots[i % spots.length];
    if (widget.background) return _bg(spots, s);
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: SizedBox(
        height: widget.height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 800),
              child: SizedBox.expand(
                key: ValueKey(s.$1),
                child: Image.asset(s.$1, fit: BoxFit.cover),
              ),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x00000000),
                    Color(0x00000000),
                    Color(0x99000000),
                  ],
                  stops: [0, 0.45, 1],
                ),
              ),
            ),
            Positioned(
              top: 12,
              left: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    fa(FA.locationDot, size: 10, color: BColors.green),
                    const SizedBox(width: 5),
                    Text(
                      '${widget.city}, Oriental Mindoro',
                      style: ts(11, w: w7, color: BColors.greenDark),
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: 12,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          s.$2,
                          style: ts(
                            widget.compact ? 15 : 20,
                            w: w9,
                            color: Colors.white,
                          ),
                        ),
                        if (!widget.compact)
                          Text(
                            s.$3,
                            style: ts(12, color: const Color(0xD9FFFFFF)),
                          ),
                      ],
                    ),
                  ),
                  for (var k = 0; k < spots.length; k++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      margin: const EdgeInsets.only(left: 4),
                      width: k == i % spots.length ? 16 : 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: k == i % spots.length
                            ? BColors.orange
                            : const Color(0x99FFFFFF),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

extension on _LocalSpotsState {
  Widget _bg(List<(String, String, String)> spots, (String, String, String) s) {
    final cur = i % spots.length;
    return Stack(
      fit: StackFit.expand,
      children: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 900),
          child: SizedBox.expand(
            key: ValueKey(s.$1),
            child: Image.asset(s.$1, fit: BoxFit.cover),
          ),
        ),
        // Dark shade at the top only, for the chip and spot name.
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x66000000), Color(0x00000000)],
              stops: [0, 0.4],
            ),
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          fa(FA.locationDot, size: 10, color: BColors.green),
                          const SizedBox(width: 5),
                          Text(
                            '${widget.city}, Oriental Mindoro',
                            style: ts(11, w: w7, color: BColors.greenDark),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      s.$2,
                      style: ts(22, w: w9, color: Colors.white).copyWith(
                        shadows: const [
                          Shadow(color: Color(0x80000000), blurRadius: 8),
                        ],
                      ),
                    ),
                    Text(
                      s.$3,
                      style: ts(12, w: w6, color: Colors.white).copyWith(
                        shadows: const [
                          Shadow(color: Color(0x80000000), blurRadius: 6),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        for (var k = 0; k < spots.length; k++)
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 300),
                            margin: const EdgeInsets.only(right: 4),
                            width: k == cur ? 16 : 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: k == cur
                                  ? BColors.orange
                                  : const Color(0xCCFFFFFF),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// White panel with a soft fade on its top edge. The brand and form always
/// sit on solid white, so the photo behind can never hide them.
class WhitePanel extends StatelessWidget {
  final Widget child;
  final double feather;
  const WhitePanel({super.key, required this.child, this.feather = 72});
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Container(
        height: feather,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x00FFFFFF), Color(0xB3FFFFFF), Colors.white],
            stops: [0, 0.55, 1],
          ),
        ),
      ),
      ColoredBox(color: Colors.white, child: child),
    ],
  );
}

class _WhiteSplash extends StatelessWidget {
  final VoidCallback? onLogin;
  final String title, email;
  const _WhiteSplash({this.onLogin, required this.title, required this.email});
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    body: LayoutBuilder(
      builder: (context, k) => Stack(
        children: [
          const Positioned.fill(child: LocalSpots(background: true)),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Photo shows through here: soft fade into a see-through white layer.
                Container(
                  height: 56,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x00FFFFFF), Color(0xC7FFFFFF)],
                    ),
                  ),
                ),
                Container(
                  color: const Color(0xC7FFFFFF),
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Column(
                    children: [
                      const LogoMark(56),
                      const SizedBox(height: 12),
                      const BrandWord(38),
                      const SizedBox(height: 6),
                      Text(
                        title,
                        style: ts(14, w: w7, color: BColors.greenDark),
                      ),
                    ],
                  ),
                ),
                Container(
                  height: 28,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xC7FFFFFF), Colors.white],
                    ),
                  ),
                ),
                ColoredBox(
                  color: Colors.white,
                  child: SafeArea(
                    top: false,
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 440),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                alignment: WrapAlignment.center,
                                children: [
                                  for (final c in const [
                                    (FA.utensils, 'Food'),
                                    (FA.boxOpen, 'Express'),
                                    (FA.gift, 'Pasalubong'),
                                  ])
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: BColors.mint,
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          fa(
                                            c.$1,
                                            size: 12,
                                            color: BColors.green,
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            c.$2,
                                            style: ts(
                                              12,
                                              w: w7,
                                              color: BColors.greenDark,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 28),
                              GreenButton(
                                'Create Account',
                                height: 54,
                                gradient: orangeGrad,
                                onTap: () => Navigator.of(
                                  context,
                                ).push(instant(RegisterPage(onDone: onLogin))),
                              ),
                              const SizedBox(height: 10),
                              GestureDetector(
                                onTap: () => Navigator.of(context).push(
                                  instant(
                                    LoginPage(onDone: onLogin, email: email),
                                  ),
                                ),
                                child: Container(
                                  height: 54,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: BColors.green,
                                      width: 1.5,
                                    ),
                                  ),
                                  child: Text(
                                    'Sign In',
                                    style: ts(16, w: w8, color: BColors.green),
                                  ),
                                ),
                              ),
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
        ],
      ),
    ),
  );
}
