import 'dart:async';

import 'package:byahe_ui/byahe_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

/// Map tile source, read from `--dart-define MAP_TILE_URL`.
///
/// Staging may use the public OpenStreetMap tiles for light testing only.
/// Production must use our own tiles or a paid/free-tier key (OSM tile policy).
abstract final class MapTiles {
  static const url = String.fromEnvironment(
    'MAP_TILE_URL',
    defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
  );

  /// Sent with every tile request, as the OSM policy asks.
  static const userAgentPackage = 'com.byahe365.app';
}

/// The one map widget. Always shows OpenStreetMap attribution (licence rule).
///
/// Map pictures that did not load (weak signal, a locked phone) are asked for
/// again after a while and when the app is opened again (B365-117).
class ByaheMap extends StatefulWidget {
  const ByaheMap({
    required this.center,
    this.zoom = 16,
    this.controller,
    this.onPositionChanged,
    this.onTap,
    this.children = const [],
    super.key,
  });

  final LatLng center;
  final double zoom;
  final MapController? controller;
  final void Function(MapCamera camera, bool hasGesture)? onPositionChanged;

  /// Called with the map point that was tapped.
  final void Function(LatLng point)? onTap;
  final List<Widget> children;

  /// How long to wait before the missing map pictures are asked for again.
  static const retryAfter = Duration(seconds: 15);

  @override
  State<ByaheMap> createState() => _ByaheMapState();
}

class _ByaheMapState extends State<ByaheMap> {
  final _again = StreamController<void>.broadcast();
  late final AppLifecycleListener _life;
  Timer? _timer;
  bool _missing = false;
  bool _hidden = false;

  @override
  void initState() {
    super.initState();
    _life = AppLifecycleListener(
      onHide: () {
        _hidden = true;
        _timer?.cancel();
        _timer = null;
      },
      onShow: () {
        _hidden = false;
        if (_missing) _reload();
      },
    );
  }

  void _failed() {
    _missing = true;
    if (!mounted || _hidden) return;
    _timer ??= Timer(ByaheMap.retryAfter, _reload);
  }

  void _reload() {
    _timer?.cancel();
    _timer = null;
    _missing = false;
    _again.add(null);
  }

  @override
  void dispose() {
    _life.dispose();
    _timer?.cancel();
    unawaited(_again.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FlutterMap(
    mapController: widget.controller,
    options: MapOptions(
      initialCenter: widget.center,
      initialZoom: widget.zoom,
      minZoom: 8,
      maxZoom: 19,
      interactionOptions: const InteractionOptions(
        flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
      ),
      onPositionChanged: widget.onPositionChanged,
      onTap: widget.onTap == null ? null : (_, point) => widget.onTap!(point),
    ),
    children: [
      TileLayer(
        urlTemplate: MapTiles.url,
        userAgentPackageName: MapTiles.userAgentPackage,
        evictErrorTileStrategy: EvictErrorTileStrategy.dispose,
        errorTileCallback: (_, _, _) => _failed(),
        reset: _again.stream,
      ),
      ...widget.children,
      SimpleAttributionLayer(
        builder: (_) => const Text('© OpenStreetMap contributors'),
        backgroundColor: const Color(0xCCFFFFFF),
      ),
    ],
  );
}

/// Route line in brand teal.
PolylineLayer routeLayer(List<LatLng> points) => PolylineLayer(
  polylines: [
    Polyline(
      points: points,
      strokeWidth: 5,
      color: BColors.green,
      borderStrokeWidth: 2,
      borderColor: Colors.white,
    ),
  ],
);

/// A map pin: where, colour and icon.
typedef MapPin = ({LatLng at, Color color, IconData icon});

/// Pins (pickup, drop-off, rider) drawn on top of the map.
MarkerLayer pinsLayer(List<MapPin> pins) => MarkerLayer(
  markers: [
    for (final p in pins)
      Marker(
        point: p.at,
        width: 40,
        height: 40,
        alignment: Alignment.topCenter,
        child: Icon(p.icon, color: p.color, size: 40),
      ),
  ],
);
