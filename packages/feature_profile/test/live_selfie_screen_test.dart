import 'dart:math' as math;
import 'dart:typed_data';

import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_profile/feature_profile.dart';
import 'package:feature_profile/src/live_selfie/live_camera.dart';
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
    }
    return out;
  };
}

Future<WebpPhoto> _encode(Uint8List b) async =>
    WebpPhoto(bytes: b, mimeType: 'image/webp', originalBytes: b.length);

void main() {
  testWidgets('goes through all steps and returns one sheet', (tester) async {
    final camera = _Camera();
    // Looks good at first, then follows every request.
    var n = 0;
    final out = await _open(
      tester,
      LiveSelfieScreen(
        camera: camera,
        random: math.Random(1),
        pause: const Duration(milliseconds: 10),
        encode: _encode,
        faces: (_) async => [
          if (n++ == 0) _face() else _face(size: 0.55, yaw: 25),
        ],
      ),
    )();
    final s = (out! as LiveSelfieDone).selfie;
    expect(s.result.oval && s.result.closer && s.result.turn, isTrue);
    // The fake light never changes: not clear, but the selfie still goes in.
    expect(s.result.colors, isFalse);
    expect(camera.shots, 6);
    expect(img.decodeJpg(s.photo.bytes)!.width, 1650);
    await tester.pumpAndSettle();
    expect(camera.closed, isTrue);
  });

  testWidgets('a phone that finds no faces never locks a person out', (
    tester,
  ) async {
    final out = await _open(
      tester,
      LiveSelfieScreen(
        camera: _Camera(),
        pause: const Duration(milliseconds: 10),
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
      LiveSelfieScreen(camera: _Camera(broken: true), encode: _encode),
    )();
    expect(out, isA<LiveSelfiePlainCamera>());
  });
}
