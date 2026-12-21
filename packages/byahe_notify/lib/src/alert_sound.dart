import 'package:byahe_notify/src/alert_sound_io.dart'
    if (dart.library.js_interop) 'package:byahe_notify/src/alert_sound_web.dart'
    as impl;

/// Loud "new order / new job" sound while the app is open.
/// Web: three short beeps (Web Audio). Mobile: the system alert sound.
Future<void> playAlert() => impl.playAlert();
