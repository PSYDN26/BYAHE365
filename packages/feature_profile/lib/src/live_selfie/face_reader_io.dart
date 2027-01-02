import 'dart:io';
import 'dart:typed_data';

import 'package:feature_profile/src/kyc_checks/ios_vision.dart';
import 'package:feature_profile/src/live_selfie/live_steps.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:image/image.dart' as img;

Future<List<FaceSpot>> readFaces(Uint8List jpeg) async {
  final dir = await Directory.systemTemp.createTemp('live');
  try {
    final file = File('${dir.path}/shot.jpg');
    await file.writeAsBytes(jpeg, flush: true);
    if (Platform.isIOS) {
      return (await iosScan(file.path, text: false, face: true)).faces;
    }
    final (w, h) = uprightSize(jpeg);
    final d = FaceDetector(options: FaceDetectorOptions(minFaceSize: 0.15));
    try {
      return [
        for (final f in await d.processImage(
          InputImage.fromFilePath(file.path),
        ))
          FaceSpot.fromPixels(
            left: f.boundingBox.left,
            top: f.boundingBox.top,
            width: f.boundingBox.width,
            height: f.boundingBox.height,
            imageWidth: w.toDouble(),
            imageHeight: h.toDouble(),
            yaw: f.headEulerAngleY ?? 0,
          ),
      ];
    } finally {
      await d.close();
    }
  } finally {
    // The picture copy never stays on the phone.
    await dir.delete(recursive: true);
  }
}

/// Size as seen, after the turn that the camera wrote in the JPEG. Reads only
/// the header (a full decode is slow on cheap phones).
(int, int) uprightSize(Uint8List jpeg) {
  final info = img.JpegDecoder().startDecode(jpeg);
  if (info == null) throw const FormatException('not a JPEG');
  final turn = img.decodeJpgExif(jpeg)?.imageIfd.orientation ?? 1;
  return turn >= 5 ? (info.height, info.width) : (info.width, info.height);
}

Future<void> forgetPicture(String path) async {
  try {
    await File(path).delete();
  } on FileSystemException {
    // Already gone.
  }
}
