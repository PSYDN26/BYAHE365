import 'package:material_ui/material_ui.dart';

/// Not web: no Turnstile.
Widget turnstileView(String siteKey, ValueChanged<String?> onToken) =>
    const SizedBox.shrink();
