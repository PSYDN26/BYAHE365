import 'package:byahe_maps/src/byahe_map.dart';
import 'package:byahe_maps/src/geo.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

/// Full-screen "move the map under the pin" picker. Pops with a [LatLng].
class PinPickerScreen extends StatefulWidget {
  const PinPickerScreen({
    this.initial,
    this.title = 'Pin the exact spot',
    super.key,
  });

  final LatLng? initial;
  final String title;

  /// Opens the picker and returns the chosen point, or null.
  static Future<LatLng?> open(BuildContext context, {LatLng? initial}) =>
      Navigator.of(context).push<LatLng>(
        MaterialPageRoute(builder: (_) => PinPickerScreen(initial: initial)),
      );

  @override
  State<PinPickerScreen> createState() => _PinPickerScreenState();
}

class _PinPickerScreenState extends State<PinPickerScreen> {
  late LatLng _center = widget.initial ?? kCalapanCenter;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: Stack(
      children: [
        ByaheMap(
          center: _center,
          zoom: widget.initial == null ? 14 : 17,
          onPositionChanged: (camera, _) => _center = camera.center,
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
              child: Text(
                'Move the map so the pin is on your gate or door. Riders use this spot.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
        ),
        Positioned(
          left: BSpace.lg,
          right: BSpace.lg,
          bottom: BSpace.xl,
          child: SafeArea(
            child: ActionButton(
              label: 'Use this spot',
              onPressed: () async => Navigator.of(context).pop(_center),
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
