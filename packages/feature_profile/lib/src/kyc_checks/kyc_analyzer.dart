import 'package:feature_profile/src/domain/models.dart';
import 'package:feature_profile/src/kyc_checks/kyc_hints.dart';
import 'package:feature_profile/src/kyc_checks/scan_stub.dart'
    if (dart.library.io) 'package:feature_profile/src/kyc_checks/scan_io.dart'
    as scanner;
import 'package:flutter/foundation.dart';

/// Reads text and finds faces in a photo; null when this device can't.
typedef ScanPhoto = Future<({String text, bool face})?> Function(
  Uint8List bytes, {
  required bool text,
  required bool face,
});

/// Runs the free checks for one photo. Never throws: a check that fails
/// is just left out (null).
Future<KycHints> analyzeKycPhoto(
  KycDocType type,
  Uint8List bytes, {
  required String? accountName,
  DateTime? today,
  ScanPhoto scan = scanner.scanPhoto,
}) async {
  var hints = const KycHints();
  try {
    hints = await compute(photoQuality, bytes);
  } on Object {
    // Unreadable picture: leave the quality unknown.
  }
  try {
    final r = await scan(
      bytes,
      text: type.wantsText,
      face: type.wantsFace,
    );
    if (r != null) {
      KycHints readText(String text) => readIdText(
        text,
        accountName: accountName,
        today: today ?? DateTime.now(),
        wantIdNumber: type.isPhotoId,
      );
      var read = type.wantsText
          ? readText(r.text)
          : const KycHints(engine: 'mlkit');
      // An ID that lies on its side in the photo: turn the picture and read it
      // again, until the number is there.
      for (
        var turn = 1;
        type.isPhotoId && read.idNumber == null && turn < 4;
        turn++
      ) {
        try {
          final again = await scan(
            await compute(turnPhoto, (bytes: bytes, quarters: turn)),
            text: true,
            face: false,
          );
          if (again == null) break;
          read = read.fillFrom(readText(again.text));
        } on Object {
          break; // Keep what the first reading gave.
        }
      }
      hints = hints
          .merge(read)
          .merge(
            KycHints(face: type.wantsFace ? r.face : null, engine: 'mlkit'),
          );
    }
  } on Object {
    // ML Kit missing or failed: keep the photo checks.
  }
  return hints;
}
