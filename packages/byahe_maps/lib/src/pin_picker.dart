import 'package:byahe_maps/src/byahe_map.dart';
import 'package:byahe_maps/src/geo.dart';
import 'package:byahe_maps/src/my_location.dart';
import 'package:byahe_maps/src/pin_address.dart';
import 'package:byahe_maps/src/place_search.dart';
import 'package:byahe_maps/src/service_area.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

/// Full-screen "move the map under the pin" picker. Pops with a [LatLng].
///
/// "Use my current location" moves the map to the device position. The user
/// still checks the pin and taps "Use this spot" (GPS can be off by 10-100 m).
class PinPickerScreen extends StatefulWidget {
  const PinPickerScreen({
    this.initial,
    this.title = 'Pin the exact spot',
    this.startWithMyLocation = false,
    this.locationSource = const DeviceLocationSource(),
    this.serviceArea,
    this.placeSearch,
    this.onSuggestPlace,
    this.onReportPlace,
    this.addressAt,
    this.initialZoom,
    this.startNote,
    super.key,
  });

  /// Shown at the start in place of the general help, for example what the
  /// pin was put on.
  final String? startNote;

  /// Opens the "suggest a place" form at the current pin (ENH-004).
  final Future<void> Function(BuildContext context, LatLng at)? onSuggestPlace;

  /// Opens "report a wrong place" for a search result (ENH-004).
  final Future<void> Function(BuildContext context, PlaceHit hit)?
  onReportPlace;

  final LatLng? initial;

  /// When given, the address under the pin is shown while the map moves.
  final PinAddressFinder? addressAt;

  /// Zoom at the start. Null = close up on [initial], else the whole town.
  final double? initialZoom;

  /// When given, a search field finds landmarks and moves the map (ENH-003).
  final PlaceSearcher? placeSearch;

  /// When given, a pin outside these areas cannot be used (the server checks
  /// again). Null = no early check (shapes not loaded).
  final ServiceAreaMap? serviceArea;
  final String title;

  /// Ask for the device location as soon as the screen opens.
  final bool startWithMyLocation;
  final LocationSource locationSource;

  /// Opens the picker and returns the chosen point, or null.
  static Future<LatLng?> open(
    BuildContext context, {
    LatLng? initial,
    String title = 'Pin the exact spot',
    bool startWithMyLocation = false,
    LocationSource locationSource = const DeviceLocationSource(),
    ServiceAreaMap? serviceArea,
    PlaceSearcher? placeSearch,
    Future<void> Function(BuildContext context, LatLng at)? onSuggestPlace,
    Future<void> Function(BuildContext context, PlaceHit hit)? onReportPlace,
    PinAddressFinder? addressAt,
    double? initialZoom,
    String? startNote,
  }) => Navigator.of(context).push<LatLng>(
    MaterialPageRoute(
      builder: (_) => PinPickerScreen(
        initial: initial,
        title: title,
        startWithMyLocation: startWithMyLocation,
        locationSource: locationSource,
        serviceArea: serviceArea,
        placeSearch: placeSearch,
        onSuggestPlace: onSuggestPlace,
        onReportPlace: onReportPlace,
        addressAt: addressAt,
        initialZoom: initialZoom,
        startNote: startNote,
      ),
    ),
  );

  @override
  State<PinPickerScreen> createState() => _PinPickerScreenState();
}

class _PinPickerScreenState extends State<PinPickerScreen> {
  final _map = MapController();
  late final _at = ValueNotifier<LatLng>(widget.initial ?? kCalapanCenter);
  LatLng get _center => _at.value;
  set _center(LatLng p) => _at.value = p;
  bool _locating = false;
  LocationResult? _last;
  PlaceHit? _picked;
  late bool _inside = _isInside(_center);

  bool _isInside(LatLng p) {
    final area = widget.serviceArea;
    return area == null || area.isEmpty || area.contains(p);
  }

  void _moved(LatLng center) {
    _center = center;
    if (_picked != null && _distance(center, _picked!.point) > 30) {
      setState(() => _picked = null);
    }
    final inside = _isInside(center);
    if (inside != _inside) setState(() => _inside = inside);
  }

