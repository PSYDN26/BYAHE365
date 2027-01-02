import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

@JS('turnstile')
external _Turnstile? get _turnstile;

extension type _Turnstile._(JSObject _) implements JSObject {
  external JSString? render(web.HTMLElement element, JSObject options);
}

/// Renders Cloudflare Turnstile into a platform view. The script is loaded in
/// web/index.html with `render=explicit`.
Widget turnstileView(String siteKey, ValueChanged<String?> onToken) => SizedBox(
  height: 70,
  child: Center(
    child: SizedBox(
      width: 300,
      height: 65,
      child: HtmlElementView.fromTagName(
        tagName: 'div',
        onElementCreated: (element) =>
            unawaited(_render(element as web.HTMLElement, siteKey, onToken)),
      ),
    ),
  ),
);

Future<void> _render(
  web.HTMLElement element,
  String siteKey,
  ValueChanged<String?> onToken,
) async {
  // Wait up to 10 s for the script to load.
  for (var i = 0; i < 50 && _turnstile == null; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }
  final turnstile = _turnstile;
  if (turnstile == null) return;
  final options = JSObject()
    ..setProperty('sitekey'.toJS, siteKey.toJS)
    ..setProperty(
      'callback'.toJS,
      ((JSString token) => onToken(token.toDart)).toJS,
    )
    ..setProperty('expired-callback'.toJS, (() => onToken(null)).toJS)
    ..setProperty('error-callback'.toJS, (() => onToken(null)).toJS);
  turnstile.render(element, options);
}
