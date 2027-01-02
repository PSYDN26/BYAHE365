import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_profile/src/media/webp_photo.dart';
import 'package:material_ui/material_ui.dart';

/// Picks a photo, then lets the person move, zoom and turn it inside the shape
/// the app shows it in (B365-112). Null when they cancel either step.
/// [aspect] = width / height.
Future<WebpPhoto?> pickAndCrop(
  BuildContext context,
  PhotoUse use, {
  double aspect = 1,
}) async {
  // Picked larger than needed, so a zoomed-in part stays sharp.
  final picked = await pickWebp(PhotoUse.banner);
  if (picked == null || !context.mounted) return null;
  final codec = await ui.instantiateImageCodec(picked.bytes);
  final image = (await codec.getNextFrame()).image;
  codec.dispose();
  if (!context.mounted) return null;
  final png = await Navigator.of(context, rootNavigator: true).push<Uint8List>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) =>
          CropScreen(image: image, aspect: aspect, maxSide: use.maxSide),
    ),
  );
  return png == null ? null : toWebp(png, maxSide: use.maxSide);
}

/// The [part] of [image] (in its own pixels), long side at most [maxSide].
Future<ui.Image> cutImage(ui.Image image, Rect part, int maxSide) {
  final scale = math.min(1, maxSide / part.longestSide);
  final w = math.max(1, (part.width * scale).round());
  final h = math.max(1, (part.height * scale).round());
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawImageRect(
    image,
    part,
    Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
    Paint()..filterQuality = FilterQuality.medium,
  );
  return recorder.endRecording().toImage(w, h);
}

/// [image] turned a quarter to the right.
Future<ui.Image> turnImage(ui.Image image) {
  final recorder = ui.PictureRecorder();
  Canvas(recorder)
    ..translate(image.height.toDouble(), 0)
    ..rotate(math.pi / 2)
    ..drawImage(image, Offset.zero, Paint());
  return recorder.endRecording().toImage(image.height, image.width);
}

/// Full page: the frame shows exactly what customers will see. Closes with PNG
/// bytes, or null.
class CropScreen extends StatefulWidget {
  const CropScreen({
    required this.image,
    required this.aspect,
    required this.maxSide,
    super.key,
  });

  final ui.Image image;
  final double aspect;
  final int maxSide;

  @override
  State<CropScreen> createState() => _CropScreenState();
}

class _CropScreenState extends State<CropScreen> {
  static const _maxZoom = 5.0;

  final _view = TransformationController();
  late ui.Image _image = widget.image;
  Size _frame = Size.zero;
  Size _child = Size.zero;
  bool _busy = false;

  /// The image shape the view is centred for.
  (Size, double)? _centred;

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

  double get _zoom => _view.value.getMaxScaleOnAxis();

  void _centre() => _view.value = Matrix4.translationValues(
    (_frame.width - _child.width) / 2,
    (_frame.height - _child.height) / 2,
    0,
  );

  /// Zoom from the slider: keep the middle of the frame where it is.
  void _zoomTo(double zoom) {
    final middle = _view.toScene(_frame.center(Offset.zero));
    double keep(double v, double frame, double child) =>
        v.clamp(math.min(0, frame - child * zoom), 0).toDouble();
    final x = _frame.width / 2 - middle.dx * zoom;
    final y = _frame.height / 2 - middle.dy * zoom;
    setState(() {
      _view.value = Matrix4.identity()
        ..translateByDouble(
          keep(x, _frame.width, _child.width),
          keep(y, _frame.height, _child.height),
          0,
          1,
        )
        ..scaleByDouble(zoom, zoom, 1, 1);
    });
  }

  Future<void> _turn() async {
    final turned = await turnImage(_image);
    if (!mounted) return;
    setState(() {
      _image = turned;
      _centred = null;
    });
  }

  Future<void> _use() async {
    setState(() => _busy = true);
    try {
      final k = _image.width / _child.width;
      final a = _view.toScene(Offset.zero);
      final b = _view.toScene(_frame.bottomRight(Offset.zero));
      final whole = Offset.zero & Size(_image.width + 0.0, _image.height + 0.0);
      final cut = await cutImage(
        _image,
        Rect.fromPoints(a * k, b * k).intersect(whole),
        widget.maxSide,
      );
      final data = await cut.toByteData(format: ui.ImageByteFormat.png);
      if (mounted) Navigator.pop(context, data!.buffer.asUint8List());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Adjust photo')),
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(BSpace.lg),
        child: Column(
          children: [
            Text(
              'Drag to move, pinch or use the slider to zoom. Customers see '
              'what is inside the frame.',
              textAlign: TextAlign.center,
              style: context.bText(13, color: context.colors.s500),
            ),
            const SizedBox(height: BSpace.md),
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) {
                  final w = math.min(
                    box.maxWidth,
                    box.maxHeight * widget.aspect,
                  );
                  _frame = Size(w, w / widget.aspect);
                  final fit = math.max(
                    _frame.width / _image.width,
                    _frame.height / _image.height,
                  );
                  _child = Size(_image.width * fit, _image.height * fit);
                  final shape = (_frame, _child.width / _child.height);
                  if (_centred != shape) {
                    _centred = shape;
                    _centre();
                  }
                  return Center(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox.fromSize(
                        size: _frame,
                        child: InteractiveViewer(
                          key: const Key('crop-view'),
                          transformationController: _view,
                          constrained: false,
                          minScale: 1,
                          maxScale: _maxZoom,
                          onInteractionUpdate: (_) => setState(() {}),
                          child: SizedBox.fromSize(
                            size: _child,
                            child: RawImage(image: _image, fit: BoxFit.fill),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            Row(
              children: [
                const Icon(Icons.zoom_in_rounded),
                Expanded(
                  child: Slider(
                    key: const Key('crop-zoom'),
                    min: 1,
                    max: _maxZoom,
                    value: _zoom.clamp(1, _maxZoom),
                    label: 'Zoom',
                    onChanged: _zoomTo,
                  ),
                ),
                IconButton(
                  key: const Key('crop-turn'),
                  tooltip: 'Turn the photo',
                  onPressed: _turn,
                  icon: const Icon(Icons.rotate_90_degrees_cw_outlined),
                ),
              ],
            ),
            const SizedBox(height: BSpace.sm),
            ActionButton(
              key: const Key('crop-use'),
              label: 'Use this photo',
              onPressed: _busy ? null : _use,
            ),
          ],
        ),
      ),
    ),
  );
}
