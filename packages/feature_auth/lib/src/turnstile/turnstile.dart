import 'package:feature_auth/src/turnstile/turnstile_stub.dart'
    if (dart.library.js_interop) 'package:feature_auth/src/turnstile/turnstile_web.dart'
    as impl;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

/// Cloudflare Turnstile site key (public). Empty = no check (staging).
const String kTurnstileSiteKey = String.fromEnvironment('TURNSTILE_SITE_KEY');

/// Web builds with a site key must pass Turnstile before an SMS code is sent.
/// Phone apps rely on the server IP and device limits instead.
bool get turnstileRequired => kIsWeb && kTurnstileSiteKey.isNotEmpty;

/// The Turnstile box. Calls [onToken] with a token, or null when it expires.
/// A token works once: give the widget a new key to get a fresh one.
class TurnstileField extends StatelessWidget {
  const TurnstileField({required this.onToken, super.key});

  final ValueChanged<String?> onToken;

  @override
  Widget build(BuildContext context) => turnstileRequired
      ? impl.turnstileView(kTurnstileSiteKey, onToken)
      : const SizedBox.shrink();
}
