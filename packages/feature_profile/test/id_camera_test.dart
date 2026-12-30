import 'dart:typed_data';

import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_profile/feature_profile.dart';
import 'package:feature_profile/src/live_selfie/live_camera.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

class _Camera implements LiveCamera {
  _Camera({this.broken = false});
  bool broken;

  @override
  Future<void> open() async {
    if (broken) throw StateError('no camera');
  }

  @override
  Widget preview() => const ColoredBox(color: Colors.grey);

  @override
  double get aspect => 9 / 16;

  @override
  Future<Uint8List> shoot() async => Uint8List(4);

  @override
  Future<void> holdExposure() async {}

  @override
  Future<void> close() async {}
}

/// A photo with a red card exactly in the outline of a view with [aspect].
Uint8List _photo(int w, int h, double aspect, IdShape shape) {
  final view = Size(h * aspect, h.toDouble());
  final o = idOutline(view, shape).shift(Offset((w - view.width) / 2, 0));
  final p = img.Image(width: w, height: h)..clear(img.ColorRgb8(20, 20, 20));
  img.fillRect(
    p,
    x1: o.left.round(),
    y1: o.top.round(),
    x2: o.right.round(),
    y2: o.bottom.round(),
    color: img.ColorRgb8(220, 30, 30),
  );
  return img.encodeJpg(p, quality: 95);
}

final Uint8List _png = img.encodePng(img.Image(width: 16, height: 10));

Future<IdCameraOutcome?> Function() _open(
  WidgetTester tester,
  IdCameraScreen screen,
) {
  IdCameraOutcome? out;
  tester.view.physicalSize = const Size(1080, 2200);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  return () async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildByaheTheme(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                out = await Navigator.of(context).push<IdCameraOutcome>(
                  MaterialPageRoute(builder: (_) => screen),
                ),
            child: const Text('GO'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('GO'));
    await tester.pumpAndSettle();
    return out;
  };
}

void main() {
  test('only the frame is kept, always in the same size', () {
    for (final shape in IdShape.values) {
      // The second photo is wider than the view that the person saw.
      for (final w in [900, 1200]) {
        final out = img.decodeJpg(
          cutOutId((
            jpeg: _photo(w, 1600, 9 / 16, shape),
            aspect: 9 / 16,
            shape: shape,
          )),
        )!;
        expect(out.width, idPhotoWidth);
        expect(out.width / out.height, closeTo(shape.ratio, 0.01));
        // The card fills the photo, up to the margin.
        final edge = (idPhotoWidth * idMargin).round();
        expect(out.getPixel(edge ~/ 3, out.height ~/ 2).r, lessThan(80));
        expect(out.getPixel(edge + 30, out.height ~/ 2).r, greaterThan(180));
        expect(
          out.getPixel(out.width - edge - 30, out.height ~/ 2).r,
          greaterThan(180),
        );
        expect(out.getPixel(out.width ~/ 2, edge + 30).r, greaterThan(180));
      }
    }
  });

  test('a laptop camera: the outline stays inside the wide view', () {
    final o = idOutline(const Size(1280, 720), IdShape.card);
    expect(o.height, lessThan(720 * 0.81));
    expect(o.center, const Offset(640, 360));
  });

  testWidgets('take, blurry warning, take again, use', (tester) async {
    IdShape? cutShape;
    var sharp = false;
    IdCameraOutcome? out;
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildByaheTheme(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                out = await Navigator.of(context).push<IdCameraOutcome>(
                  MaterialPageRoute(
                    builder: (_) => IdCameraScreen(
                      camera: _Camera(),
                      cut: (_, aspect, shape) async {
                        cutShape = shape;
                        expect(aspect, 9 / 16);
                        return _png;
                      },
                      check: (_) async => KycHints(sharp: sharp, bright: true),
                      encode: (b) async => WebpPhoto(
                        bytes: Uint8List(3),
                        mimeType: 'image/webp',
                        originalBytes: b.length,
                      ),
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
    expect(find.byKey(const Key('id-outline')), findsOneWidget);
    await tester.tap(find.text('Passport'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('id-shoot')));
    await tester.pumpAndSettle();
    expect(cutShape, IdShape.passport);
    expect(find.byKey(const Key('id-warning')), findsOneWidget);
    sharp = true;
    await tester.tap(find.byKey(const Key('id-again')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('id-shoot')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('id-warning')), findsNothing);
    await tester.tap(find.byKey(const Key('id-use')));
    await tester.pumpAndSettle();
    final id = (out! as IdCameraDone).id;
    expect(id.photo.mimeType, 'image/webp');
    expect(id.read, _png, reason: 'the text is read before WebP');
  });

  testWidgets('a license is always a card; no camera: a file instead', (
    tester,
  ) async {
    await _open(
      tester,
      IdCameraScreen(allowPassport: false, camera: _Camera()),
    )();
    expect(find.byKey(const Key('id-shape')), findsNothing);
    expect(find.text('Take the photo'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());

    await _open(tester, IdCameraScreen(camera: _Camera(broken: true)))();
    expect(find.text('The camera did not open'), findsOneWidget);
    await tester.tap(find.byKey(const Key('id-other')));
    await tester.pumpAndSettle();
    expect(find.text('GO'), findsOneWidget);
  });
}
