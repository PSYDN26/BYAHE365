import 'dart:async';
import 'dart:js_interop';

import 'package:feature_profile/src/media/webp_photo.dart';
import 'package:web/web.dart' as web;

/// Browser: file chooser, then canvas resize and WebP encode. Safari cannot
/// encode WebP, so it falls back to JPEG (the server converts it later).
Future<WebpPhoto?> pickWebp(
  PhotoUse use, {
  required PhotoSource source,
  required int quality,
}) async {
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = 'image/png,image/jpeg,image/webp,image/heic';
  if (source == PhotoSource.camera) {
    input.setAttribute(
      'capture',
      use == PhotoUse.selfie ? 'user' : 'environment',
    );
  }
  input.style.display = 'none';
  web.document.body?.append(input);
  final picked = Completer<web.File?>();
  void done(web.File? f) {
    if (!picked.isCompleted) picked.complete(f);
  }

  input
    ..onchange = ((web.Event _) => done(input.files?.item(0))).toJS
    ..oncancel = ((web.Event _) => done(null)).toJS
    ..click();
  final file = await picked.future;
  input.remove();
  if (file == null) return null;

  final url = web.URL.createObjectURL(file);
  final img = web.HTMLImageElement()..src = url;
  try {
    await img.decode().toDart;
  } on Object {
    web.URL.revokeObjectURL(url);
    return null;
  }
  final w0 = img.naturalWidth;
  final h0 = img.naturalHeight;
  final long = w0 > h0 ? w0 : h0;
  final scale = long > use.maxSide ? use.maxSide / long : 1.0;
  final w = (w0 * scale).round();
  final h = (h0 * scale).round();
  final canvas = web.HTMLCanvasElement()
    ..width = w
    ..height = h;
  (canvas.getContext('2d')! as web.CanvasRenderingContext2D).drawImage(
    img,
    0,
    0,
    w.toDouble(),
    h.toDouble(),
  );
  web.URL.revokeObjectURL(url);

  Future<web.Blob?> encode(String type) {
    final c = Completer<web.Blob?>();
    void onBlob(web.Blob? b) => c.complete(b);
    canvas.toBlob(onBlob.toJS, type, (quality / 100).toJS);
    return c.future;
  }

  var blob = await encode('image/webp');
  if (blob == null || blob.type != 'image/webp') {
    blob = await encode('image/jpeg');
  }
  if (blob == null) return null;
  final buf = await blob.arrayBuffer().toDart;
  return WebpPhoto(
    bytes: buf.toDart.asUint8List(),
    mimeType: blob.type,
    originalBytes: file.size,
  );
}

/// Browsers keep the page open while choosing a file: nothing to recover.
Future<WebpPhoto?> recoverLostPhoto(
  PhotoUse use, {
  required int quality,
}) async => null;
