import 'dart:ui' show PointerDeviceKind;

import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../widgets/ui.dart';
import 'home.dart';

/// A culture or tourist spot shown on the welcome screen. In the real app the
/// list comes from the server, picked by the user's location (SAMPLE data here).
class LocalSpot {
  final String name, place, photo;
  const LocalSpot(this.name, this.place, this.photo);
}

const sampleSpots = [
  LocalSpot('White Beach', 'Puerto Galera, Oriental Mindoro', 'assets/photos/hero_beach.jpg'),
  LocalSpot('Mt. Halcon', 'Baco, Oriental Mindoro', 'assets/photos/hero_mountain.jpg'),
  LocalSpot('Calapan food trip', 'Calapan City, Oriental Mindoro', 'assets/photos/hero_food.jpg'),
];

/// Welcome screen, white variant, 60-30-10: white ground, teal for the brand
/// and chips, orange only on the main button. The top photo is a culture or
/// tourist spot near the user, swipeable.
class SplashPage extends StatefulWidget {
  final VoidCallback? onLogin;
  final String title, email;
  final List<LocalSpot> spots;
  const SplashPage({super.key, this.onLogin, this.title = 'Your daily journey partner', this.email = 'juan@example.com', this.spots = sampleSpots});
  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> {
  int _spot = 0;
  final _pages = PageController();

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final spots = widget.spots;
    return Scaffold(
      backgroundColor: Colors.white,
      body: LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight),
            child: IntrinsicHeight(
              child: Column(
                children: [
                  // 1. Local photo (the "picture" of the screen)
                  SizedBox(
                    height: (box.maxHeight * 0.46).clamp(280.0, 440.0),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned.fill(
                          child: ClipRRect(
                            borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
                            child: ScrollConfiguration(
                              // Mouse drag too, so the web demo can swipe like a phone.
                              behavior: ScrollConfiguration.of(context)
                                  .copyWith(dragDevices: {PointerDeviceKind.touch, PointerDeviceKind.mouse, PointerDeviceKind.trackpad}),
                              child: PageView.builder(
                                controller: _pages,
                                itemCount: spots.length,
                                onPageChanged: (i) => setState(() => _spot = i),
                                itemBuilder: (_, i) => Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    Image.asset(spots[i].photo, fit: BoxFit.cover),
                                    const DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [Color(0x33000000), Color(0x00000000), Color(0x8C000000)],
                                          stops: [0, 0.4, 1],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: 20,
                          right: 20,
                          bottom: 58,
                          child: IgnorePointer(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                  decoration: BoxDecoration(color: const Color(0x33FFFFFF), borderRadius: BorderRadius.circular(999)),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      fa(FA.locationDot, size: 11, color: Colors.white),
                                      const SizedBox(width: 6),
                                      Text(
                                        'Near you',
                                        style: ts(11, w: w7, color: Colors.white),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  spots[_spot].name,
                                  style: ts(22, w: w8, color: Colors.white),
                                ),
                                Text(spots[_spot].place, style: ts(13, color: const Color(0xD9FFFFFF))),
                              ],
                            ),
                          ),
                        ),
                        Positioned(
                          right: 20,
                          bottom: 62,
                          child: Row(
                            children: [
                              for (var i = 0; i < spots.length; i++)
                                GestureDetector(
                                  onTap: () => _pages.animateToPage(i, duration: const Duration(milliseconds: 300), curve: Curves.easeOut),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 200),
                                    margin: const EdgeInsets.only(left: 5),
                                    width: i == _spot ? 18 : 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      color: i == _spot ? Colors.white : const Color(0x80FFFFFF),
                                      borderRadius: BorderRadius.circular(3),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        // Logo badge overlapping the photo edge
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: -44,
                          child: Center(
                            child: Container(
                              width: 88,
                              height: 88,
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                                boxShadow: const [BoxShadow(color: Color(0x1F000000), blurRadius: 20, offset: Offset(0, 6))],
                              ),
                              child: const LogoMark(56),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 60),
                  // 2. Brand
                  const WordmarkImage(38),
                  const SizedBox(height: 8),
                  Text(widget.title, style: ts(14, color: BColors.s500)),
                  const SizedBox(height: 20),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      for (final c in const [(FA.utensils, 'Food'), (FA.boxOpen, 'Express'), (FA.gift, 'Pasalubong')])
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(color: BColors.mint, borderRadius: BorderRadius.circular(999)),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              fa(c.$1, size: 12, color: BColors.green),
                              const SizedBox(width: 6),
                              Text(
                                c.$2,
                                style: ts(12, w: w7, color: BColors.greenDark),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const Spacer(),
                  // 3. Actions
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 28, 24, 28),
                    child: Column(
                      children: [
                        GreenButton(
                          'Create Account',
                          height: 56,
                          gradient: orangeGrad,
                          onTap: () => Navigator.of(context).push(instant(RegisterPage(onDone: widget.onLogin))),
                        ),
                        const SizedBox(height: 12),
                        GestureDetector(
                          onTap: () => Navigator.of(context).push(instant(LoginPage(onDone: widget.onLogin, email: widget.email))),
                          child: Container(
                            height: 56,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: BColors.green, width: 1.5),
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
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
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
              style: ts(13, w: w8, color: BColors.green),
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
