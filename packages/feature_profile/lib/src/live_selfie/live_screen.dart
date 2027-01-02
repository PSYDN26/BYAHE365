import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:screen_brightness/screen_brightness.dart';

/// The phone screen as a lamp for the color step (tests fake it).
abstract class LiveScreen {
  /// Full brightness, without the status bar and the buttons of the phone.
  Future<void> light();

  /// Back to what the person had.
  Future<void> restore();
}

/// Only our own app gets brighter, so no permission is needed. A web page
/// can't change the brightness: the page asks the person to turn it up.
class DeviceLiveScreen implements LiveScreen {
  bool _on = false;

  @override
  Future<void> light() async {
    if (kIsWeb) return;
    _on = true;
    try {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      await ScreenBrightness.instance.setApplicationScreenBrightness(1);
    } on Object {
      // The check goes on with the brightness that the person has.
    }
  }

  @override
  Future<void> restore() async {
    if (!_on) return;
    _on = false;
    try {
      await ScreenBrightness.instance.resetApplicationScreenBrightness();
    } on Object {
      // It also goes back when the app closes.
    }
    await SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.manual,
      overlays: SystemUiOverlay.values,
    );
  }
}
