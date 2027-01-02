import 'dart:async';
import 'dart:math' as math;

import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_profile/src/id_camera/id_outline.dart';
import 'package:feature_profile/src/kyc_checks/kyc_hints.dart';
import 'package:feature_profile/src/live_selfie/live_camera.dart';
import 'package:feature_profile/src/media/webp_photo.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// An ID photo in the standard size. `read` is the same picture before WebP,
/// for reading the text on the phone.
typedef IdPhoto = ({WebpPhoto photo, Uint8List read});

/// What the page returns: the photo, or the wish to pick a file instead.
sealed class IdCameraOutcome {
  const IdCameraOutcome();
}

class IdCameraDone extends IdCameraOutcome {
  const IdCameraDone(this.id);
  final IdPhoto id;
}

class IdCameraOther extends IdCameraOutcome {
  const IdCameraOther();
}

/// The ID camera with an outline (B365-087): the person fits the ID in the
/// frame, and only the frame is kept. So every ID stands upright, with the
/// same size, and nothing around it is stored.
class IdCameraScreen extends StatefulWidget {
  const IdCameraScreen({
    super.key,
    this.allowPassport = true,
    this.camera,
    this.cut = _cut,
    this.encode = toWebp,
    this.check = _quality,
  });

  /// A driver's license is always a card.
  final bool allowPassport;
  final LiveCamera? camera;
  final Future<Uint8List> Function(Uint8List jpeg, double aspect, IdShape shape)
  cut;
  final Future<WebpPhoto> Function(Uint8List jpeg) encode;
  final Future<KycHints> Function(Uint8List jpeg) check;

  static Future<Uint8List> _cut(Uint8List jpeg, double aspect, IdShape shape) =>
      compute(cutOutId, (jpeg: jpeg, aspect: aspect, shape: shape));

  static Future<KycHints> _quality(Uint8List jpeg) =>
      compute(photoQuality, jpeg);

  @override
  State<IdCameraScreen> createState() => _IdCameraScreenState();
}

enum _Phase { opening, camera, working, look, noCamera }

