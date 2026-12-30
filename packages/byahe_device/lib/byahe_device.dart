/// Real phone check (B365-089). See docs/flutter-plan, decision D59.
library;

import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const _channel = MethodChannel('byahe365/device');

/// Google Cloud project number (the same as the Firebase sender id).
const _project = String.fromEnvironment('FIREBASE_SENDER_ID');

/// The answer is good for this one selfie only. The server makes the same
/// text: `challenge` in supabase/functions/_shared/device/check.ts.
String selfieChallenge(String selfieId) => base64Url
    .encode(sha256.convert(utf8.encode('byahe365-selfie:$selfieId')).bytes)
    .replaceAll('=', '');

/// Asks Google or Apple to sign that this is a real phone with our app. The
/// server reads the answer; this app can't. Never throws and never waits
/// longer than [limit]: without an answer the server only notes why.
Future<Map<String, Object?>> phoneProof(
  String selfieId, {
  Duration limit = const Duration(seconds: 15),
}) async {
  if (kIsWeb) return const {'os': 'web'};
  final os = switch (defaultTargetPlatform) {
    TargetPlatform.android => 'android',
    TargetPlatform.iOS => 'ios',
    _ => 'none',
  };
  if (os == 'none') return {'os': os};
  try {
    final answer = await _channel
        .invokeMapMethod<String, Object?>('proof', {
          'hash': selfieChallenge(selfieId),
          'project': _project,
        })
        .timeout(limit);
    return {'os': os, ...?answer};
  } on PlatformException catch (e) {
    return {'os': os, 'why': e.code};
  } on TimeoutException {
    return {'os': os, 'why': 'slow'};
  } on Object {
    return {'os': os, 'why': 'not_built'};
  }
}
