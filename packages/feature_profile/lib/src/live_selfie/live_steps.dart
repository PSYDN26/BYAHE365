import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:meta/meta.dart';

/// Where one face is in a picture. All values are parts of the picture (0..1),
/// except [size] (face width against the SHORT side of the picture, so phones
/// and laptops compare) and [yaw] (degrees the head is turned; the sign
/// depends on the camera, so only the amount is used).
///
/// This finds a face. It does not recognize the person.
@immutable
class FaceSpot {
  const FaceSpot({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
    required this.size,
    required this.yaw,
  });

  /// From a box in pixels.
  factory FaceSpot.fromPixels({
    required double left,
    required double top,
    required double width,
    required double height,
    required double imageWidth,
    required double imageHeight,
    required double yaw,
  }) => FaceSpot(
    left: left / imageWidth,
    top: top / imageHeight,
    width: width / imageWidth,
    height: height / imageHeight,
    size: width / math.min(imageWidth, imageHeight),
    yaw: yaw,
  );

  final double left;
  final double top;
  final double width;
  final double height;
  final double size;
  final double yaw;

  double get cx => left + width / 2;
  double get cy => top + height / 2;
}

/// The steps of the live selfie, in the order the person does them. [closer]
/// and [turn] change places at random.
enum LiveStep { oval, closer, turn, colors }

/// Soft screen colors. Slow and pale on purpose: fast or strong flashes can
/// trigger seizures.
enum LiveColor {
  coral(0xFFFF9E8F),
  green(0xFF9BE8A8),
  blue(0xFF8FB8FF);

  const LiveColor(this.argb);
  final int argb;
}

/// What the live selfie found. Every step is true only when it was really
/// seen; a skipped or unclear step is false and staff look closer.
@immutable
class LiveResult {
  const LiveResult({
    this.oval = false,
    this.closer = false,
    this.turn = false,
    this.colors = false,
  });

  final bool oval;
  final bool closer;
  final bool turn;
  final bool colors;

  Map<String, bool> toJson() => {
    'oval': oval,
    'closer': closer,
    'turn': turn,
    'colors': colors,
  };
}

/// Smallest and biggest face for the first picture, against the short side.
const ovalMinSize = 0.22;
const ovalMaxSize = 0.58;

/// "Closer" = the face looks this much bigger than in the first picture.
const closerFactor = 1.25;

/// Degrees: up to [straightYaw] counts as straight, from [turnYaw] as turned.
const straightYaw = 12.0;
const turnYaw = 18.0;

/// Whether [faces] complete [step], and what to tell the person if not.
({bool done, String hint}) checkStep(
  LiveStep step,
  List<FaceSpot> faces, {
  FaceSpot? first,
}) {
  if (faces.isEmpty) {
    return (done: false, hint: 'Show your face in the oval.');
  }
  if (faces.length > 1) {
    return (done: false, hint: 'Only you in the picture, please.');
  }
  final f = faces.single;
  switch (step) {
    case LiveStep.oval:
      if (f.size > ovalMaxSize) {
        return (done: false, hint: 'Move back a little.');
      }
      if (f.size < ovalMinSize) {
        return (done: false, hint: 'Come a little closer.');
      }
      if ((f.cx - 0.5).abs() > 0.16 || (f.cy - 0.5).abs() > 0.2) {
        return (done: false, hint: 'Put your face in the middle of the oval.');
      }
      if (f.yaw.abs() > straightYaw) {
        return (done: false, hint: 'Look straight at the camera.');
      }
      return (done: true, hint: 'Good.');
    case LiveStep.closer:
      return f.size >= (first?.size ?? ovalMinSize) * closerFactor
          ? (done: true, hint: 'Good.')
          : (done: false, hint: 'Slowly move closer to the camera.');
    case LiveStep.turn:
      return f.yaw.abs() >= turnYaw
          ? (done: true, hint: 'Good.')
          : (done: false, hint: 'Slowly turn your head to one side.');
    case LiveStep.colors:
      return (done: true, hint: 'Hold still.');
  }
}

/// Did the light on the face change with the screen colors?
///
/// [light] is the average color of the face under each screen color. Under
/// coral the red part must be higher than under the other two, and so on. In
/// bright daylight the screen is too weak and this is false ("not clear").
bool colorsFollowed(Map<LiveColor, ({double r, double g, double b})> light) {
  if (light.length < LiveColor.values.length) return false;
  double part(LiveColor under, LiveColor channel) {
    final c = light[under]!;
    final sum = c.r + c.g + c.b;
    if (sum <= 0) return 0;
    return switch (channel) {
          LiveColor.coral => c.r,
          LiveColor.green => c.g,
          LiveColor.blue => c.b,
        } /
        sum;
  }

  var total = 0.0;
  for (final c in LiveColor.values) {
    final others = LiveColor.values.where((o) => o != c);
    final rise =
        part(c, c) -
        others.map((o) => part(o, c)).reduce((a, b) => a + b) / others.length;
    if (rise < 0.004) return false;
    total += rise;
  }
  return total >= 0.015;
}

