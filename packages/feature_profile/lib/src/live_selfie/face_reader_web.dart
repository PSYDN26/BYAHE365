import 'dart:js_interop';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:feature_profile/src/live_selfie/live_steps.dart';
import 'package:web/web.dart' as web;

extension type _Vision._(JSObject _) implements JSObject {
  @JS('FaceDetector')
  external _DetectorClass get detector;
}

extension type _DetectorClass._(JSObject _) implements JSObject {
  external JSPromise<_Detector> createFromOptions(JSAny files, JSAny options);
}

extension type _Detector._(JSObject _) implements JSObject {
  external _Result detect(web.ImageBitmap image);
}

extension type _Result._(JSObject _) implements JSObject {
  external JSArray<_Detection> get detections;
}

extension type _Detection._(JSObject _) implements JSObject {
  external _Box get boundingBox;
  external JSArray<_Point> get keypoints;
}

extension type _Box._(JSObject _) implements JSObject {
  external double get originX;
  external double get originY;
  external double get width;
  external double get height;
}

extension type _Point._(JSObject _) implements JSObject {
  external double get x;
  external double get y;
}

Future<_Detector>? _loading;

/// About 14 MB (5 MB on the wire) from our own site, only when a selfie starts.
Future<_Detector> _load() async {
  final base = Uri.base.resolve('mediapipe/').toString();
  final module = await importModule('${base}vision_bundle.mjs'.toJS).toDart;
  final files = {
    'wasmLoaderPath': '${base}vision_wasm_internal.js',
    'wasmBinaryPath': '${base}vision_wasm_internal.wasm',
  }.jsify()!;
  final options = {
    'baseOptions': {
      'modelAssetPath': '${base}blaze_face_short_range.tflite',
      'delegate': 'CPU',
    },
    'runningMode': 'IMAGE',
    'minDetectionConfidence': 0.6,
  }.jsify()!;
  return (module as _Vision).detector.createFromOptions(files, options).toDart;
}

Future<List<FaceSpot>> readFaces(Uint8List jpeg) async {
  final _Detector detector;
  try {
    detector = await (_loading ??= _load());
  } on Object {
    _loading = null;
    rethrow;
  }
  final blob = web.Blob(
    [jpeg.toJS].toJS,
    web.BlobPropertyBag(type: 'image/jpeg'),
  );
  final bitmap = await web.window.createImageBitmap(blob).toDart;
  try {
    return [
      for (final d in detector.detect(bitmap).detections.toDart)
        FaceSpot.fromPixels(
          left: d.boundingBox.originX,
          top: d.boundingBox.originY,
          width: d.boundingBox.width,
          height: d.boundingBox.height,
          imageWidth: bitmap.width.toDouble(),
          imageHeight: bitmap.height.toDouble(),
          yaw: _yaw(d.keypoints.toDart, bitmap.width / bitmap.height),
        ),
    ];
  } finally {
    bitmap.close();
  }
}

/// The nose moves away from the middle of the eyes when the head turns.
/// Points: 0 and 1 = eyes, 2 = nose tip.
double _yaw(List<_Point> p, double aspect) {
  if (p.length < 3) return 0;
  final dx = (p[1].x - p[0].x) * aspect;
  final dy = p[1].y - p[0].y;
  final eyes = math.sqrt(dx * dx + dy * dy);
  if (eyes == 0) return 0;
  final off = (p[2].x - (p[0].x + p[1].x) / 2) * aspect / eyes;
  return math.atan(off / 0.55) * 180 / math.pi;
}

Future<void> forgetPicture(String path) async => web.URL.revokeObjectURL(path);