class _IdCameraScreenState extends State<IdCameraScreen>
    with WidgetsBindingObserver {
  late final LiveCamera _camera = widget.camera ?? DeviceLiveCamera(back: true);
  _Phase _phase = _Phase.opening;
  IdShape _shape = IdShape.card;
  late Uint8List _photo;
  String? _warning;
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_open());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The camera stops in the background: open it again after that.
    if (_phase != _Phase.camera && _phase != _Phase.opening) return;
    if (state == AppLifecycleState.paused) {
      unawaited(_camera.close());
      setState(() => _phase = _Phase.opening);
    } else if (state == AppLifecycleState.resumed &&
        _phase == _Phase.opening &&
        !_opening) {
      unawaited(_open());
    }
  }

  @override
  void dispose() {
    _closed = true;
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_camera.close());
    super.dispose();
  }

  bool _opening = false;

  Future<void> _open() async {
    _opening = true;
    if (_phase != _Phase.opening) setState(() => _phase = _Phase.opening);
    try {
      await _camera.open();
      if (_closed) {
        await _camera.close();
        return;
      }
      setState(() => _phase = _Phase.camera);
    } on Object {
      if (!_closed) setState(() => _phase = _Phase.noCamera);
    } finally {
      _opening = false;
    }
  }

  Future<void> _shoot() async {
    setState(() => _phase = _Phase.working);
    try {
      final shot = await _camera.shoot();
      final photo = await widget.cut(shot, _camera.aspect, _shape);
      final q = await widget.check(photo);
      if (_closed) return;
      setState(() {
        _photo = photo;
        _warning = q.sharp == false
            ? 'The photo looks blurry. Take it again and hold still.'
            : q.bright == false
            ? 'The photo is too dark or too bright. Move to better light.'
            : null;
        _phase = _Phase.look;
      });
    } on Object {
      if (!_closed) setState(() => _phase = _Phase.noCamera);
    }
  }

  Future<void> _use() async {
    final read = _photo;
    setState(() => _phase = _Phase.working);
    try {
      final photo = await widget.encode(read);
      if (mounted) {
        Navigator.of(context).pop(IdCameraDone((photo: photo, read: read)));
      }
    } on Object {
      if (!_closed) setState(() => _phase = _Phase.noCamera);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Photo of your ID')),
    body: SafeArea(
      child: switch (_phase) {
        _Phase.opening => const LoadingView(),
        _Phase.camera || _Phase.working => _live(),
        _Phase.look => _look(),
        _Phase.noCamera => _noCamera(),
      },
    ),
  );

  Widget _live() {
    final working = _phase == _Phase.working;
    return Padding(
      padding: const EdgeInsets.all(BSpace.lg),
      child: Column(
        children: [
          Text(
            'Fit your ID in the frame',
            style: bText(18, weight: FontWeight.w800),
          ),
          const SizedBox(height: BSpace.xs),
          Text(
            'Show the side with your picture, upright. Fill the whole frame '
            'and avoid shiny spots.',
            textAlign: TextAlign.center,
            style: bText(13, color: BColors.s600, height: 1.45),
          ),
          if (widget.allowPassport) ...[
            const SizedBox(height: BSpace.sm),
            SegmentedButton<IdShape>(
              key: const Key('id-shape'),
              showSelectedIcon: false,
              segments: [
                for (final s in IdShape.values)
                  ButtonSegment(value: s, label: Text(s.label)),
              ],
              selected: {_shape},
              onSelectionChanged: working
                  ? null
                  : (s) => setState(() => _shape = s.single),
            ),
          ],
          const SizedBox(height: BSpace.md),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) => Center(
                child: _view(box.biggest, working: working),
              ),
            ),
          ),
          const SizedBox(height: BSpace.md),
          ActionButton(
            key: const Key('id-shoot'),
            label: 'Take the photo',
            onPressed: working ? null : _shoot,
          ),
          if (kIsWeb)
            TextButton(
              onPressed: working
                  ? null
                  : () => Navigator.of(context).pop(const IdCameraOther()),
              child: const Text('Choose a photo file instead'),
            ),
        ],
      ),
    );
  }

  /// As wide as the page allows, so the frame is big. Above and below the
  /// frame the camera view may be cut off; the photo has the same middle.
  Widget _view(Size space, {required bool working}) {
    var full = Size(space.width, space.width / _camera.aspect);
    final frame = idOutline(full, _shape).height;
    if (frame > space.height * 0.94) {
      full = full * (space.height * 0.94 / frame);
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        width: full.width,
        height: math.min(full.height, space.height),
        child: OverflowBox(
          minWidth: full.width,
          maxWidth: full.width,
          minHeight: full.height,
          maxHeight: full.height,
          child: Stack(
            fit: StackFit.expand,
            children: [
              _camera.preview(),
              CustomPaint(
                key: const Key('id-outline'),
                painter: IdOutlinePainter(_shape),
              ),
              if (working) const LoadingView(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _look() => ListView(
    padding: const EdgeInsets.all(BSpace.lg),
    children: [
      Text(
        'Can you read all the text?',
        style: bText(18, weight: FontWeight.w800),
      ),
      const SizedBox(height: BSpace.xs),
      Text(
        'The name, the number and the picture must be clear, and no corner '
        'may be missing.',
        style: bText(13, color: BColors.s600, height: 1.45),
      ),
      const SizedBox(height: BSpace.md),
      ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.memory(_photo, semanticLabel: 'Your ID photo'),
      ),
      if (_warning case final w?) ...[
        const SizedBox(height: BSpace.md),
        Text(
          w,
          key: const Key('id-warning'),
          style: bText(13, weight: FontWeight.w700, color: BColors.orangeText),
        ),
      ],
      const SizedBox(height: BSpace.lg),
      ActionButton(
        key: const Key('id-use'),
        label: 'Use this photo',
        variant: _warning == null
            ? ActionButtonVariant.primary
            : ActionButtonVariant.outline,
        onPressed: _use,
      ),
      const SizedBox(height: BSpace.sm),
      ActionButton(
        key: const Key('id-again'),
        label: 'Take it again',
        variant: _warning == null
            ? ActionButtonVariant.outline
            : ActionButtonVariant.primary,
        // Open it anew: a browser stops a camera view that left the page.
        onPressed: _open,
      ),
    ],
  );

  Widget _noCamera() => Padding(
    padding: const EdgeInsets.all(BSpace.lg),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'The camera did not open',
          style: bText(18, weight: FontWeight.w800),
        ),
        const SizedBox(height: BSpace.xs),
        Text(
          'Allow the camera for Byahe365 and try again. You can also use a '
          'photo from your device: only the ID, upright, with all corners.',
          style: bText(13, color: BColors.s600, height: 1.45),
        ),
        const SizedBox(height: BSpace.lg),
        ActionButton(label: 'Try again', onPressed: _open),
        const SizedBox(height: BSpace.sm),
        ActionButton(
          key: const Key('id-other'),
          label: 'Use a photo from this device',
          variant: ActionButtonVariant.outline,
          onPressed: () async =>
              Navigator.of(context).pop(const IdCameraOther()),
        ),
      ],
    ),
  );
}

/// Darkens everything around the frame.
class IdOutlinePainter extends CustomPainter {
  const IdOutlinePainter(this.shape);
  final IdShape shape;

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(
      idOutline(size, shape),
      const Radius.circular(12),
    );
    canvas
      ..drawPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(Offset.zero & size)
          ..addRRect(r),
        Paint()..color = Colors.black54,
      )
      ..drawRRect(
        r,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
  }

  @override
  bool shouldRepaint(IdOutlinePainter old) => old.shape != shape;
}
