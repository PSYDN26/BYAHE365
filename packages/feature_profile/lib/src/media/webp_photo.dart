import 'dart:math' as math;
import 'dart:typed_data';

import 'package:byahe_core/byahe_core.dart';
import 'package:feature_profile/src/media/pick_stub.dart'
    if (dart.library.js_interop) 'package:feature_profile/src/media/pick_web.dart'
    if (dart.library.io) 'package:feature_profile/src/media/pick_io.dart'
    as impl;
import 'package:material_ui/material_ui.dart';

/// A picked picture, resized and converted to WebP on the device (D25).
@immutable
class WebpPhoto {
  const WebpPhoto({
    required this.bytes,
    required this.originalBytes,
  });

  final Uint8List bytes;

  final int originalBytes;

  /// Always WebP: the photo buckets take nothing else.
  String get mimeType => 'image/webp';
}

/// Size rule per use: the long side is cut to [maxSide] px.
enum PhotoUse {
  document(1600),
  selfie(1200),
  item(800),
  banner(1600),
  logo(512),
  proof(1600);

  const PhotoUse(this.maxSide);
  final int maxSide;
}

/// The short side of a [width] x [height] picture after its long side is cut to
/// [maxSide]. Never larger than the picture itself.
int shortSideFor(int width, int height, int maxSide) {
  final long = math.max(width, height);
  final short = math.min(width, height);
  if (long <= maxSide) return short;
  return math.max(1, (short * maxSide / long).round());
}

/// Runs a photo picker and tells the person when it fails. Null when it failed
/// or they cancelled.
Future<T?> pickOrTell<T>(
  BuildContext context,
  Future<T?> Function() pick,
) async {
  try {
    return await pick();
  } on Object catch (e) {
    if (!context.mounted) return null;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          e is AppFailure ? e.message : 'Could not open the camera or photos.',
        ),
      ),
    );
    return null;
  }
}

/// Where the picture comes from (mobile only; web always opens a file chooser).
enum PhotoSource { camera, gallery }

/// Opens the camera or gallery, then returns a WebP picture (or null if cancelled).
Future<WebpPhoto?> pickWebp(
  PhotoUse use, {
  PhotoSource source = PhotoSource.gallery,
  int quality = 80,
}) => impl.pickWebp(use, source: source, quality: quality);

/// Android: the picture taken just before Android closed the app (camera on
/// a phone low on memory). Null everywhere else or when there is none.
Future<WebpPhoto?> recoverLostPhoto(PhotoUse use, {int quality = 80}) =>
    impl.recoverLostPhoto(use, quality: quality);

/// Turns a picture we made ourselves (JPEG) into WebP, same rules as above.
Future<WebpPhoto> toWebp(
  Uint8List bytes, {
  int maxSide = 1650,
  int quality = 80,
}) => impl.toWebp(bytes, maxSide: maxSide, quality: quality);
