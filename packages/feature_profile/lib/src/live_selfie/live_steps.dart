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

/// The steps of the live selfie, in this order: the last one before the colors
/// brings the face close, so that the screen light is strong on it.
enum LiveStep { oval, turn, closer, colors }

/// The screen colors. Full red, green and blue give the most light and are the
/// easiest to tell apart on skin and in the eyes. Each stays about a second:
/// far under the three flashes a second that can trigger seizures.
enum LiveColor {
  red(0xFFFF0000),
  green(0xFF00FF00),
  blue(0xFF0000FF);

  const LiveColor(this.argb);
  final int argb;
}

/// How many colors one person sees.
const liveColorCount = 4;

/// Red, green and blue in a random order, and one of them a second time (never
/// twice in a row). A recording can't know the order.
List<LiveColor> liveColorOrder(math.Random random) {
  final all = [...LiveColor.values]..shuffle(random);
  return [...all, all[random.nextInt(all.length - 1)]];
}

/// What the live selfie found. Every step is true only when it was really
/// seen; a skipped or unclear step is false and staff look closer. [colors]
/// only says that all color pictures were taken: the server reads them.
@immutable
class LiveResult {
  const LiveResult({
    this.oval = false,
    this.closer = false,
    this.turn = false,
    this.colors = false,
    this.staff = false,
  });

  final bool oval;
  final bool closer;
  final bool turn;
  final bool colors;

  /// The person can't do the colors and asked for a video call with staff.
  final bool staff;

  Map<String, bool> toJson() => {
    'oval': oval,
    'closer': closer,
    'turn': turn,
    'colors': colors,
    if (staff) 'staff': true,
  };
}

/// Smallest and biggest face for the first picture, against the short side.
const ovalMinSize = 0.22;
const ovalMaxSize = 0.58;

/// "Closer" = the face looks this much bigger than in the first picture.
const closerFactor = 1.25;

/// And at least this big, or the light of the screen is too weak on the face.
const closerMinSize = 0.5;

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
      final need = math.max(
        (first?.size ?? ovalMinSize) * closerFactor,
        closerMinSize,
      );
      if (f.size < need) {
        return (done: false, hint: 'Slowly move closer to the camera.');
      }
      if (f.yaw.abs() > straightYaw) {
        return (done: false, hint: 'Now look straight at the camera.');
      }
      return (done: true, hint: 'Good.');
    case LiveStep.turn:
      return f.yaw.abs() >= turnYaw
          ? (done: true, hint: 'Good.')
          : (done: false, hint: 'Slowly turn your head to one side.');
    case LiveStep.colors:
      return (done: true, hint: 'Hold still.');
  }
}

/// One picture under one screen color.
typedef LiveLook = ({LiveColor color, Uint8List shot, FaceSpot? face});

/// Pictures of one live selfie. Sent to an isolate, so plain data only.
@immutable
class LiveShots {
  const LiveShots({
    required this.first,
    required this.face,
    this.closer,
    this.turn,
    this.looks = const [],
  });

  final Uint8List first;

  /// The face in [first]; null when it could not be found.
  final FaceSpot? face;
  final Uint8List? closer;
  final Uint8List? turn;

  /// In the order the screen showed the colors.
  final List<LiveLook> looks;
}

/// Puts all pictures on ONE sheet, so storage, retention and erasing stay the
/// same as for other papers. The server reads the parts at these places
/// (supabase/functions/_shared/face/sheet.ts): keep both sides the same.
///
/// Straight picture big on the left, closer and turned beside it. Per color:
/// the whole picture, a bar with the color that was on, and the face alone.
({Uint8List sheet, Uint8List first}) buildLiveSheet(LiveShots s) {
  img.Image? open(Uint8List? b) {
    final d = b == null ? null : img.decodeImage(b);
    return d == null ? null : img.bakeOrientation(d);
  }

  final first = open(s.first);
  if (first == null) throw const FormatException('unreadable picture');

  final out = img.Image(width: 1650, height: 1550)
    ..clear(img.ColorRgb8(255, 255, 255));
  void put(img.Image? p, int x, int y, int w, int h) {
    if (p == null) return;
    img.compositeImage(
      out,
      img.copyResize(
        p,
        width: w,
        height: h,
        interpolation: img.Interpolation.average,
      ),
      dstX: x,
      dstY: y,
    );
  }

  img.Image? upright(img.Image? p, FaceSpot? f) =>
      p == null ? null : _portrait(p, f?.cx ?? 0.5);

  put(upright(first, s.face), 0, 0, 750, 1000);
  put(upright(open(s.closer), null), 750, 0, 450, 600);
  put(upright(open(s.turn), null), 1200, 0, 450, 600);
  // The person holds still, so a face lost in one picture is about where it
  // was in another one.
  final anyFace = s.looks.map((l) => l.face).nonNulls.firstOrNull;
  for (final (i, look) in s.looks.take(liveColorCount).indexed) {
    final pic = open(look.shot);
    if (pic == null) continue;
    final face = look.face ?? anyFace;
    put(upright(pic, face), 750 + i * 225, 600, 225, 300);
    final c = look.color.argb;
    img.fillRect(
      out,
      x1: 750 + i * 225,
      y1: 900,
      x2: 750 + i * 225 + 224,
      y2: 999,
      color: img.ColorRgb8(c >> 16 & 255, c >> 8 & 255, c & 255),
    );
    put(
      face == null ? upright(pic, null) : _faceCut(pic, face),
      i * 412,
      1000,
      412,
      550,
    );
  }
  return (
    sheet: img.encodeJpg(out, quality: 95),
    first: img.encodeJpg(_portrait(first, s.face?.cx ?? 0.5), quality: 90),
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

/// The face with a little space around it, 3:4. Kept inside the picture.
img.Image _faceCut(img.Image p, FaceSpot f) {
  var w = f.width * p.width * 1.5;
  w = math.min(w, math.min(p.width.toDouble(), p.height * 3 / 4));
  final h = w * 4 / 3;
  return img.copyCrop(
    p,
    x: (f.cx * p.width - w / 2).clamp(0, p.width - w).round(),
    y: (f.cy * p.height - h / 2).clamp(0, p.height - h).round(),
    width: w.floor(),
    height: h.floor(),
  );
}
