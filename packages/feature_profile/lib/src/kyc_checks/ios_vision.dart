import 'package:feature_profile/src/live_selfie/live_steps.dart';
import 'package:flutter/services.dart';

const _channel = MethodChannel('byahe365/vision');

/// iPhone: Apple Vision reads text and finds faces on the phone. The native
/// side is in ios/Runner/AppDelegate.swift of both apps.
Future<({String text, List<FaceSpot> faces})> iosScan(
  String path, {
  required bool text,
  required bool face,
}) async {
  final r = await _channel.invokeMapMethod<String, Object?>('scan', {
    'path': path,
    'text': text,
    'face': face,
  });
  if (r == null) throw PlatformException(code: 'no_result');
  return (
    text: r['text'] as String? ?? '',
    faces: [
      for (final f in (r['faces'] as List<Object?>? ?? const []))
        if (f is Map)
          FaceSpot.fromPixels(
            left: (f['left'] as num).toDouble(),
            top: (f['top'] as num).toDouble(),
            width: (f['width'] as num).toDouble(),
            height: (f['height'] as num).toDouble(),
            imageWidth: (r['width']! as num).toDouble(),
            imageHeight: (r['height']! as num).toDouble(),
            yaw: (f['yaw'] as num).toDouble(),
          ),
    ],
  );
}
