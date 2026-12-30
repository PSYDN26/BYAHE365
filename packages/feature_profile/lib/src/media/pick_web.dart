import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:byahe_core/byahe_core.dart';
import 'package:feature_profile/src/media/webp_photo.dart';
import 'package:web/web.dart' as web;

/// Browser: file chooser, then canvas resize and WebP encode. Safari cannot
/// encode WebP, so it loads our own encoder (`web/webp/` of each web app).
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

  return _encode(file, maxSide: use.maxSide, quality: quality);
}

extension type _EncoderFile._(JSObject _) implements JSObject {
  @JS('default')
  external JSPromise<_Encoder> open();
}

extension type _Encoder._(JSObject _) implements JSObject {
  external JSObject? encode(
    JSObject rgba,
    int width,
    int height,
    JSAny options,
  );
}

/// libwebp settings: the library's own defaults, quality is set per picture.
const _settings = <String, Object>{
  'target_size': 0,
  'target_PSNR': 0,
  'method': 4,
  'sns_strength': 50,
  'filter_strength': 60,
  'filter_sharpness': 0,
  'filter_type': 1,
  'partitions': 0,
  'segments': 4,
  'pass': 1,
  'show_compressed': 0,
  'preprocessing': 0,
  'autofilter': 0,
  'partition_limit': 0,
  'alpha_compression': 1,
  'alpha_filtering': 1,
  'alpha_quality': 100,
  'lossless': 0,
  'exact': 0,
  'image_hint': 0,
  'emulate_jpeg_size': 0,
  'thread_level': 0,
  'low_memory': 0,
  'near_lossless': 100,
  'use_delta_palette': 0,
  'use_sharp_yuv': 0,
};

Future<_Encoder>? _loading;

/// About 320 KB from our own site, only when the browser can't make WebP.
Future<_Encoder> _load() async {
  final file = Uri.base.resolve('webp/webp_enc.js').toString();
  final module = await importModule(file.toJS).toDart;
  return (module as _EncoderFile).open().toDart;
}

Future<Uint8List> _encodeOurselves(web.ImageData px, int quality) async {
  final _Encoder encoder;
  try {
    encoder = await (_loading ??= _load());
  } on Object {
    _loading = null;
    throw const NetworkFailure();
  }
  final out = encoder.encode(
    px.data as JSObject,
    px.width,
    px.height,
    {..._settings, 'quality': quality}.jsify()!,
  );
  if (out == null) throw const UnexpectedFailure();
  return (out as JSUint8Array).toDart;
}

/// Canvas resize and encode.
Future<WebpPhoto> _encode(
  web.Blob blob0, {
  required int maxSide,
  required int quality,
}) async {
  final url = web.URL.createObjectURL(blob0);
  final img = web.HTMLImageElement()..src = url;
  try {
    await img.decode().toDart;
  } on Object {
    web.URL.revokeObjectURL(url);
    throw const RejectedFailure(
      'This browser cannot open that photo. Please choose a JPG or PNG.',
    );
  }
  final w0 = img.naturalWidth;
  final h0 = img.naturalHeight;
  final long = w0 > h0 ? w0 : h0;
  final scale = long > maxSide ? maxSide / long : 1.0;
  final w = (w0 * scale).round();
  final h = (h0 * scale).round();
  final canvas = web.HTMLCanvasElement()
    ..width = w
    ..height = h;
  final pen = canvas.getContext('2d')! as web.CanvasRenderingContext2D
    ..drawImage(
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

  final blob = await encode('image/webp');
  final bytes = blob != null && blob.type == 'image/webp'
      ? (await blob.arrayBuffer().toDart).toDart.asUint8List()
      : await _encodeOurselves(pen.getImageData(0, 0, w, h), quality);
  return WebpPhoto(bytes: bytes, originalBytes: blob0.size);
}

/// Browsers keep the page open while choosing a file: nothing to recover.
Future<WebpPhoto?> recoverLostPhoto(
  PhotoUse use, {
  required int quality,
}) async => null;

Future<WebpPhoto> toWebp(
  Uint8List bytes, {
  required int maxSide,
  int quality = 80,
}) => _encode(
  web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: 'image/jpeg')),
  maxSide: maxSide,
  quality: quality,
);
