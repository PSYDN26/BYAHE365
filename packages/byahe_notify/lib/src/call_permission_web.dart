import 'dart:js_interop';

import 'package:web/web.dart' as web;

bool notificationsAllowed() {
  try {
    return web.Notification.permission == 'granted';
  } on Object catch (_) {
    return true; // This browser has no notifications: nothing to allow.
  }
}

/// Browsers show the question only after a click, and never again once the
/// person blocked it.
Future<void> askNotifications() async {
  try {
    await web.Notification.requestPermission().toDart;
  } on Object catch (_) {}
}