  @override
  void initState() {
    super.initState();
    if (widget.startWithMyLocation) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _useMyLocation());
    }
  }

  @override
  void dispose() {
    _map.dispose();
    _at.dispose();
    super.dispose();
  }

  static const _distance = Distance();

  void _goTo(PlaceHit hit) {
    _center = hit.point;
    _inside = _isInside(hit.point);
    try {
      _map.move(hit.point, 18);
    } on Object {
      // Map not laid out yet; the next build starts at _center.
    }
    setState(() {
      _picked = hit;
      _last = null;
    });
  }

  Future<void> _useMyLocation() async {
    if (_locating) return;
    setState(() {
      _locating = true;
      _last = null;
      _picked = null;
    });
    final result = await widget.locationSource.current();
    if (!mounted) return;
    if (result case LocationFix(:final point)) {
      _center = point;
      _inside = _isInside(point);
      try {
        _map.move(point, 17);
      } on Object {
        // Map not laid out yet; the next build starts at _center.
      }
    }
    setState(() {
      _locating = false;
      _last = result;
    });
  }

  Widget _note(BuildContext context) {
    final text = Theme.of(context).textTheme.bodySmall;
    if (!_inside) {
      return Text(
        'This spot is outside our service area. Move the pin inside the '
        'shaded area we serve.',
        key: const Key('pin-outside-area'),
        style: text?.copyWith(
          color: BColors.orangeText,
          fontWeight: FontWeight.w700,
        ),
      );
    }
    if (_picked case final hit?) {
      return Text(
        'Moved to ${hit.name}. Move the map so the pin is on the exact gate '
        'or door, then tap "Use this spot".',
        key: const Key('pin-place-picked'),
        style: text,
      );
    }
    final last = _last;
    return switch (last) {
      LocationProblem() => Column(
        key: const Key('pin-location-problem'),
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(last.message, style: text),
          if (last.needsSettings)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                key: const Key('pin-open-settings'),
                onPressed: () => widget.locationSource.openSettings(last.kind),
                child: const Text('Open settings'),
              ),
            ),
        ],
      ),
      LocationFix(:final accuracyM) when last.isRough => Text(
        'Your location is approximate (about ${accuracyM.round()} m). '
        'Move the map so the pin is on the exact gate or door.',
        key: const Key('pin-location-rough'),
        style: text,
      ),
      LocationFix() => Text(
        'We moved the pin to your location. Check that it is on your gate '
        'or door, then tap "Use this spot".',
        key: const Key('pin-location-found'),
        style: text,
      ),
      null => Text(
        widget.startNote ??
            'Move the map so the pin is on your gate or door. Riders use this '
                'spot.',
        key: const Key('pin-help'),
        style: text,
      ),
    };
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: Stack(
      children: [
        ByaheMap(
          controller: _map,
          center: _center,
          zoom: widget.initialZoom ?? (widget.initial == null ? 14 : 17),
          onPositionChanged: (camera, _) => _moved(camera.center),
          children: [
            if (widget.serviceArea case final area? when !area.isEmpty)
              PolygonLayer(
                polygons: [
                  for (final p in area.polygons)
                    Polygon(
                      points: p.outer,
                      holePointsList: p.holes,
                      color: BColors.green.withValues(alpha: 0.06),
                      borderColor: BColors.green,
                      borderStrokeWidth: 2,
                    ),
                ],
              ),
          ],
        ),
        const IgnorePointer(
          child: Center(
            child: Padding(
              padding: EdgeInsets.only(bottom: 40),
              child: Icon(
                Icons.location_on_rounded,
                size: 48,
                color: BColors.orange,
              ),
            ),
          ),
        ),
        Positioned(
          left: BSpace.lg,
          right: BSpace.lg,
          top: BSpace.lg,
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(BSpace.md),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.placeSearch case final search?) ...[
                    PlaceSearchBox(
                      search: search,
                      near: () => _center,
                      onPicked: _goTo,
                      onSuggest: widget.onSuggestPlace == null
                          ? null
                          : () => widget.onSuggestPlace!(context, _center),
                      onReport: widget.onReportPlace == null
                          ? null
                          : (hit) => widget.onReportPlace!(context, hit),
                    ),
                    const SizedBox(height: BSpace.sm),
                  ],
                  _note(context),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          left: BSpace.lg,
          right: BSpace.lg,
          bottom: BSpace.xl,
          child: SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.addressAt case final find?) ...[
                  PinAddressBar(at: _at, find: find),
                  const SizedBox(height: BSpace.sm),
                ],
                OutlinedButton.icon(
                  key: const Key('pin-my-location'),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: _locating ? null : _useMyLocation,
                  icon: _locating
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.my_location_rounded),
                  label: Text(
                    _locating ? 'Finding you…' : 'Use my current location',
                  ),
                ),
                const SizedBox(height: BSpace.sm),
                ActionButton(
                  key: const Key('pin-use-spot'),
                  label: _inside ? 'Use this spot' : 'Outside service area',
                  onPressed: _inside
                      ? () async => Navigator.of(context).pop(_center)
                      : null,
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

/// Small read-only map with one pin, for previews.
class PinPreview extends StatelessWidget {
  const PinPreview({required this.point, this.height = 140, super.key});

  final LatLng point;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(BRadius.control),
      child: IgnorePointer(
        child: ByaheMap(
          center: point,
          zoom: 17,
          children: [
            MarkerLayer(
              markers: [
                Marker(
                  point: point,
                  width: 40,
                  height: 40,
                  alignment: Alignment.topCenter,
                  child: const Icon(
                    Icons.location_on_rounded,
                    size: 40,
                    color: BColors.orange,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
