import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Shows [child] only after a second sign-in step (authenticator app code,
/// session level aal2). First time: set up the authenticator with a QR code.
///
/// The database checks aal2 again for every sensitive call; this gate only
/// makes the step easy. Used for identity (KYC) reviews.
class MfaGate extends ConsumerStatefulWidget {
  const MfaGate({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<MfaGate> createState() => _MfaGateState();
}

enum _Step { checking, verify, enroll, done, failed }

class _MfaGateState extends ConsumerState<MfaGate> {
  _Step _step = _Step.checking;
  String? _factorId;
  TOTPEnrollment? _enrollment;
  String? _error;
  final _code = TextEditingController();

  GoTrueMFAApi get _mfa => ref.read(supabaseClientProvider).auth.mfa;

  @override
  void initState() {
    super.initState();
    unawaited(_check());
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    setState(() {
      _step = _Step.checking;
      _error = null;
    });
    try {
      final level = _mfa.getAuthenticatorAssuranceLevel();
      if (level.currentLevel == AuthenticatorAssuranceLevels.aal2) {
        setState(() => _step = _Step.done);
        return;
      }
      final factors = await _mfa.listFactors();
      final verified = factors.totp
          .where((f) => f.status == FactorStatus.verified)
          .firstOrNull;
      if (verified != null) {
        setState(() {
          _factorId = verified.id;
          _step = _Step.verify;
        });
        return;
      }
      // Drop half-finished set-ups, then start a new one.
      for (final f in factors.all) {
        if (f.status != FactorStatus.verified) await _mfa.unenroll(f.id);
      }
      // A TOTP factor is named after the email. Phone-only staff get an
      // internal address from the server first (reviewers only).
      final client = ref.read(supabaseClientProvider);
      if ((client.auth.currentUser?.email ?? '').isEmpty) {
        await client.functions.invoke('staff-mfa-prepare');
        await client.auth.refreshSession();
      }
      final e = await _mfa.enroll(
        issuer: 'Byahe365',
        friendlyName: 'Authenticator ${DateTime.now().millisecondsSinceEpoch}',
      );
      setState(() {
        _factorId = e.id;
        _enrollment = e.totp;
        _step = _Step.enroll;
      });
    } on AuthException catch (e) {
      setState(() {
        _error = e.message;
        _step = _Step.failed;
      });
    } on FunctionException catch (e) {
      setState(() {
        _error = e.status == 403
            ? 'Only identity reviewers can set up an authenticator.'
            : 'Could not set up the authenticator. Try again.';
        _step = _Step.failed;
      });
    } on Object {
      setState(() {
        _error = 'Could not reach the server.';
        _step = _Step.failed;
      });
    }
  }

  Future<void> _verify() async {
    final id = _factorId;
    final code = _code.text.replaceAll(RegExp(r'\s'), '');
    if (id == null || code.length != 6) {
      setState(() => _error = 'Type the 6-digit code from the app.');
      return;
    }
    try {
      await _mfa.challengeAndVerify(factorId: id, code: code);
      _code.clear();
      if (mounted) {
        setState(() {
          _error = null;
          _step = _Step.done;
        });
      }
    } on AuthException catch (_) {
      if (mounted) {
        setState(() => _error = 'That code did not work. Try the new one.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_step == _Step.done) return widget.child;
    if (_step == _Step.checking) return const LoadingView();
    if (_step == _Step.failed) {
      return ErrorView(
        message: _error ?? 'Could not check your sign-in.',
        onRetry: _check,
      );
    }
    final enroll = _step == _Step.enroll ? _enrollment : null;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: BCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const IconTile(
                  FontAwesomeIcons.userShield,
                  size: 44,
                  iconSize: 18,
                ),
                const SizedBox(height: 12),
                Text(
                  enroll == null
                      ? 'Confirm it is you'
                      : 'Set up your authenticator',
                  style: context.bText(18, weight: FontWeight.w900),
                ),
                const SizedBox(height: 6),
                Text(
                  enroll == null
                      ? 'Identity documents are private. Type the code from '
                            'your authenticator app.'
                      : 'Identity documents are private, so reviews need a '
                            'second step. Scan this code with Google '
                            'Authenticator, Microsoft Authenticator or a '
                            'similar app, then type the 6-digit code.',
                  style: context.bText(
                    13,
                    color: context.colors.s600,
                    height: 1.5,
                  ),
                ),
                if (enroll != null) ...[
                  const SizedBox(height: 16),
                  Center(
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      color: Colors.white,
                      child: SvgPicture.string(
                        enroll.qrCode,
                        width: 180,
                        height: 180,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Cannot scan? Enter this key in the app:',
                    style: context.bText(12, color: context.colors.s500),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: SelectableText(
                          enroll.secret,
                          style: context.bText(13, weight: FontWeight.w700),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Copy key',
                        onPressed: () => unawaited(
                          Clipboard.setData(ClipboardData(text: enroll.secret)),
                        ),
                        icon: const FaIcon(FontAwesomeIcons.copy, size: 14),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 16),
                FieldLabel(
                  '6-digit code',
                  child: TextField(
                    key: const Key('mfa-code'),
                    controller: _code,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    autofillHints: const [AutofillHints.oneTimeCode],
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onSubmitted: (_) => unawaited(_verify()),
                    decoration: InputDecoration(
                      hintText: '123456',
                      errorText: _error,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                ActionButton(
                  key: const Key('mfa-verify'),
                  label: 'Confirm',
                  onPressed: _verify,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
