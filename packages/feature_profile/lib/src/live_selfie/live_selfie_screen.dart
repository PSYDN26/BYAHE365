import 'dart:async';
import 'dart:math' as math;

import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_profile/src/live_selfie/face_reader.dart';
import 'package:feature_profile/src/live_selfie/live_camera.dart';
import 'package:feature_profile/src/live_selfie/live_screen.dart';
import 'package:feature_profile/src/live_selfie/live_steps.dart';
import 'package:feature_profile/src/media/webp_photo.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// A finished live selfie: the sheet with all pictures, the straight picture
/// alone (for the photo checks) and what was seen.
typedef LiveSelfie = ({WebpPhoto photo, Uint8List first, LiveResult result});

/// What the page returns. `plainCamera` = our camera page did not work here,
/// so take a normal selfie; staff then look closer.
sealed class LiveSelfieOutcome {
  const LiveSelfieOutcome();
}

class LiveSelfieDone extends LiveSelfieOutcome {
  const LiveSelfieDone(this.selfie);
  final LiveSelfie selfie;
}

class LiveSelfiePlainCamera extends LiveSelfieOutcome {
  const LiveSelfiePlainCamera();
}

/// The server compares faces and reads the light on this picture: fine detail.
Future<WebpPhoto> _sheetToWebp(Uint8List jpeg) => toWebp(jpeg, quality: 90);

/// The live selfie, no ID in the hand (B365-081, B365-082). Oval, head turn,
/// closer, then the whole screen shines red, green and blue on the face. No
/// step can lock a person out: each can be skipped after a while, and staff
/// decide then.
class LiveSelfieScreen extends StatefulWidget {
  const LiveSelfieScreen({
    super.key,
    this.camera,
    this.screen,
    this.faces = readFaces,
    this.encode = _sheetToWebp,
    this.random,
    this.skipAfter = const Duration(seconds: 15),
    this.pause = const Duration(milliseconds: 250),
    this.colorTime = const Duration(milliseconds: 1000),
  });

  final LiveCamera? camera;
  final LiveScreen? screen;
  final Future<List<FaceSpot>> Function(Uint8List jpeg) faces;
  final Future<WebpPhoto> Function(Uint8List jpeg) encode;
  final math.Random? random;
  final Duration skipAfter;
  final Duration pause;

  /// How long a color shines before the picture. Never under 400 ms: more
  /// than three flashes in a second can trigger seizures.
  final Duration colorTime;

  @override
  State<LiveSelfieScreen> createState() => _LiveSelfieScreenState();
}

enum _Phase { intro, opening, steps, saving, noCamera }

