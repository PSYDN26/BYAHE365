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
  final original = await file.readAsBytes();
  final webp = await FlutterImageCompress.compressWithList(
    original,
    minWidth: use.maxSide,
    minHeight: use.maxSide,
    quality: quality,
    format: CompressFormat.webp,
  );
  return WebpPhoto(
    bytes: webp,
    mimeType: 'image/webp',
    originalBytes: original.length,
  );
}
