import 'package:byahe_notify/src/alert_sound_io.dart'
    if (dart.library.js_interop) 'package:byahe_notify/src/alert_sound_web.dart'
    as impl;
import 'package:flutter/foundation.dart';

/// Loud "new job / cancelled job" sound while the app is open.
/// Web: three short beeps (Web Audio). Mobile: the system alert sound.
Future<void> playAlert() => impl.playAlert();

/// Beep, "New order, new order", beep: a new order for a store (B365-072).
Future<void> playNewOrder() => impl.playNewOrder();

/// True while the browser blocks sound: it wants one click on the page first.
/// Always false in the mobile apps.
ValueListenable<bool> get alertSoundBlocked => impl.soundBlocked;

/// Looks if the browser blocks sound, before the first order comes.
void checkAlertSound() => impl.checkSound();