class _LiveSelfieScreenState extends State<LiveSelfieScreen>
    with WidgetsBindingObserver {
  late final LiveCamera _camera = widget.camera ?? DeviceLiveCamera();
  late final LiveScreen _screen = widget.screen ?? DeviceLiveScreen();
  late final math.Random _random = widget.random ?? math.Random.secure();

  _Phase _phase = _Phase.intro;
  bool _useColors = true;
  LiveStep _step = LiveStep.oval;
  late List<LiveStep> _order;

  /// Covers everything, also the top bar, while the screen is the lamp.
  Color? _light;
  String _lightText = '';
  String _hint = '';
  bool _canSkip = false;
  bool _skip = false;
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The camera stops in the background: start over instead of hanging.
    if (state == AppLifecycleState.paused && _phase == _Phase.steps) {
      Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    _closed = true;
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_camera.close());
    unawaited(_screen.restore());
    super.dispose();
  }

  Future<void> _start() async {
    setState(() => _phase = _Phase.opening);
    try {
      await _camera.open();
      if (_closed) {
        await _camera.close();
        return;
      }
    } on Object {
      if (mounted) setState(() => _phase = _Phase.noCamera);
      return;
    }
    setState(() {
      _phase = _Phase.steps;
      _order = [
        LiveStep.oval,
        LiveStep.turn,
        LiveStep.closer,
        if (_useColors) LiveStep.colors,
      ];
    });
    try {
      await _run();
    } on Object {
      unawaited(_screen.restore());
      if (mounted && !_closed) {
        setState(() {
          _light = null;
          _phase = _Phase.noCamera;
        });
      }
    }
  }

  Future<void> _run() async {
    Uint8List? first;
    FaceSpot? firstFace;
    Uint8List? closer;
    Uint8List? turned;
    final seen = <LiveStep>{};
    var looks = const <LiveLook>[];
    for (final step in _order) {
      if (step == LiveStep.colors) {
        looks = await _runColors();
        if (_closed) return;
        continue;
      }
      final r = await _runStep(step, firstFace);
      if (r == null) return;
      if (r.face != null) seen.add(step);
      switch (step) {
        case LiveStep.oval:
          first = r.shot;
          firstFace = r.face;
        case LiveStep.closer:
          closer = r.shot;
        case LiveStep.turn:
          turned = r.shot;
        case LiveStep.colors:
      }
    }
    if (_closed || first == null) return;
    setState(() {
      _phase = _Phase.saving;
    });
    final built = await compute(
      buildLiveSheet,
      LiveShots(
        first: first,
        face: firstFace,
        closer: closer,
        turn: turned,
        looks: looks,
      ),
    );
    final photo = await widget.encode(built.sheet);
    if (!mounted) return;
    Navigator.of(context).pop(
      LiveSelfieDone((
        photo: photo,
        first: built.first,
        result: LiveResult(
          oval: seen.contains(LiveStep.oval),
          closer: seen.contains(LiveStep.closer),
          turn: seen.contains(LiveStep.turn),
          colors:
              looks.length == liveColorCount &&
              looks.every((l) => l.face != null),
        ),
      )),
    );
  }

  /// Takes pictures until the step is seen or the person skips it. Null when
  /// the page closed. `face` is null when the step was not seen.
  Future<({Uint8List shot, FaceSpot? face})?> _runStep(
    LiveStep step,
    FaceSpot? first,
  ) async {
    setState(() {
      _step = step;
      _hint = _ask(step);
      _canSkip = false;
      _skip = false;
    });
    final timer = Timer(widget.skipAfter, () {
      if (mounted) setState(() => _canSkip = true);
    });
    try {
      while (!_closed) {
        final shot = await _camera.shoot();
        if (_closed) return null;
        if (_skip) return (shot: shot, face: null);
        List<FaceSpot>? faces;
        try {
          faces = await widget.faces(shot);
        } on Object {
          // This device can't find faces: the person taps to go on.
        }
        if (_closed) return null;
        if (faces == null) {
          setState(() => _canSkip = true);
        } else {
          final c = checkStep(step, faces, first: first);
          if (c.done) return (shot: shot, face: faces.single);
          setState(() => _hint = c.hint);
        }
        await Future<void>.delayed(widget.pause);
      }
      return null;
    } finally {
      timer.cancel();
    }
  }

  /// The whole screen shines in [liveColorCount] colors at full brightness.
  /// Once more when the face was lost on the way. The server then checks that
  /// these colors, in this order, show on the skin and in the eyes.
  Future<List<LiveLook>> _runColors() async {
    var looks = const <LiveLook>[];
    try {
      await _screen.light();
      for (var round = 0; round < 2; round++) {
        if (_closed) return looks;
        setState(() {
          _step = LiveStep.colors;
          _canSkip = false;
          _light = Colors.white;
          _lightText = round == 0
              ? 'Stay this close and hold still.\n'
                    'The whole screen will change color.'
              : 'We lost your face. Stay close and hold still.\n'
                    'One more time.';
        });
        await Future<void>.delayed(widget.colorTime * 2);
        if (_closed) return looks;
        // Fixed on the white light, so the camera does not hide the colors.
        await _camera.holdExposure();
        var facesWork = true;
        final now = <LiveLook>[];
        for (final c in liveColorOrder(_random)) {
          if (_closed) return looks;
          setState(() {
            _light = Color(c.argb);
            _lightText = '';
          });
          await Future<void>.delayed(widget.colorTime);
          if (_closed) return looks;
          final shot = await _camera.shoot();
          FaceSpot? face;
          try {
            final f = await widget.faces(shot);
            face = f.length == 1 ? f.single : null;
          } on Object {
            facesWork = false;
          }
          now.add((color: c, shot: shot, face: face));
        }
        looks = now;
        if (!facesWork || looks.every((l) => l.face != null)) break;
      }
      return looks;
    } finally {
      await _screen.restore();
      if (mounted && !_closed) setState(() => _light = null);
    }
  }

  String _ask(LiveStep s) => switch (s) {
    LiveStep.oval => 'Put your face in the oval.',
    LiveStep.closer => 'Slowly move closer to the camera.',
    LiveStep.turn => 'Slowly turn your head to one side.',
    LiveStep.colors => 'Hold still and look at the camera.',
  };

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Scaffold(
        appBar: AppBar(title: const Text('Live selfie')),
        body: switch (_phase) {
          _Phase.intro => _intro(),
          _Phase.noCamera => _noCamera(),
          _Phase.opening => const LoadingView(),
          _Phase.steps || _Phase.saving => _live(),
        },
      ),
      // Over the camera view, not instead of it: a browser stops a camera
      // view that leaves the page.
      if (_light case final light?)
        Positioned.fill(
          child: Material(
            key: const Key('live-light'),
            color: light,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(BSpace.lg),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    _lightText,
                    textAlign: TextAlign.center,
                    style: bText(20, weight: FontWeight.w800, height: 1.4),
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );

  Widget _intro() => ListView(
    padding: const EdgeInsets.all(BSpace.lg),
    children: [
      Text(
        'Take a short live selfie',
        style: bText(20, weight: FontWeight.w800),
      ),
      const SizedBox(height: BSpace.xs),
      Text(
        'You do not need to hold your ID. It takes less than a minute.',
        style: bText(13, color: BColors.s600, height: 1.45),
      ),
      const SizedBox(height: BSpace.lg),
      for (final (icon, text) in const [
        (FA.faceSmile, 'Put your face in the oval'),
        (FA.arrowsLeftRight, 'Turn your head to one side'),
        (FA.magnifyingGlassPlus, 'Move closer to the camera'),
        (FA.palette, 'Hold still while the whole screen changes color'),
      ])
        Padding(
          padding: const EdgeInsets.only(bottom: BSpace.sm),
          child: Row(
            children: [
              IconTile(icon, size: 38, iconSize: 15),
              const SizedBox(width: BSpace.md),
              Expanded(
                child: Text(text, style: bText(14, weight: FontWeight.w700)),
              ),
            ],
          ),
        ),
      const SizedBox(height: BSpace.sm),
      Text(
        kIsWeb
            ? 'Stay out of bright sunlight. Turn your screen brightness all '
                  'the way up. Take off your cap, mask and glasses.'
            : 'Stay out of bright sunlight. Your screen gets very bright for '
                  'a few seconds. Take off your cap, mask and glasses.',
        style: bText(12, color: BColors.s500, height: 1.45),
      ),
      SwitchListTile(
        key: const Key('use-colors'),
        contentPadding: EdgeInsets.zero,
        value: _useColors,
        title: const Text('Screen color check'),
        subtitle: const Text(
          'The screen shines red, green and blue, about one color a second. '
          'Turn this off if you are sensitive to light changes. Our staff '
          'then check your selfie.',
        ),
        onChanged: (v) => setState(() => _useColors = v),
      ),
      const SizedBox(height: BSpace.md),
      ActionButton(
        key: const Key('live-start'),
        label: 'Start',
        onPressed: _start,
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
          'Allow the camera for Byahe365 and try again. You can also take a '
          'normal selfie. Our staff then check it, which takes longer.',
          style: bText(13, color: BColors.s600, height: 1.45),
        ),
        const SizedBox(height: BSpace.lg),
        ActionButton(label: 'Try again', onPressed: _start),
        const SizedBox(height: BSpace.sm),
        ActionButton(
          key: const Key('live-plain'),
          label: 'Take a normal selfie',
          variant: ActionButtonVariant.outline,
          onPressed: () async =>
              Navigator.of(context).pop(const LiveSelfiePlainCamera()),
        ),
      ],
    ),
  );

  Widget _live() {
    final saving = _phase == _Phase.saving;
    final closer = _step == LiveStep.closer;
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(BSpace.lg),
      child: Column(
        children: [
          if (!saving)
            Text(
              'Step ${_order.indexOf(_step) + 1} of ${_order.length}',
              style: bText(12, weight: FontWeight.w700, color: BColors.s700),
            ),
          const SizedBox(height: BSpace.xs),
          Semantics(
            liveRegion: true,
            child: Text(
              saving ? 'Saving your selfie…' : _hint,
              key: const Key('live-hint'),
              textAlign: TextAlign.center,
              style: bText(18, weight: FontWeight.w800),
            ),
          ),
          const SizedBox(height: BSpace.md),
          Expanded(
            child: Center(
              child: AnimatedFractionallySizedBox(
                duration: const Duration(milliseconds: 400),
                heightFactor: closer ? 1 : 0.8,
                child: AspectRatio(
                  aspectRatio: 3 / 4,
                  child: saving
                      ? const LoadingView()
                      : ClipOval(
                          child: FittedBox(
                            fit: BoxFit.cover,
                            child: SizedBox(
                              width: 300 * _camera.aspect,
                              height: 300,
                              child: _camera.preview(),
                            ),
                          ),
                        ),
                ),
              ),
            ),
          ),
          SizedBox(
            height: 56,
            child: _canSkip && !saving
                ? TextButton(
                    key: const Key('live-skip'),
                    onPressed: _skip
                        ? null
                        : () => setState(() => _skip = true),
                    child: Text(
                      _step == LiveStep.oval
                          ? 'Take the picture now'
                          : 'Go on without this step',
                    ),
                  )
                : null,
          ),
        ],
      ),
    );
  }
}
