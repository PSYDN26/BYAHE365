import 'dart:async';

import 'package:byahe_notify/src/alert_sound.dart';
import 'package:byahe_notify/src/call_permission_io.dart'
    if (dart.library.js_interop) 'package:byahe_notify/src/call_permission_web.dart'
    as browser;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A call the person answered from the notification or the ring screen.
typedef OpenedCall = ({String callId, bool answer});

/// Something that can stop calls from ringing.
enum CallBlock {
  notifications,
  microphone,

  /// Android 14+: ring over the lock screen.
  fullScreen,

  /// Xiaomi, Oppo, Vivo and others stop closed apps. Android cannot tell us
  /// if it is allowed, so the person confirms it once.
  autostart,
}

/// Ringing for in-app calls (B365-066). On Android the native side
/// (`android/`, ByaheCallsPlugin) also rings while the app is closed. Browsers
/// and iPhone ring here only while the app is open; when closed they show the
/// push alert.
class CallAlerts {
  CallAlerts() {
    if (!_native) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'opened') _opened.add(null);
    });
  }

  static const _channel = MethodChannel('byahe_notify/calls');
  static bool get _native =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  final _opened = StreamController<void>.broadcast();
  Timer? _loop;

  /// Fires when a call was answered while the app was already running.
  Stream<void> get opened => _opened.stream;

  /// Lets the phone decline a call without opening the app.
  Future<void> configure({required String url, required String key}) =>
      _call('configure', {'url': url, 'key': key});

  /// The answered call, once.
  Future<OpenedCall?> takeOpened() async {
    if (!_native) return null;
    final m = await _guard(
      () => _channel.invokeMapMethod<String, Object?>('takeOpened'),
    );
    final id = m?['call_id'];
    return id is String ? (callId: id, answer: m?['answer'] == true) : null;
  }

  Future<void> startRing() async {
    if (_native) return _call('startRing');
    _loop?.cancel();
    _loop = Timer.periodic(
      const Duration(seconds: 2),
      (_) => unawaited(playAlert()),
    );
    unawaited(playAlert());
  }

  Future<void> stopRing() async {
    _loop?.cancel();
    _loop = null;
    await _call('stopRing');
  }

  /// The call is over: the lock screen covers the app again.
  Future<void> callDone() => _call('callDone');

  /// What the person still has to allow, most important first.
  Future<List<CallBlock>> blocks() async {
    if (kIsWeb) {
      return [if (!browser.notificationsAllowed()) CallBlock.notifications];
    }
    if (!_native) return const [];
    final m = await _guard(
      () => _channel.invokeMapMethod<String, Object?>('status'),
    );
    if (m == null) return const [];
    return [
      if (m['notifications'] == false) CallBlock.notifications,
      if (m['microphone'] == false) CallBlock.microphone,
      if (m['fullScreen'] == false) CallBlock.fullScreen,
      if (m['autostartBrand'] == true) CallBlock.autostart,
    ];
  }

  /// Asks for it, or opens the settings page where the person allows it.
  Future<void> fix(CallBlock block) async {
    if (kIsWeb) return browser.askNotifications();
    await (block == CallBlock.microphone
        ? _call('askMicrophone')
        : _call('openSettings', block.name));
  }

  Future<void> _call(String method, [Object? args]) async {
    if (_native) {
      await _guard(() => _channel.invokeMethod<void>(method, args));
    }
  }

  /// Ringing is a helper: a missing native side never breaks the call.
  static Future<T?> _guard<T>(Future<T?> Function() run) async {
    try {
      return await run();
    } on MissingPluginException {
      return null;
    } on PlatformException catch (e, s) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: e, stack: s, library: 'byahe_notify'),
      );
      return null;
    }
  }

  void dispose() {
    _loop?.cancel();
    unawaited(_opened.close());
  }
}

final callAlertsProvider = Provider<CallAlerts>((ref) {
  final alerts = CallAlerts();
  ref.onDispose(alerts.dispose);
  return alerts;
});
