import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:image/image.dart' as img;

/// The two sizes of an ID (ISO 7810): cards, and the picture page of a
/// passport. The number is width / height.
enum IdShape {
  card(85.6 / 54, 'Card'),
  passport(125 / 88, 'Passport');

  const IdShape(this.ratio, this.label);
  final double ratio;
  final String label;
}

/// Every ID photo is this wide, so faces and text always have the same size.
const idPhotoWidth = 1600;

/// The photo keeps a little more than the outline, for a hand that moves.
const idMargin = 0.04;

/// Where the outline stands in a camera view of this size.
Rect idOutline(Size view, IdShape shape) {
  final w = math.min(view.width * 0.9, view.height * 0.8 * shape.ratio);
  return Rect.fromCenter(
    center: view.center(Offset.zero),
    width: w,
    height: w / shape.ratio,
  );
}

/// Cuts the ID out of a camera picture and gives it the standard size, as
/// JPEG. `aspect` is width / height of the view that had the outline. The
/// picture can be wider than the view: both have the same middle and the same
/// long side.
Uint8List cutOutId(({Uint8List jpeg, double aspect, IdShape shape}) p) {
  final photo = img.bakeOrientation(img.decodeImage(p.jpeg)!);
  final w = photo.width.toDouble();
  final h = photo.height.toDouble();
  final view = h >= w
      ? Size(math.min(w, h * p.aspect), math.min(h, w / p.aspect))
      : Size(w, math.min(h, w / p.aspect));
  final outline = idOutline(view, p.shape);
  final box = Rect.fromCenter(
    center: Offset(w / 2, h / 2),
    width: outline.width * (1 + 2 * idMargin),
    height: outline.height * (1 + 2 * idMargin),
  ).intersect(Rect.fromLTWH(0, 0, w, h));
  final cut = img.copyCrop(
    photo,
    x: box.left.round(),
    y: box.top.round(),
    width: box.width.round(),
    height: box.height.round(),
  );
  return img.encodeJpg(
    img.copyResize(
      cut,
      width: idPhotoWidth,
      interpolation: cut.width > idPhotoWidth
          ? img.Interpolation.average
          : img.Interpolation.cubic,
    ),
    quality: 95,
  );
}
