import 'package:camera/camera.dart';
import 'package:feature_profile/src/live_selfie/face_reader.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// The front camera inside our own page (tests fake it).
abstract class LiveCamera {
  Future<void> open();
  Widget preview();

  /// Width / height of the picture as the person sees it.
  double get aspect;
  Future<Uint8List> shoot();

  /// Keeps the brightness fixed, so that a color change is easier to see.
  Future<void> holdExposure();
  Future<void> close();
}

class DeviceLiveCamera implements LiveCamera {
  CameraController? _c;

  @override
  Future<void> open() async {
    final all = await availableCameras();
    if (all.isEmpty) throw CameraException('none', 'No camera.');
    final front = all.firstWhere(
      (c) => c.lensDirection == CameraLensDirection.front,
      orElse: () => all.first,
    );
    final c = CameraController(
      front,
      ResolutionPreset.high,
      enableAudio: false,
    );
    _c = c;
    await c.initialize();
    try {
      await c.setFlashMode(FlashMode.off);
    } on Object {
      // Most front cameras have no flash.
    }
  }

  @override
  Widget preview() => kIsWeb ? _c!.buildPreview() : CameraPreview(_c!);

  /// Phones report the wide sensor size; the preview stands upright there.
  @override
  double get aspect =>
      kIsWeb ? _c!.value.aspectRatio : 1 / _c!.value.aspectRatio;

  @override
  Future<Uint8List> shoot() async {
    final file = await _c!.takePicture();
    try {
      return await file.readAsBytes();
    } finally {
      await forgetPicture(file.path);
    }
  }

  @override
  Future<void> holdExposure() async {
    try {
      await _c!.setExposureMode(ExposureMode.locked);
    } on Object {
      // Not every camera can; the check then just gets less clear.
    }
  }

  @override
  Future<void> close() async {
    final c = _c;
    _c = null;
    await c?.dispose();
  }
}
