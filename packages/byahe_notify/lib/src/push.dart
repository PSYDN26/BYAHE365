import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Public Firebase app values from `--dart-define-from-file=env/<stage>.json`.
/// They are not secrets (they ship inside every app).
@immutable
class PushConfig {
  const PushConfig({
    required this.apiKey,
    required this.projectId,
    required this.senderId,
    required this.appIdAndroid,
    required this.appIdIos,
    required this.appIdWeb,
    required this.vapidKey,
    this.appIdAndroidPartner = '',
    this.appIdIosPartner = '',
  });

  factory PushConfig.fromDefines() => const PushConfig(
    apiKey: String.fromEnvironment('FIREBASE_API_KEY'),
    projectId: String.fromEnvironment('FIREBASE_PROJECT_ID'),
    senderId: String.fromEnvironment('FIREBASE_SENDER_ID'),
    appIdAndroid: String.fromEnvironment('FIREBASE_APP_ID_ANDROID'),
    appIdIos: String.fromEnvironment('FIREBASE_APP_ID_IOS'),
    appIdWeb: String.fromEnvironment('FIREBASE_APP_ID_WEB'),
    vapidKey: String.fromEnvironment('FIREBASE_VAPID_KEY'),
    // ignore: avoid_redundant_argument_values, empty until set in env.
    appIdAndroidPartner: String.fromEnvironment(
      'FIREBASE_APP_ID_ANDROID_PARTNER',
    ),
    // ignore: avoid_redundant_argument_values, empty until set in env.
    appIdIosPartner: String.fromEnvironment('FIREBASE_APP_ID_IOS_PARTNER'),
  );

  final String apiKey;
  final String projectId;
  final String senderId;
  final String appIdAndroid;
  final String appIdIos;
  final String appIdWeb;
  final String vapidKey;

  /// The Rider (Partner) app is its own Firebase app (com.byahe365.partner).
  final String appIdAndroidPartner;
  final String appIdIosPartner;

  String get appId => appIdFor(PushApp.customer);

  /// The Firebase app id for [app] on this platform.
  String appIdFor(PushApp app, {TargetPlatform? platform, bool web = kIsWeb}) {
    if (web) return appIdWeb;
    final ios = (platform ?? defaultTargetPlatform) == TargetPlatform.iOS;
    if (app == PushApp.partner) {
      return ios ? appIdIosPartner : appIdAndroidPartner;
    }
    return ios ? appIdIos : appIdAndroid;
  }

  bool get isSet => isSetFor(PushApp.customer);

  bool isSetFor(PushApp app) =>
      apiKey.isNotEmpty && projectId.isNotEmpty && appIdFor(app).isNotEmpty;

  FirebaseOptions get options => optionsFor(PushApp.customer);

  FirebaseOptions optionsFor(PushApp app) => FirebaseOptions(
    apiKey: apiKey,
    appId: appIdFor(app),
    messagingSenderId: senderId,
    projectId: projectId,
  );
}

/// A message that arrived while the app was open, or one the user tapped.
@immutable
class PushMessage {
  const PushMessage({
    required this.title,
    required this.body,
    required this.data,
    required this.tapped,
  });

  final String title;
  final String body;
  final Map<String, String> data;

  /// True when the person opened the app from the notification.
  final bool tapped;

  String? get orderId => data['order_id'];
  bool get isChat => data['type'] == 'chat';

  /// Rings through `IncomingCallWatcher` while the app is open (B365-066).
  bool get isCall => data['type'] == 'call';

  /// A free job: the rider takes it on the Jobs tab (B365-054).
  bool get isNewJob => data['job'] == 'new';
}

/// Which app registers the device token (`customer`, `partner`, `web`).
enum PushApp { customer, partner, web }

class PushService {
  PushService(this._client, this._config, this._app);

  final SupabaseClient _client;
  final PushConfig _config;
  final PushApp _app;
  final _messages = StreamController<PushMessage>.broadcast();
  final _subs = <StreamSubscription<Object?>>[];
  bool _started = false;

