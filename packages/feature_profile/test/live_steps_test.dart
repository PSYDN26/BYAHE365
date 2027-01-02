import 'dart:math' as math;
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
    // Small first face: still close enough for the light of the screen.
    expect(
      checkStep(LiveStep.closer, [
        face(),
      ], first: face(size: 0.25)).done,
      isFalse,
    );
    expect(
      checkStep(LiveStep.closer, [
        face(size: 0.6, yaw: 25),
      ], first: face()).hint,
      contains('straight'),
    );
  });

  test('turn: either side counts, a small move does not', () {
    bool turn(double yaw) => checkStep(LiveStep.turn, [face(yaw: yaw)]).done;
    expect(turn(10), isFalse);
    expect(turn(20), isTrue);
    expect(turn(-20), isTrue);
  });

  test('colors: all three, one twice, never the same twice in a row', () {
    final seen = <String>{};
    for (var i = 0; i < 60; i++) {
      final o = liveColorOrder(math.Random(i));
      expect(o, hasLength(liveColorCount));
      expect(o.toSet(), hasLength(3));
      expect(o[3], isNot(o[2]));
      seen.add(o.map((c) => c.name).join());
    }
    expect(seen.length, 12);
  });

  test('one sheet holds every picture at the places the server reads', () {
    final built = buildLiveSheet(
      LiveShots(
        first: shot(200, 0, 0, w: 320, h: 180),
        face: face(),
        turn: shot(0, 0, 200),
        looks: [
          (color: LiveColor.blue, shot: shot(60, 60, 140), face: face()),
          (color: LiveColor.red, shot: shot(140, 60, 60), face: null),
        ],
      ),
    );
    final sheet = img.decodeJpg(built.sheet)!;
    expect((sheet.width, sheet.height), (1650, 1550));
    expect(sheet.getPixel(375, 500).r, greaterThan(180));
    // Skipped step: empty (white). Turned: blue.
    expect(sheet.getPixel(975, 300).g, greaterThan(240));
    expect(sheet.getPixel(1425, 300).b, greaterThan(180));
    // Per color: the whole picture, the bar, the face.
    expect(sheet.getPixel(860, 750).b, closeTo(140, 6));
    expect(sheet.getPixel(860, 950).b, greaterThan(245));
    expect(sheet.getPixel(206, 1275).b, closeTo(140, 6));
    expect(sheet.getPixel(1085, 950).r, greaterThan(245));
    expect(sheet.getPixel(618, 1275).r, closeTo(140, 6));
    // Two colors only: the other bars stay white.
    expect(sheet.getPixel(1310, 950).g, greaterThan(240));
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
