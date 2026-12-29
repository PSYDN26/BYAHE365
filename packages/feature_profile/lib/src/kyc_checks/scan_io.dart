import 'dart:io';
import 'dart:typed_data';

import 'package:feature_profile/src/kyc_checks/ios_vision.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

/// Reads the text and finds faces ON THE PHONE (no upload, no cost): Google ML
/// Kit on Android, Apple Vision on iPhone. Null when nothing ran.
Future<({String text, bool face})?> scanPhoto(
  Uint8List bytes, {
  required bool text,
  required bool face,
}) async {
  if (!(Platform.isAndroid || Platform.isIOS) || (!text && !face)) return null;
  final dir = await Directory.systemTemp.createTemp('kyc');
  final file = File('${dir.path}/photo.webp');
  try {
    await file.writeAsBytes(bytes, flush: true);
    if (Platform.isIOS) {
      final r = await iosScan(file.path, text: text, face: face);
      return (text: r.text, face: r.faces.isNotEmpty);
    }
    final input = InputImage.fromFilePath(file.path);
    var read = '';
    var found = false;
    if (text) {
      final r = TextRecognizer();
      try {
        read = (await r.processImage(input)).text;
      } finally {
        await r.close();
      }
    }
    if (face) {
      final d = FaceDetector(options: FaceDetectorOptions());
      try {
        found = (await d.processImage(input)).isNotEmpty;
      } finally {
        await d.close();
      }
    }
    return (text: read, face: found);
  } finally {
    // The photo copy and the text never leave the phone.
    await dir.delete(recursive: true);
  }
}
