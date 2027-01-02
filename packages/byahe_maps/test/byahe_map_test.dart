import 'dart:io';

import 'package:byahe_maps/byahe_maps.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Every request fails, like a phone without a connection.
class _Offline extends HttpOverrides implements HttpClient {
  int asked = 0;

  @override
  HttpClient createHttpClient(SecurityContext? context) => this;

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async {
    asked++;
    throw const SocketException('offline');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

/// Lets real file and network work finish between frames.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump(const Duration(seconds: 1));
  }
}

void main() {
  testWidgets('map pictures that failed are asked for again on unlock', (
    tester,
  ) async {
    final cache = Directory.systemTemp.createTempSync('tiles');
    addTearDown(() => cache.deleteSync(recursive: true));
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => cache.path,
    );
    final net = _Offline();
    await HttpOverrides.runZoned(() async {
      await tester.pumpWidget(
        const MaterialApp(home: ByaheMap(center: LatLng(13.41, 121.18))),
      );
      await settle(tester);
      [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ].forEach(tester.binding.handleAppLifecycleStateChanged);
      final before = net.asked;
      expect(before, greaterThan(0));
      await tester.pump(const Duration(minutes: 1));
      expect(net.asked, before, reason: 'nothing while locked');
      [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ].forEach(tester.binding.handleAppLifecycleStateChanged);
      await tester.pump();
      await settle(tester);
      expect(net.asked, greaterThan(before));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 30));
    }, createHttpClient: net.createHttpClient);
  });
}
