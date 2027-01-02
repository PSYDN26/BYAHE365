import 'dart:typed_data';

import 'package:feature_profile/src/live_selfie/face_reader_stub.dart'
    if (dart.library.js_interop) 'package:feature_profile/src/live_selfie/face_reader_web.dart'
    if (dart.library.io) 'package:feature_profile/src/live_selfie/face_reader_io.dart'
    as impl;
import 'package:feature_profile/src/live_selfie/live_steps.dart';

/// Finds faces in a JPEG, on the device (no upload, no cost).
///
/// Android: Google ML Kit. iPhone: Apple Vision. Browser: MediaPipe, loaded
/// from our own site. Throws when this device cannot do it.
Future<List<FaceSpot>> readFaces(Uint8List jpeg) => impl.readFaces(jpeg);

/// Deletes the camera's own copy of a picture.
Future<void> forgetPicture(String path) => impl.forgetPicture(path);
