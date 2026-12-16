import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../widgets/common.dart';

/// Login screen used by both mobile apps. Each app accepts only its own role.
class LoginScreen extends StatefulWidget {
  final String appName;
  final String roleNote;
  final VoidCallback onLogin;
  final bool partner;
  const LoginScreen({super.key, required this.appName, required this.roleNote, required this.onLogin, this.partner = false});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool register = false;
  bool showWrongRole = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const SizedBox(height: 24),
            Row(
              children: [
                const Logo(size: 44),
                if (widget.partner) ...[const SizedBox(width: 8), const Pill('Partner', bg: BColors.cream, fg: BColors.orangeText)],
              ],
            ),
            const SizedBox(height: 28),
            Text(register ? 'Create your account' : 'Welcome back', style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 6),
            Text(widget.roleNote, style: const TextStyle(color: BColors.muted)),
            const SizedBox(height: 24),
            if (register) ...[const TextField(decoration: InputDecoration(labelText: 'Full name')), const SizedBox(height: 12)],
            const TextField(
              decoration: InputDecoration(labelText: 'Mobile number or email', hintText: '09XX XXX XXXX'),
            ),
            const SizedBox(height: 12),
            const TextField(obscureText: true, decoration: InputDecoration(labelText: 'Password')),
            if (showWrongRole) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: const Color(0xFFFEF3F2), borderRadius: BorderRadius.circular(12)),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline, color: BColors.danger),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        widget.partner ? 'This account is for the Byahe365 customer app.' : 'This account is for the web app (partners.byahe365.com).',
                        style: const TextStyle(color: BColors.danger, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(onPressed: widget.onLogin, child: Text(register ? 'Sign up' : 'Log in')),
            const SizedBox(height: 10),
            TextButton(
              onPressed: () => setState(() => register = !register),
              child: Text(register ? 'I have an account. Log in' : (widget.partner ? 'Apply as a rider' : 'New here? Create an account')),
            ),
            const SizedBox(height: 24),
            const Divider(),
            const SizedBox(height: 12),
            const Text(
              'Prototype only',
              style: TextStyle(fontWeight: FontWeight.w700, color: BColors.muted, fontSize: 12),
            ),
            TextButton(onPressed: () => setState(() => showWrongRole = !showWrongRole), child: const Text('Show the "wrong app" message')),
            const SizedBox(height: 8),
            const Text(
              'Login uses Byahe365 accounts only (no Google or Facebook), so Apple does not require Sign in with Apple.',
              style: TextStyle(fontSize: 12, color: BColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}
