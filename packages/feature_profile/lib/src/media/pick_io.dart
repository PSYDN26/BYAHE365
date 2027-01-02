import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:feature_profile/src/media/webp_photo.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';

Future<WebpPhoto?> pickWebp(
  PhotoUse use, {
  required PhotoSource source,
  required int quality,
}) async {
  final file = await ImagePicker().pickImage(
    source: source == PhotoSource.camera
        ? ImageSource.camera
        : ImageSource.gallery,
    preferredCameraDevice: use == PhotoUse.selfie
        ? CameraDevice.front
        : CameraDevice.rear,
    requestFullMetadata: false,
  );
  if (file == null) return null;
  return _toWebp(file, use, quality);
}

/// Android only: the picture taken just before Android closed the app.
Future<WebpPhoto?> recoverLostPhoto(
  PhotoUse use, {
  required int quality,
}) async {
  if (!Platform.isAndroid) return null;
  final lost = await ImagePicker().retrieveLostData();
  final file = lost.file;
  if (lost.isEmpty || file == null) return null;
  return _toWebp(file, use, quality);
}

Future<WebpPhoto> _toWebp(XFile file, PhotoUse use, int quality) async {
  final bytes = await file.readAsBytes();
  // ID papers keep the larger size: the numbers on them must stay readable.
  final paper = use == PhotoUse.document || use == PhotoUse.selfie;
  return toWebp(
    bytes,
    maxSide: paper ? use.maxSide : await _shortSide(bytes, use.maxSide),
    quality: quality,
  );
}

/// The compressor cuts the SHORT side to the size it gets, so give it the
/// short side that makes the long side [maxSide].
Future<int> _shortSide(Uint8List bytes, int maxSide) async {
  try {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final d = await ui.ImageDescriptor.encoded(buffer);
    final side = shortSideFor(d.width, d.height, maxSide);
    d.dispose();
    buffer.dispose();
    return side;
  } on Object {
    // Flutter can't read this kind of file, but the compressor may.
    return maxSide;
  }
}

Future<WebpPhoto> toWebp(
  Uint8List bytes, {
  required int maxSide,
  int quality = 80,
}) async {
  final webp = await FlutterImageCompress.compressWithList(
    bytes,
    minWidth: maxSide,
    minHeight: maxSide,
    quality: quality,
    format: CompressFormat.webp,
  );
  return WebpPhoto(
    bytes: webp,
    originalBytes: bytes.length,
  );
}
