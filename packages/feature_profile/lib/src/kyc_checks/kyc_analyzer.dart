import 'package:feature_profile/src/domain/models.dart';
import 'package:feature_profile/src/kyc_checks/kyc_hints.dart';
import 'package:feature_profile/src/kyc_checks/scan_stub.dart'
    if (dart.library.io) 'package:feature_profile/src/kyc_checks/scan_io.dart'
    as scan;
import 'package:flutter/foundation.dart';

/// Runs the free checks for one photo. Never throws: a check that fails
/// is just left out (null).
Future<KycHints> analyzeKycPhoto(
  KycDocType type,
  Uint8List bytes, {
  required String? accountName,
  DateTime? today,
}) async {
  var hints = const KycHints();
  try {
    hints = await compute(photoQuality, bytes);
  } on Object {
    // Unreadable picture: leave the quality unknown.
  }
  try {
    final r = await scan.scanPhoto(
      bytes,
      text: type.wantsText,
      face: type.wantsFace,
    );
    if (r != null) {
      final read = type.wantsText
          ? readIdText(
              r.text,
              accountName: accountName,
              today: today ?? DateTime.now(),
              wantIdNumber: type.isPhotoId,
            )
          : const KycHints(engine: 'mlkit');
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
