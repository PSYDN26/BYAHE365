import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const _channel = MethodChannel('byahe_notify/calls');

final soundBlocked = ValueNotifier<bool>(false);

void checkSound() {}

Future<void> playAlert() async {
  for (var i = 0; i < 3; i++) {
    await SystemSound.play(SystemSoundType.alert);
    await HapticFeedback.heavyImpact();
    await Future<void>.delayed(const Duration(milliseconds: 400));
  }
}

Future<void> playNewOrder() async {
  if (defaultTargetPlatform != TargetPlatform.android) return playAlert();
  try {
    await _channel.invokeMethod<void>('newOrder');
    await HapticFeedback.heavyImpact();
  } on MissingPluginException {
    await playAlert();
  }
}