/// Pictures of one live selfie. Sent to an isolate, so plain data only.
@immutable
class LiveShots {
  const LiveShots({
    required this.first,
    required this.face,
    this.closer,
    this.turn,
    this.colors = const {},
  });

  final Uint8List first;

  /// The face in [first]; null when it could not be found.
  final FaceSpot? face;
  final Uint8List? closer;
  final Uint8List? turn;
  final Map<LiveColor, (Uint8List, FaceSpot?)> colors;
}

/// Checks the colors and puts all pictures on ONE sheet: the straight picture
/// big on the left, then closer and turned, then the three colors. One file
/// keeps storage, retention and erasing the same as for other papers.
({Uint8List sheet, Uint8List first, bool colorsOk}) buildLiveSheet(
  LiveShots s,
) {
  img.Image? open(Uint8List? b) {
    final d = b == null ? null : img.decodeImage(b);
    return d == null ? null : img.bakeOrientation(d);
  }

  final first = open(s.first);
  if (first == null) throw const FormatException('unreadable picture');

  final light = <LiveColor, ({double r, double g, double b})>{};
  final colorPics = <LiveColor, img.Image>{};
  for (final MapEntry(:key, value: (bytes, face)) in s.colors.entries) {
    final pic = open(bytes);
    if (pic == null) continue;
    colorPics[key] = pic;
    if (face != null) light[key] = faceLight(pic, face);
  }

  final out = img.Image(width: 1650, height: 1200)
    ..clear(img.ColorRgb8(255, 255, 255));
  void put(img.Image? p, FaceSpot? face, int x, int y, int w, int h) {
    if (p == null) return;
    img.compositeImage(
      out,
      img.copyResize(
        _portrait(p, face?.cx ?? 0.5),
        width: w,
        height: h,
        interpolation: img.Interpolation.average,
      ),
      dstX: x,
      dstY: y,
    );
  }

  put(first, s.face, 0, 0, 900, 1200);
  put(open(s.closer), null, 900, 0, 450, 600);
  put(open(s.turn), null, 900, 600, 450, 600);
  for (final c in LiveColor.values) {
    put(colorPics[c], s.colors[c]?.$2, 1350, c.index * 400, 300, 400);
  }
  return (
    sheet: img.encodeJpg(out, quality: 90),
    first: img.encodeJpg(_portrait(first, s.face?.cx ?? 0.5), quality: 90),
    colorsOk: colorsFollowed(light),
  );
}

/// A 3:4 cut around [cx], so laptop pictures fit beside phone pictures.
img.Image _portrait(img.Image p, double cx) {
  if (p.width * 4 <= p.height * 3) {
    final h = p.width * 4 ~/ 3;
    return img.copyCrop(
      p,
      x: 0,
      y: (p.height - h) ~/ 2,
      width: p.width,
      height: h,
    );
  }
  final w = p.height * 3 ~/ 4;
  final x = (cx * p.width - w / 2).round().clamp(0, p.width - w);
  return img.copyCrop(p, x: x, y: 0, width: w, height: p.height);
}

/// Average color of the middle of the face (no hair, no background).
@visibleForTesting
({double r, double g, double b}) faceLight(img.Image p, FaceSpot f) {
  final x0 = ((f.left + f.width * 0.25) * p.width).round().clamp(
    0,
    p.width - 1,
  );
  final x1 = ((f.left + f.width * 0.75) * p.width).round().clamp(
    x0 + 1,
    p.width,
  );
  final y0 = ((f.top + f.height * 0.25) * p.height).round().clamp(
    0,
    p.height - 1,
  );
  final y1 = ((f.top + f.height * 0.8) * p.height).round().clamp(
    y0 + 1,
    p.height,
  );
  var r = 0.0;
  var g = 0.0;
  var b = 0.0;
  var n = 0;
  for (var y = y0; y < y1; y += 2) {
    for (var x = x0; x < x1; x += 2) {
      final px = p.getPixel(x, y);
      r += px.r;
      g += px.g;
      b += px.b;
      n++;
    }
  }
  return (r: r / n, g: g / n, b: b / n);
}
