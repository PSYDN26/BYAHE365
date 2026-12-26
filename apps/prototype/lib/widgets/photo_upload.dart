import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

import '../core/theme.dart';
import 'ui.dart';

/// A photo the user uploaded, already converted to WebP (Sherwin, Dec 18: uploads only, no links, WebP for smaller files).
class WebpPhoto {
  final Uint8List bytes;
  final int width, height, originalBytes;
  final String name;
  final bool isWebp; // false only if the browser cannot encode WebP (old Safari); the server converts it then
  WebpPhoto(
    this.bytes,
    this.width,
    this.height,
    this.originalBytes,
    this.name,
    this.isWebp,
  );
  String get sizeText =>
      '${kb(originalBytes)} → ${kb(bytes.length)} ${isWebp ? 'WebP' : '(server makes WebP)'}';
  int get savedPct => originalBytes == 0
      ? 0
      : (100 - bytes.length * 100 / originalBytes).round().clamp(0, 99);
}

String kb(int b) => b >= 1024 * 1024
    ? '${(b / 1024 / 1024).toStringAsFixed(1)} MB'
    : '${(b / 1024).round()} KB';

/// Size rules per use. Long side is cut to [maxSide] px, quality 0.8.
enum PhotoUse {
  item(800, 'Item photo'),
  banner(1600, 'Banner'),
  logo(512, 'Logo'),
  hero(1600, 'Hero photo'),
  proof(1200, 'Proof of deposit'),
  qr(800, 'Deposit QR');

  final int maxSide;
  final String label;
  const PhotoUse(this.maxSide, this.label);
}

/// Opens the file chooser, then resizes and converts the picture to WebP in the browser.
/// The real mobile app does the same with flutter_image_compress (format: WebP) before upload.
Future<WebpPhoto?> pickWebp(PhotoUse use, {double quality = 0.8}) async {
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = 'image/png,image/jpeg,image/webp,image/heic';
  input.style.display = 'none';
  web.document.body?.append(
    input,
  ); // some browsers (Safari) need the input in the page
  final picked = Completer<web.File?>();
  void done(web.File? f) {
    if (!picked.isCompleted) picked.complete(f);
  }

  input.onchange = ((web.Event _) => done(input.files?.item(0))).toJS;
  input.oncancel = ((web.Event _) => done(null)).toJS;
  input.click();
  final file = await picked.future;
  input.remove();
  if (file == null) return null;

  final url = web.URL.createObjectURL(file);
  final img = web.HTMLImageElement()..src = url;
  try {
    await img.decode().toDart;
  } catch (_) {
    web.URL.revokeObjectURL(url);
    return null;
  }
  final w0 = img.naturalWidth, h0 = img.naturalHeight;
  final scale = (w0 > h0 ? w0 : h0) > use.maxSide
      ? use.maxSide / (w0 > h0 ? w0 : h0)
      : 1.0;
  final w = (w0 * scale).round(), h = (h0 * scale).round();
  final canvas = web.HTMLCanvasElement()
    ..width = w
    ..height = h;
  (canvas.getContext('2d') as web.CanvasRenderingContext2D).drawImage(
    img,
    0,
    0,
    w.toDouble(),
    h.toDouble(),
  );
  web.URL.revokeObjectURL(url);

  final blobDone = Completer<web.Blob?>();
  canvas.toBlob(
    ((web.Blob? b) => blobDone.complete(b)).toJS,
    'image/webp',
    quality.toJS,
  );
  final blob = await blobDone.future;
  if (blob == null) return null;
  final buf = await blob.arrayBuffer().toDart;
  return WebpPhoto(
    buf.toDart.asUint8List(),
    w,
    h,
    file.size,
    file.name,
    blob.type == 'image/webp',
  );
}

/// Upload box used on every form that takes a picture. Shows the preview and the size saved.
class PhotoUploadBox extends StatelessWidget {
  final String label;
  final PhotoUse use;
  final WebpPhoto? photo;
  final String? asset; // sample picture already on the record
  final double height;
  final double? width;
  final ValueChanged<WebpPhoto> onPicked;
  const PhotoUploadBox({
    super.key,
    required this.label,
    required this.use,
    required this.onPicked,
    this.photo,
    this.asset,
    this.height = 150,
    this.width,
  });

  Future<void> _pick(BuildContext context) async {
    final p = await pickWebp(use);
    if (p == null) return;
    onPicked(p);
    if (context.mounted)
      snack(
        context,
        '${use.label} saved as ${p.isWebp ? 'WebP' : 'image'}: ${p.sizeText}',
      );
  }

  @override
  Widget build(BuildContext context) {
    final has = photo != null || asset != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: ts(12, w: w7, color: BColors.s700),
        ),
        const SizedBox(height: 6),
        GestureDetector(
          onTap: () => _pick(context),
          child: Container(
            height: height,
            width: width ?? double.infinity,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: BColors.s50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: has ? BColors.s200 : BColors.s300,
                width: 1.5,
              ),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (photo != null)
                  Image.memory(photo!.bytes, fit: BoxFit.cover)
                else if (asset != null)
                  Image.asset(asset!, fit: BoxFit.cover)
                else
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      fa(FA.cloudArrowUp, size: 22, color: BColors.green),
                      const SizedBox(height: 8),
                      Text(
                        'Upload ${use.label.toLowerCase()}',
                        textAlign: TextAlign.center,
                        style: ts(13, w: w8, color: BColors.green),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        (width ?? 999) < 160
                            ? 'Saved as WebP'
                            : 'JPG, PNG or HEIC. Saved as WebP.',
                        style: ts(11, color: BColors.s500),
                      ),
                    ],
                  ),
                if (has)
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xCC0F172A),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          fa(FA.camera, size: 11, color: Colors.white),
                          const SizedBox(width: 6),
                          Text(
                            'Change',
                            style: ts(11, w: w8, color: Colors.white),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (photo != null) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              fa(FA.solidCircleCheck, size: 11, color: const Color(0xFF16A34A)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${photo!.width}×${photo!.height} · ${photo!.sizeText}${photo!.isWebp ? ' (${photo!.savedPct}% smaller)' : ''}',
                  style: ts(11, color: BColors.s600),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
