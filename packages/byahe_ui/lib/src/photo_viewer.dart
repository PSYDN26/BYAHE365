import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Opens a photo on the full screen. Pinch, double-tap, the mouse wheel or the
/// + and - buttons zoom; drag moves a zoomed photo.
///
/// [loadUrl] runs each time the photo loads, so an expired signed link is
/// never reused.
Future<void> showPhotoViewer(
  BuildContext context, {
  required Future<String> Function() loadUrl,
  String title = 'Photo',
}) => Navigator.of(context, rootNavigator: true).push<void>(
  PageRouteBuilder<void>(
    fullscreenDialog: true,
    transitionDuration: const Duration(milliseconds: 180),
    reverseTransitionDuration: const Duration(milliseconds: 150),
    pageBuilder: (_, _, _) => PhotoViewer(loadUrl: loadUrl, title: title),
    transitionsBuilder: (_, animation, _, child) =>
        FadeTransition(opacity: animation, child: child),
  ),
);

class PhotoViewer extends StatefulWidget {
  const PhotoViewer({required this.loadUrl, this.title = 'Photo', super.key});

  final Future<String> Function() loadUrl;
  final String title;

  static const double maxZoom = 6;

  @override
  State<PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<PhotoViewer>
    with SingleTickerProviderStateMixin {
  final _view = TransformationController();
  late final _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  );
  Animation<Matrix4>? _move;
  Offset _tapAt = Offset.zero;
  Size _size = Size.zero;
  late Future<String> _url = widget.loadUrl();

  @override
  void initState() {
    super.initState();
    _anim.addListener(() {
      final m = _move;
      if (m != null) _view.value = m.value;
    });
  }

  @override
  void dispose() {
    _anim.dispose();
    _view.dispose();
    super.dispose();
  }

  double get _scale => _view.value.getMaxScaleOnAxis();

  /// Zooms to [target] and keeps the point [at] under the finger.
  void _zoomTo(double target, Offset at) {
    final scale = target.clamp(1.0, PhotoViewer.maxZoom);
    final p = _view.toScene(at);
    // The photo area always covers the screen, so no empty edge shows.
    final dx = (at.dx - p.dx * scale).clamp(_size.width * (1 - scale), 0.0);
    final dy = (at.dy - p.dy * scale).clamp(_size.height * (1 - scale), 0.0);
    final end = Matrix4.identity()
      ..translateByDouble(dx, dy, 0, 1)
      ..scaleByDouble(scale, scale, 1, 1);
    _move = Matrix4Tween(
      begin: _view.value,
      end: end,
    ).animate(CurvedAnimation(parent: _anim, curve: Curves.easeOut));
    _anim.forward(from: 0);
  }

  void _step(double factor) =>
      _zoomTo(_scale * factor, _size.center(Offset.zero));

  void _retry() {
    _view.value = Matrix4.identity();
    final next = widget.loadUrl();
    setState(() {
      _url = next;
    });
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.escape): () =>
          Navigator.maybePop(context),
    },
    child: Focus(
      autofocus: true,
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          systemOverlayStyle: SystemUiOverlayStyle.light,
          leading: IconButton(
            key: const Key('photo-close'),
            tooltip: 'Close',
            icon: const Icon(Icons.close_rounded, color: Colors.white),
            onPressed: () => Navigator.maybePop(context),
          ),
          title: Text(
            widget.title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          actions: [
            IconButton(
              key: const Key('photo-zoom-out'),
              tooltip: 'Zoom out',
              icon: const Icon(Icons.zoom_out_rounded, color: Colors.white),
              onPressed: () => _step(1 / 1.6),
            ),
            IconButton(
              key: const Key('photo-zoom-in'),
              tooltip: 'Zoom in',
              icon: const Icon(Icons.zoom_in_rounded, color: Colors.white),
              onPressed: () => _step(1.6),
            ),
            const SizedBox(width: 4),
          ],
        ),
        body: SafeArea(
          top: false,
          child: FutureBuilder<String>(
            future: _url,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const _Loading();
              }
              if (snap.hasError) return _Failed(onRetry: _retry);
              return LayoutBuilder(
                builder: (context, box) {
                  _size = box.biggest;
                  return GestureDetector(
                    onDoubleTapDown: (d) => _tapAt = d.localPosition,
                    onDoubleTap: () => _zoomTo(_scale > 1.05 ? 1 : 3, _tapAt),
                    child: InteractiveViewer(
                      key: const Key('photo-zoom'),
                      transformationController: _view,
                      minScale: 1,
                      maxScale: PhotoViewer.maxZoom,
                      onInteractionStart: (_) => _anim.stop(),
                      child: SizedBox.fromSize(
                        size: _size,
                        child: Image.network(
                          snap.data!,
                          fit: BoxFit.contain,
                          semanticLabel: widget.title,
                          loadingBuilder: (_, child, progress) =>
                              progress == null ? child : const _Loading(),
                          errorBuilder: (_, _, _) => _Failed(onRetry: _retry),
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    ),
  );
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) =>
      const Center(child: CircularProgressIndicator(color: Colors.white));
}

class _Failed extends StatelessWidget {
  const _Failed({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'The photo could not load.',
          style: TextStyle(color: Colors.white),
        ),
        const SizedBox(height: 8),
        TextButton(
          key: const Key('photo-retry'),
          onPressed: onRetry,
          style: TextButton.styleFrom(foregroundColor: Colors.white),
          child: const Text('Try again'),
        ),
      ],
    ),
  );
}
