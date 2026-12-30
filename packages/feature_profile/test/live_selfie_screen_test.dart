import 'dart:math' as math;
import 'dart:typed_data';

import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_profile/feature_profile.dart';
import 'package:feature_profile/src/live_selfie/live_camera.dart';
import 'package:feature_profile/src/live_selfie/live_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

class _Camera implements LiveCamera {
  _Camera({this.broken = false});
  final bool broken;
  int shots = 0;
  bool closed = false;

  @override
  Future<void> open() async {
    if (broken) throw StateError('no camera');
  }

  @override
  Widget preview() => const ColoredBox(color: Colors.grey);

  @override
  double get aspect => 9 / 16;

  @override
  Future<Uint8List> shoot() async {
    shots++;
    return img.encodeJpg(
      img.Image(width: 90, height: 160)..clear(img.ColorRgb8(150, 120, 100)),
    );
  }

  @override
  Future<void> holdExposure() async {}

  @override
  Future<void> close() async => closed = true;
}

class _Screen implements LiveScreen {
  final List<String> calls = [];

  @override
  Future<void> light() async => calls.add('light');

  @override
  Future<void> restore() async => calls.add('restore');
}

FaceSpot _face({double size = 0.4, double yaw = 0}) => FaceSpot(
  left: 0.5 - size / 2,
  top: 0.3,
  width: size,
  height: 0.4,
  size: size,
  yaw: yaw,
);

Future<LiveSelfieOutcome?> Function() _open(
  WidgetTester tester,
  LiveSelfieScreen screen,
) {
  LiveSelfieOutcome? out;
  return () async {
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildByaheTheme(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                out = await Navigator.of(context).push<LiveSelfieOutcome>(
                  MaterialPageRoute(builder: (_) => screen),
                ),
            child: const Text('GO'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('GO'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('live-start')));
    await tester.tap(find.byKey(const Key('live-start')));
    // Real time: the sheet is built in another isolate.
    for (var i = 0; i < 80 && out == null; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 200));
      final skip = find.byKey(const Key('live-skip'));
      if (skip.evaluate().isNotEmpty) {
        await tester.tap(skip, warnIfMissed: false);
      }
      final plain = find.byKey(const Key('live-plain'));
      if (plain.evaluate().isNotEmpty) await tester.tap(plain);
      if (find.byKey(const Key('live-again')).evaluate().isNotEmpty) break;
    }
    return out;
  };
}

Future<WebpPhoto> _encode(Uint8List b) async =>
    WebpPhoto(bytes: b, mimeType: 'image/webp', originalBytes: b.length);

