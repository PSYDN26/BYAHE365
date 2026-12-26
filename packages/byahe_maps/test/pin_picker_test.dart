import 'dart:async';

import 'package:byahe_maps/byahe_maps.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeSource implements LocationSource {
  _FakeSource(this.result);

  LocationResult result;
  int calls = 0;
  LocationProblemKind? openedSettingsFor;
  Completer<void>? gate;

  @override
  Future<LocationResult> current() async {
    calls++;
    if (gate != null) await gate!.future;
    return result;
  }

  @override
  Future<bool> openSettings(LocationProblemKind kind) async {
    openedSettingsFor = kind;
    return true;
  }
}

const _spot = LatLng(13.4125, 121.1810);

Future<void> _openPicker(
  WidgetTester tester,
  _FakeSource source, {
  bool start = false,
  ServiceAreaMap? area,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => PinPickerScreen.open(
              context,
              startWithMyLocation: start,
              locationSource: source,
              serviceArea: area,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  testWidgets('my location moves the pin and "Use this spot" returns it', (
    tester,
  ) async {
    final source = _FakeSource(const LocationFix(_spot, accuracyM: 12));
    LatLng? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => picked = await PinPickerScreen.open(
                context,
                locationSource: source,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.byKey(const Key('pin-my-location')));
    await tester.pump();
    await tester.pump();
    expect(source.calls, 1);
    expect(find.byKey(const Key('pin-location-found')), findsOneWidget);

    await tester.tap(find.text('Use this spot'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(picked, isNotNull);
    expect(picked!.latitude, closeTo(_spot.latitude, 1e-6));
    expect(picked!.longitude, closeTo(_spot.longitude, 1e-6));
  });

  testWidgets('shows busy state while finding the location', (tester) async {
    final source = _FakeSource(const LocationFix(_spot, accuracyM: 10))
      ..gate = Completer<void>();
    await _openPicker(tester, source);
    await tester.tap(find.byKey(const Key('pin-my-location')));
    await tester.pump();
    expect(find.text('Finding you…'), findsOneWidget);
    // A second tap while busy does not ask again.
    await tester.tap(find.byKey(const Key('pin-my-location')));
    await tester.pump();
    expect(source.calls, 1);
    source.gate!.complete();
    await tester.pump();
    await tester.pump();
    expect(find.text('Use my current location'), findsOneWidget);
  });

  testWidgets('rough fix asks the user to check the pin', (tester) async {
    final source = _FakeSource(const LocationFix(_spot, accuracyM: 180));
    await _openPicker(tester, source, start: true);
    await tester.pump();
    await tester.pump();
    expect(source.calls, 1);
    expect(find.byKey(const Key('pin-location-rough')), findsOneWidget);
    expect(find.textContaining('about 180 m'), findsOneWidget);
  });

  testWidgets('blocked permission explains and offers settings', (
    tester,
  ) async {
    final source = _FakeSource(
      const LocationProblem(LocationProblemKind.deniedForever),
    );
    await _openPicker(tester, source);
    await tester.tap(find.byKey(const Key('pin-my-location')));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('pin-location-problem')), findsOneWidget);
    expect(find.textContaining('blocked'), findsOneWidget);
    await tester.tap(find.byKey(const Key('pin-open-settings')));
    await tester.pump();
    expect(source.openedSettingsFor, LocationProblemKind.deniedForever);
    // Manual pinning still works.
    expect(find.text('Use this spot'), findsOneWidget);
  });

  testWidgets('denied once has no settings button', (tester) async {
    final source = _FakeSource(
      const LocationProblem(LocationProblemKind.denied),
    );
    await _openPicker(tester, source);
    await tester.tap(find.byKey(const Key('pin-my-location')));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('pin-location-problem')), findsOneWidget);
    expect(find.byKey(const Key('pin-open-settings')), findsNothing);
  });

  testWidgets('a location outside the service area cannot be used', (
    tester,
  ) async {
    const area = ServiceAreaMap([
      (
        outer: [
          LatLng(13.3, 121.1),
          LatLng(13.3, 121.3),
          LatLng(13.5, 121.3),
          LatLng(13.5, 121.1),
          LatLng(13.3, 121.1),
        ],
        holes: <List<LatLng>>[],
      ),
    ]);
    final source = _FakeSource(
      const LocationFix(LatLng(14.5995, 120.9842), accuracyM: 10),
    );
    await _openPicker(tester, source, area: area);
    // Starts at Calapan: inside.
    expect(find.text('Use this spot'), findsOneWidget);
    await tester.tap(find.byKey(const Key('pin-my-location')));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('pin-outside-area')), findsOneWidget);
    expect(find.text('Outside service area'), findsOneWidget);
  });

  test('problem messages never claim a location', () {
    for (final kind in LocationProblemKind.values) {
      final message = LocationProblem(kind).message;
      expect(message, contains('pin the'));
    }
  });
}
