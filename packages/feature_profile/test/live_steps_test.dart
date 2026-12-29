import 'dart:typed_data';

import 'package:feature_profile/feature_profile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

FaceSpot face({
  double left = 0.3,
  double top = 0.3,
  double size = 0.4,
  double yaw = 0,
}) => FaceSpot(
  left: left,
  top: top,
  width: size,
  height: 0.4,
  size: size,
  yaw: yaw,
);

/// A grey room with a face under light of color (r, g, b).
Uint8List shot(int r, int g, int b, {int w = 90, int h = 160}) => img.encodeJpg(
  img.Image(width: w, height: h)..clear(img.ColorRgb8(r, g, b)),
);

typedef Light = ({double r, double g, double b});

void main() {
  test('oval: one straight face, in the middle, at a normal distance', () {
    String hint(List<FaceSpot> f) => checkStep(LiveStep.oval, f).hint;
    expect(checkStep(LiveStep.oval, [face()]).done, isTrue);
    expect(hint([]), contains('Show your face'));
    expect(hint([face(), face()]), contains('Only you'));
    expect(hint([face(left: 0.15, size: 0.7)]), contains('Move back'));
    expect(hint([face(left: 0.4, size: 0.15)]), contains('closer'));
    expect(hint([face(left: 0.6)]), contains('middle'));
    expect(hint([face(yaw: 20)]), contains('straight'));
  });

  test('closer: the face must really get bigger than before', () {
    bool closer(double size) =>
        checkStep(LiveStep.closer, [face(size: size)], first: face()).done;
    expect(closer(0.4), isFalse);
    expect(closer(0.48), isFalse);
    expect(closer(0.51), isTrue);
  });

  test('turn: either side counts, a small move does not', () {
    bool turn(double yaw) => checkStep(LiveStep.turn, [face(yaw: yaw)]).done;
    expect(turn(10), isFalse);
    expect(turn(20), isTrue);
    expect(turn(-20), isTrue);
  });

  group('colors', () {
    const coral = (r: 128.0, g: 100.0, b: 90.0);
    const green = (r: 118.0, g: 110.0, b: 90.0);
    const blue = (r: 118.0, g: 100.0, b: 100.0);

    test('the light on the face follows the screen', () {
      expect(
        colorsFollowed({
          LiveColor.coral: coral,
          LiveColor.green: green,
          LiveColor.blue: blue,
        }),
        isTrue,
      );
    });

    test('a recording has the wrong colors, sunlight has no change', () {
      expect(
        colorsFollowed({
          LiveColor.coral: blue,
          LiveColor.green: coral,
          LiveColor.blue: green,
        }),
        isFalse,
      );
      expect(
        colorsFollowed({for (final c in LiveColor.values) c: coral}),
        isFalse,
      );
      expect(colorsFollowed({LiveColor.coral: coral}), isFalse);
    });
  });

  test('one sheet holds every picture, also from a wide laptop camera', () {
    final built = buildLiveSheet(
      LiveShots(
        first: shot(200, 0, 0, w: 320, h: 180),
        face: face(),
        turn: shot(0, 0, 200),
        colors: {
          LiveColor.coral: (shot(140, 100, 90), face()),
          LiveColor.green: (shot(120, 120, 90), face()),
          LiveColor.blue: (shot(120, 100, 110), face()),
        },
      ),
    );
    final sheet = img.decodeJpg(built.sheet)!;
    expect((sheet.width, sheet.height), (1650, 1200));
    expect(sheet.getPixel(450, 600).r, greaterThan(180));
    // Skipped step: empty (white). Turned: blue.
    expect(sheet.getPixel(1100, 300).g, greaterThan(240));
    expect(sheet.getPixel(1100, 900).b, greaterThan(180));
    expect(sheet.getPixel(1500, 200).r, closeTo(140, 6));
    expect(built.colorsOk, isTrue);
    final first = img.decodeJpg(built.first)!;
    expect(first.width / first.height, closeTo(3 / 4, 0.01));
  });

  test('hints keep the steps, and nothing about who the person is', () {
    final h = KycHints(
      face: true,
      live: const LiveResult(oval: true, turn: true).toJson(),
    );
    expect(h.toJson()['live'], {
      'oval': true,
      'closer': false,
      'turn': true,
      'colors': false,
    });
    expect(KycHints.fromJson({'live': h.toJson()['live']}).live!['turn'], true);
  });
}
