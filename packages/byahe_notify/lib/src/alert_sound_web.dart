import 'dart:async';
import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:web/web.dart' as web;

web.AudioContext? _ctx;
web.AudioBuffer? _newOrder;
web.AudioBufferSourceNode? _playing;

final soundBlocked = ValueNotifier<bool>(false);

/// The audio output, or null while the browser blocks sound. Browsers allow
/// it after one click on the page; a sound started before that would play late.
Future<web.AudioContext?> _open() async {
  final ctx = _ctx ??= web.AudioContext();
  if (ctx.state != 'running') {
    // Before a click this never answers, so do not wait long for it.
    await ctx.resume().toDart.timeout(
      const Duration(milliseconds: 300),
      onTimeout: () => null,
    );
  }
  soundBlocked.value = ctx.state != 'running';
  return soundBlocked.value ? null : ctx;
}

void checkSound() => unawaited(_quiet(_open));

Future<void> _quiet(Future<void> Function() run) async {
  try {
    await run();
  } on Object catch (_) {
    // No sound here; the blinking order stays.
  }
}

void _vibrate() {
  try {
    // Phones only; Safari has no vibration.
    web.window.navigator.vibrate([400.toJS, 200.toJS, 400.toJS].toJS);
  } on Object catch (_) {}
}

Future<void> playAlert() async {
  _vibrate();
  await _quiet(() async {
    final ctx = await _open();
    if (ctx == null) return;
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
  });
}

Future<void> playNewOrder() async {
  // The page and a push can ask at the same time: say it once.
  if (_playing != null) return;
  _vibrate();
  try {
    final ctx = await _open();
    if (ctx == null || _playing != null) return;
    final buffer = _newOrder ??= await _load(ctx);
    // Another call may have started while the file loaded.
    if (_playing != null) return;
    _playing = ctx.createBufferSource()
      ..buffer = buffer
      ..onended = ((web.Event _) => _playing = null).toJS
      ..connect(ctx.destination)
      ..start();
  } on Object catch (_) {
    _playing = null;
    await playAlert();
  }
}

Future<web.AudioBuffer> _load(web.AudioContext ctx) async {
  final data = await rootBundle.load(
    'packages/byahe_notify/assets/sounds/new_order.mp3',
  );
  final bytes = Uint8List.sublistView(data);
  // A copy: the browser takes the memory away when it decodes.
  final copy = Uint8List.fromList(bytes).buffer.toJS;
  return ctx.decodeAudioData(copy).toDart;
}
