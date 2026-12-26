import 'package:flutter/services.dart';

Future<void> playAlert() async {
  for (var i = 0; i < 3; i++) {
    await SystemSound.play(SystemSoundType.alert);
    await HapticFeedback.heavyImpact();
    await Future<void>.delayed(const Duration(milliseconds: 400));
  }
}
