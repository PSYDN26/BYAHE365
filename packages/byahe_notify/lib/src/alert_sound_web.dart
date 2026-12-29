import 'dart:js_interop';

import 'package:web/web.dart' as web;

web.AudioContext? _ctx;

Future<void> playAlert() async {
  try {
    // Phones only; Safari has no vibration.
    web.window.navigator.vibrate([400.toJS, 200.toJS, 400.toJS].toJS);
  } on Object catch (_) {}
  try {
    final ctx = _ctx ??= web.AudioContext();
    final start = ctx.currentTime;
    for (var i = 0; i < 3; i++) {
      final osc = ctx.createOscillator()
        ..type = 'square'
        ..frequency.value = 880;
      final gain = ctx.createGain()..gain.value = 0.25;
      osc
        ..connect(gain)
        ..start(start + i * 0.35)
        ..stop(start + i * 0.35 + 0.2);
      gain.connect(ctx.destination);
    }
  } on Object catch (_) {
    // Browsers block sound until the page was clicked once; the blink stays.
  }
}
