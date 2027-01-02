import 'package:byahe_device/byahe_device.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('byahe365/device');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('the text to sign is the same as on the server', () {
    // device_test.ts checks the same value.
    expect(
      selfieChallenge('s1'),
      'GJbRcn2iSBRuXXXKY0kCRRMwqYOoUodJg4YcnjoBGu4',
    );
  });

  test('sends the answer, or why there is none', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect((call.arguments as Map)['hash'], selfieChallenge('s1'));
      return {'token': 't', 'app': 'com.byahe365.app'};
    });
    expect(await phoneProof('s1'), {
      'os': 'android',
      'token': 't',
      'app': 'com.byahe365.app',
    });
    messenger.setMockMethodCallHandler(
      channel,
      (_) async => throw PlatformException(code: 'play_-2'),
    );
    expect(await phoneProof('s1'), {'os': 'android', 'why': 'play_-2'});
    messenger.setMockMethodCallHandler(
      channel,
      (_) => Future.delayed(const Duration(seconds: 1)),
    );
    expect(
      await phoneProof('s1', limit: const Duration(milliseconds: 10)),
      {'os': 'android', 'why': 'slow'},
    );
    messenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(await phoneProof('s1'), {'os': 'ios', 'why': 'not_built'});
  });
}
