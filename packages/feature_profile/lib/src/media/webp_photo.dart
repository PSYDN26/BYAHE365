import 'dart:typed_data';

import 'package:feature_profile/src/media/pick_stub.dart'
    if (dart.library.js_interop) 'package:feature_profile/src/media/pick_web.dart'
    if (dart.library.io) 'package:feature_profile/src/media/pick_io.dart'
    as impl;
import 'package:meta/meta.dart';

/// A picked picture, resized and converted to WebP on the device (D25).
@immutable
class WebpPhoto {
  const WebpPhoto({
    required this.bytes,
    required this.mimeType,
    required this.originalBytes,
  });

  final Uint8List bytes;

  /// `image/webp`, or `image/jpeg` when the browser cannot encode WebP.
  final String mimeType;
  final int originalBytes;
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
