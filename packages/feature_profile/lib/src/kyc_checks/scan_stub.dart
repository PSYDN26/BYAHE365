import 'dart:typed_data';

/// Web and tests: no on-device text or face reading.
Future<({String text, bool face})?> scanPhoto(
  Uint8List bytes, {
  required bool text,
  required bool face,
}) async => null;
