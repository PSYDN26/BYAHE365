import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../core/theme.dart';
import '../geo/geo.dart';
import '../geo/roads.dart';

/// Set --dart-define=OSM_TILES=true to show real map tiles.
/// The prototype preview draws a sample road map so it works offline.
const useTiles = bool.fromEnvironment('OSM_TILES');

class MapPin {
  final LatLng at;
  final IconData icon;
  final Color color;
  final String? label;
  const MapPin(this.at, this.icon, this.color, {this.label});
}

class HexLayerData {
  final Iterable<Hex> cells;
  final Color fill;
  final Color border;
  const HexLayerData(this.cells, this.fill, this.border);
}

class ByaheMap extends StatelessWidget {
  final List<LatLng> fit;
  final List<RouteOption> routes;
  final int selectedRoute;
  final List<LatLng>? straightLine;
  final List<LatLng>? traveled;
  final List<HexLayerData> hexes;
  final List<MapPin> pins;
  final bool interactive;
  final EdgeInsets padding;

  const ByaheMap({
    super.key,
    required this.fit,
    this.routes = const [],
    this.selectedRoute = 0,
    this.straightLine,
    this.traveled,
    this.hexes = const [],
    this.pins = const [],
    this.interactive = true,
    this.padding = const EdgeInsets.all(48),
  });

  @override
  Widget build(BuildContext context) {
    final net = RoadNet.I;
    return FlutterMap(
      options: MapOptions(
        backgroundColor: const Color(0xFFF2F0EA),
        initialCameraFit: CameraFit.coordinates(
          coordinates: fit,
          padding: padding,
          maxZoom: 17,
        ),
        interactionOptions: InteractionOptions(
          flags: interactive
              ? InteractiveFlag.all & ~InteractiveFlag.rotate
              : InteractiveFlag.none,
        ),
      ),
      children: [
        if (useTiles)
          TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'com.byahe365.app',
          )
        else ...[
          PolygonLayer(
            polygons: [
              // Sample sea area to the north-east.
              Polygon(
                points: [
                  Proj.toLatLng(-2600, 1650),
                  Proj.toLatLng(900, 1650),
                  Proj.toLatLng(2200, 900),
                  Proj.toLatLng(3800, 1100),
                  Proj.toLatLng(3800, 3400),
                  Proj.toLatLng(-2600, 3400),
                ],
                color: const Color(0xFFCFE6EE),
              ),
              Polygon(
                points: [
                  Proj.toLatLng(-900, -1300),
                  Proj.toLatLng(-300, -1300),
                  Proj.toLatLng(-300, -800),
                  Proj.toLatLng(-900, -800),
                ],
                color: const Color(0xFFDDEBD3),
              ),
            ],
          ),
          PolylineLayer(
            polylines: [
              for (final r in net.roads)
                Polyline(
                  points: r,
                  color: const Color(0xFFDAD6CC),
                  strokeWidth: 7,
                ),
              for (final r in net.roads)
                Polyline(points: r, color: Colors.white, strokeWidth: 4.5),
              for (final r in net.mainRoads)
                Polyline(
                  points: r,
                  color: const Color(0xFFE8C988),
                  strokeWidth: 9,
                ),
              for (final r in net.mainRoads)
                Polyline(
                  points: r,
                  color: const Color(0xFFFCE7B2),
                  strokeWidth: 6,
                ),
            ],
          ),
        ],
        if (hexes.isNotEmpty)
          PolygonLayer(
            polygons: [
              for (final layer in hexes)
                for (final h in layer.cells)
                  Polygon(
                    points: hexGridBoundary(h),
                    color: layer.fill,
                    borderColor: layer.border,
                    borderStrokeWidth: 1,
                  ),
            ],
          ),
        if (straightLine != null)
          PolylineLayer(
            polylines: [
              Polyline(
                points: straightLine!,
                color: BColors.muted,
                strokeWidth: 2.5,
                pattern: StrokePattern.dashed(segments: const [8, 7]),
              ),
            ],
          ),
        if (routes.isNotEmpty)
          PolylineLayer(
            polylines: [
              for (var i = 0; i < routes.length; i++)
                if (i != selectedRoute)
                  Polyline(
                    points: routes[i].points,
                    color: const Color(0xFF9DB7B2),
                    strokeWidth: 5,
                    borderColor: Colors.white,
                    borderStrokeWidth: 1.5,
                  ),
              Polyline(
                points: routes[selectedRoute].points,
                color: BColors.green,
                strokeWidth: 6,
                borderColor: Colors.white,
                borderStrokeWidth: 2,
              ),
            ],
          ),
        if (traveled != null && traveled!.length > 1)
          PolylineLayer(
            polylines: [
              Polyline(
                points: traveled!,
                color: BColors.orange,
                strokeWidth: 6,
              ),
            ],
          ),
        MarkerLayer(
          markers: [
            for (final p in pins)
              Marker(
                point: p.at,
                width: 40,
                height: 40,
                child: Container(
                  decoration: BoxDecoration(
                    color: p.color,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 3),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x33000000),
                        blurRadius: 6,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Icon(p.icon, color: Colors.white, size: 18),
                ),
              ),
          ],
        ),
        Align(
          alignment: Alignment.bottomLeft,
          child: Container(
            margin: const EdgeInsets.all(6),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            color: Colors.white70,
            child: Text(
              useTiles ? '© OpenStreetMap' : 'Sample map · not real roads',
              style: const TextStyle(fontSize: 10, color: BColors.muted),
            ),
          ),
        ),
      ],
    );
  }
}

List<LatLng> hexGridBoundary(Hex h) => const HexGrid().boundary(h);