void main() {
  testWidgets('goes through all steps and returns one sheet', (tester) async {
    final camera = _Camera();
    final screen = _Screen();
    var n = 0;
    final out = await _open(
      tester,
      LiveSelfieScreen(
        camera: camera,
        screen: screen,
        random: math.Random(1),
        pause: const Duration(milliseconds: 10),
        colorTime: const Duration(milliseconds: 10),
        encode: _encode,
        faces: (_) async => [
          switch (n++) {
            0 => _face(),
            1 => _face(yaw: 25),
            _ => _face(size: 0.55),
          },
        ],
      ),
    )();
    final s = (out! as LiveSelfieDone).selfie;
    expect(s.result.toJson().values, everyElement(isTrue));
    expect(camera.shots, 7);
    expect(screen.calls.first, 'light');
    expect(screen.calls, contains('restore'));
    expect(img.decodeJpg(s.photo.bytes)!.width, 1650);
    await tester.pumpAndSettle();
    expect(camera.closed, isTrue);
  });

  testWidgets('the color covers the whole screen, also the top bar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    var n = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildByaheTheme(),
        home: LiveSelfieScreen(
          camera: _Camera(),
          screen: _Screen(),
          random: math.Random(1),
          pause: const Duration(milliseconds: 10),
          encode: _encode,
          faces: (_) async => [
            switch (n++) {
              0 => _face(),
              1 => _face(yaw: 25),
              _ => _face(size: 0.55),
            },
          ],
        ),
      ),
    );
    await tester.ensureVisible(find.byKey(const Key('live-start')));
    await tester.tap(find.byKey(const Key('live-start')));
    await tester.pump(const Duration(milliseconds: 50));
    final seen = <Color>{};
    final light = find.byKey(const Key('live-light'));
    for (var i = 0; i < 70; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (light.evaluate().isEmpty) continue;
      expect(tester.getSize(light), tester.getSize(find.byType(MaterialApp)));
      seen.add(tester.widget<Material>(light).color!);
    }
    expect(seen, {
      Colors.white,
      for (final c in LiveColor.values) Color(c.argb),
    });
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a face lost in the colors: one more time, then no selfie without them',
    (
      tester,
    ) async {
      final camera = _Camera();
      var n = 0;
      final out = await _open(
        tester,
        LiveSelfieScreen(
          camera: camera,
          screen: _Screen(),
          pause: const Duration(milliseconds: 10),
          colorTime: const Duration(milliseconds: 10),
          encode: _encode,
          faces: (_) async => switch (n++) {
            0 => [_face()],
            1 => [_face(yaw: 25)],
            2 => [_face(size: 0.55)],
            _ => [],
          },
        ),
      )();
      expect(out, isNull);
      expect(camera.shots, 3 + 2 * liveColorCount);
      expect(find.textContaining('could not see your face'), findsOneWidget);
      expect(find.byKey(const Key('live-ask-staff')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('sensitive to light: no colors, and staff are asked', (
    tester,
  ) async {
    final screen = _Screen();
    var n = 0;
    LiveSelfieOutcome? out;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildByaheTheme(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                out = await Navigator.of(context).push<LiveSelfieOutcome>(
                  MaterialPageRoute(
                    builder: (_) => LiveSelfieScreen(
                      camera: _Camera(),
                      screen: screen,
                      pause: const Duration(milliseconds: 10),
                      encode: _encode,
                      faces: (_) async => [
                        switch (n++) {
                          0 => _face(),
                          1 => _face(yaw: 25),
                          _ => _face(size: 0.55),
                        },
                      ],
                    ),
                  ),
                ),
            child: const Text('GO'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('GO'));
    await tester.pumpAndSettle();
    expect(find.byType(Switch), findsNothing, reason: 'no off switch');
    final link = find.byKey(const Key('live-no-colors'));
    await tester.ensureVisible(link);
    await tester.tap(link);
    await tester.pumpAndSettle();
    expect(find.textContaining('video call'), findsWidgets);
    await tester.tap(find.byKey(const Key('live-no-colors-ok')));
    for (var i = 0; i < 80 && out == null; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 200));
    }
    final r = (out! as LiveSelfieDone).selfie.result;
    expect(r.toJson(), {
      'oval': true,
      'closer': true,
      'turn': true,
      'colors': false,
      'staff': true,
    });
    expect(screen.calls, isNot(contains('light')));
  });

  testWidgets('a phone that finds no faces never locks a person out', (
    tester,
  ) async {
    final out = await _open(
      tester,
      LiveSelfieScreen(
        camera: _Camera(),
        screen: _Screen(),
        pause: const Duration(milliseconds: 10),
        colorTime: const Duration(milliseconds: 10),
        encode: _encode,
        faces: (_) => throw UnsupportedError('none'),
      ),
    )();
    final r = (out! as LiveSelfieDone).selfie.result;
    expect(r.toJson().values, everyElement(isFalse));
  });

  testWidgets('no camera: offers the normal selfie', (tester) async {
    final out = await _open(
      tester,
      LiveSelfieScreen(
        camera: _Camera(broken: true),
        screen: _Screen(),
        encode: _encode,
      ),
    )();
    expect(out, isA<LiveSelfiePlainCamera>());
  });
}
