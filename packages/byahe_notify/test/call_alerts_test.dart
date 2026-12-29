import 'package:byahe_notify/byahe_notify.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const channel = MethodChannel('byahe_notify/calls');
  final calls = <MethodCall>[];
  var status = <String, Object?>{};

  Future<void> show(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    calls.clear();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      calls.add(call);
      return call.method == 'status' ? status : null;
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [pushServiceProvider.overrideWithValue(null)],
        child: MaterialApp(
          theme: buildByaheTheme(),
          home: const Scaffold(body: CallAlertsCard()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  const ok = {
    'notifications': true,
    'microphone': true,
    'fullScreen': true,
    'autostartBrand': false,
  };
  const android = TargetPlatformVariant({TargetPlatform.android});

  testWidgets('nothing shows when all is allowed', (tester) async {
    status = {...ok};
    await show(tester);
    expect(find.byType(TextButton), findsNothing);
  }, variant: android);

  testWidgets('notifications off: opens the settings page', (tester) async {
    status = {...ok, 'notifications': false};
    await show(tester);
    expect(find.textContaining('calls do not ring'), findsOneWidget);
    await tester.tap(find.byKey(const Key('call-alerts-allow')));
    await tester.pumpAndSettle();
    final c = calls.firstWhere((c) => c.method == 'openSettings');
    expect(c.arguments, 'notifications');
  }, variant: android);

  testWidgets('Autostart phones get the tip once', (tester) async {
    status = {...ok, 'autostartBrand': true};
    await show(tester);
    expect(find.textContaining('Autostart'), findsOneWidget);
    await tester.tap(find.byKey(const Key('call-alerts-allow')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Autostart'), findsNothing);
  }, variant: android);
}