  Stream<PushMessage> get messages => _messages.stream;

  /// Safe to call many times (after each sign-in). Does nothing without
  /// Firebase values, so test builds work before the Firebase project exists.
  Future<void> start() async {
    if (!_config.isSetFor(_app) || _client.auth.currentUser == null) return;
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(options: _config.optionsFor(_app));
      }
      final fm = FirebaseMessaging.instance;
      final perm = await fm.requestPermission();
      // Denied, or the browser hasn't asked yet: a normal choice, not an
      // error. Push stays off until the person allows it.
      if (perm.authorizationStatus != AuthorizationStatus.authorized &&
          perm.authorizationStatus != AuthorizationStatus.provisional) {
        return;
      }
      // ignore: deprecated_member_use, the FID API needs a native opt-in; token API still works.
      final token = await fm.getToken(
        vapidKey: kIsWeb && _config.vapidKey.isNotEmpty
            ? _config.vapidKey
            : null,
      );
      if (token != null) await _register(token);
      if (_started) return;
      _started = true;
      _subs
        // ignore: deprecated_member_use, see getToken above.
        ..add(fm.onTokenRefresh.listen((t) => unawaited(_register(t))))
        ..add(
          FirebaseMessaging.onMessage.listen((m) => _emit(m, tapped: false)),
        )
        ..add(
          FirebaseMessaging.onMessageOpenedApp.listen(
            (m) => _emit(m, tapped: true),
          ),
        );
      final first = await fm.getInitialMessage();
      if (first != null) _emit(first, tapped: true);
    } on FirebaseException catch (e) {
      // Blocked notifications are the person's choice, not a crash.
      if (e.code.startsWith('permission-')) return;
      FlutterError.reportError(
        FlutterErrorDetails(exception: e, library: 'byahe_notify'),
      );
    } on Object catch (e, s) {
      // Push is a helper, never a blocker: report and carry on.
      FlutterError.reportError(
        FlutterErrorDetails(exception: e, stack: s, library: 'byahe_notify'),
      );
    }
  }

  /// Call before sign-out so this device stops getting the old account's alerts.
  Future<void> stop() async {
    if (!_config.isSetFor(_app) || Firebase.apps.isEmpty) return;
    try {
      // ignore: deprecated_member_use, see start().
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) {
        await _client
            .schema('core')
            .from('device_tokens')
            .delete()
            .eq('token', token);
      }
    } on Object catch (_) {
      // Best effort.
    }
  }

  Future<void> _register(String token) => _client
      .schema('core')
      .rpc<void>(
        'register_device',
        params: {
          'p_token': token,
          'p_platform': kIsWeb
              ? 'web'
              : defaultTargetPlatform == TargetPlatform.iOS
              ? 'ios'
              : 'android',
          'p_app': _app.name,
        },
      );

  void _emit(RemoteMessage m, {required bool tapped}) => _messages.add(
    PushMessage(
      title: m.notification?.title ?? '',
      body: m.notification?.body ?? '',
      data: {for (final e in m.data.entries) e.key: '${e.value}'},
      tapped: tapped,
    ),
  );

  Future<void> dispose() async {
    for (final s in _subs) {
      await s.cancel();
    }
    await _messages.close();
  }
}

/// Apps override this with their [PushApp].
final pushAppProvider = Provider<PushApp>((ref) => PushApp.customer);

final pushServiceProvider = Provider<PushService?>((ref) {
  if (ref.watch(backendStatusProvider) != BackendStatus.ready) return null;
  final service = PushService(
    ref.watch(supabaseClientProvider),
    PushConfig.fromDefines(),
    ref.watch(pushAppProvider),
  );
  ref.onDispose(() => unawaited(service.dispose()));
  return service;
});

/// Starts push after sign-in; emits messages for in-app banners and taps.
final pushMessagesProvider = StreamProvider<PushMessage>((ref) {
  final service = ref.watch(pushServiceProvider);
  final session = ref.watch(authSessionProvider).value;
  if (service == null || session == null) return const Stream.empty();
  unawaited(service.start());
  return service.messages;
});
