import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_profile/feature_profile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _red = Color(0xFFFF0000);
const _blue = Color(0xFF0000FF);

/// 200 x 100: left half red, right half blue.
Future<ui.Image> _wide() {
  final r = ui.PictureRecorder();
  Canvas(r)
    ..drawRect(const Rect.fromLTWH(0, 0, 100, 100), Paint()..color = _red)
    ..drawRect(const Rect.fromLTWH(100, 0, 100, 100), Paint()..color = _blue);
  return r.endRecording().toImage(200, 100);
}

Future<Color> _at(ui.Image i, int x, int y) async {
  final d = (await i.toByteData())!;
  final o = (y * i.width + x) * 4;
  return Color.fromARGB(
    d.getUint8(o + 3),
    d.getUint8(o),
    d.getUint8(o + 1),
    d.getUint8(o + 2),
  );
}

void main() {
  testWidgets('cuts the part, makes it smaller, never larger', (tester) async {
    await tester.runAsync(() async {
      final image = await _wide();
      final right = await cutImage(
        image,
        const Rect.fromLTWH(100, 0, 100, 100),
        50,
      );
      expect((right.width, right.height), (50, 50));
      expect(await _at(right, 25, 25), _blue);
      final same = await cutImage(
        image,
        const Rect.fromLTWH(0, 0, 100, 100),
        800,
      );
      expect((same.width, same.height), (100, 100));
      expect(await _at(same, 50, 50), _red);
      final turned = await turnImage(image);
      expect((turned.width, turned.height), (100, 200));
      expect(await _at(turned, 50, 20), _red);
      expect(await _at(turned, 50, 180), _blue);
    });
  });

  testWidgets('drag to the right half, then use it', (tester) async {
    final image = (await tester.runAsync(_wide))!;
    Uint8List? out;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildByaheTheme(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => out = await Navigator.of(context).push(
              MaterialPageRoute<Uint8List>(
                builder: (_) =>
                    CropScreen(image: image, aspect: 1, maxSide: 800),
              ),
            ),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await tester.timedDrag(
      find.byKey(const Key('crop-view')),
      const Offset(-500, 0),
      const Duration(seconds: 1),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('crop-use')));
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pumpAndSettle();
    expect(out, isNotNull);
    await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(out!);
      final cut = (await codec.getNextFrame()).image;
      expect((cut.width, cut.height), (100, 100));
      expect(await _at(cut, 10, 50), _blue);
      expect(await _at(cut, 90, 50), _blue);
    });
  });

  testWidgets('the slider zooms and keeps the picture inside', (tester) async {
    final image = (await tester.runAsync(_wide))!;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildByaheTheme(),
        home: CropScreen(image: image, aspect: 2, maxSide: 800),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('crop-zoom')));
    await tester.pumpAndSettle();
    final view = tester.widget<InteractiveViewer>(
      find.byKey(const Key('crop-view')),
    );
    final m = view.transformationController!.value;
    expect(m.getMaxScaleOnAxis(), closeTo(3, 0.3));
    expect(m.getTranslation().x, lessThan(0));
    await tester.tap(find.byKey(const Key('crop-turn')));
    await tester.runAsync(() async => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
