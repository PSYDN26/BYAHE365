import 'dart:io';
import 'dart:typed_data';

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

Future<WebpPhoto> _toWebp(XFile file, PhotoUse use, int quality) async =>
    toWebp(await file.readAsBytes(), maxSide: use.maxSide, quality: quality);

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
    mimeType: 'image/webp',
    originalBytes: bytes.length,
  );
}
