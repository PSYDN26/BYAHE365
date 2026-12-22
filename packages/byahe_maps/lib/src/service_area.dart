import 'package:latlong2/latlong.dart';

/// One polygon: an outer ring and optional holes. Points are lat/lng.
typedef AreaPolygon = ({List<LatLng> outer, List<List<LatLng>> holes});

/// Where we deliver, read from `core.service_area_shapes()` (GeoJSON).
///
/// The app uses it only to warn early. The server checks again on every
/// quote, order and store, so an old copy here can never let a point through.
class ServiceAreaMap {
  const ServiceAreaMap(this.polygons);

  /// Builds the map from rows of `{name, geojson}`. Bad rows are skipped.
  factory ServiceAreaMap.fromRows(List<Map<String, dynamic>> rows) {
    final out = <AreaPolygon>[];
    for (final row in rows) {
      final geo = row['geojson'];
      if (geo is Map) out.addAll(_polygonsOf(geo.cast<String, dynamic>()));
    }
    return ServiceAreaMap(out);
  }

  final List<AreaPolygon> polygons;

  bool get isEmpty => polygons.isEmpty;

  /// True when [p] is inside any polygon (and not in one of its holes).
  /// Points on the edge count as inside, like the server's `st_covers`.
  bool contains(LatLng p) {
    for (final poly in polygons) {
      if (_inRing(p, poly.outer) &&
          !poly.holes.any((h) => _inRingStrict(p, h))) {
        return true;
      }
    }
    return false;
  }

  static List<AreaPolygon> _polygonsOf(Map<String, dynamic> geo) {
    final coords = geo['coordinates'];
    try {
      return switch (geo['type']) {
        'Polygon' => [_polygon(coords as List)],
        'MultiPolygon' => [
          for (final p in coords as List) _polygon(p as List),
        ],
        _ => const [],
      };
    } on Object {
      return const [];
    }
  }

  static AreaPolygon _polygon(List<dynamic> rings) {
    final parsed = [
      for (final ring in rings)
        [
          for (final pt in ring as List)
            LatLng(
              ((pt as List)[1] as num).toDouble(),
              (pt[0] as num).toDouble(),
            ),
        ],
    ];
    return (outer: parsed.first, holes: parsed.skip(1).toList());
  }

  static bool _inRing(LatLng p, List<LatLng> ring) =>
      _onEdge(p, ring) || _inRingStrict(p, ring);

  // Ray casting (even-odd). x = longitude, y = latitude.
  static bool _inRingStrict(LatLng p, List<LatLng> ring) {
    var inside = false;
    for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
      final a = ring[i];
      final b = ring[j];
      final crosses = (a.latitude > p.latitude) != (b.latitude > p.latitude);
      if (crosses) {
        final x =
            (b.longitude - a.longitude) *
                (p.latitude - a.latitude) /
                (b.latitude - a.latitude) +
            a.longitude;
        if (p.longitude < x) inside = !inside;
      }
    }
    return inside;
  }

  static bool _onEdge(LatLng p, List<LatLng> ring) {
    const eps = 1e-9;
    for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
      final a = ring[i];
      final b = ring[j];
      final cross =
          (p.longitude - a.longitude) * (b.latitude - a.latitude) -
          (p.latitude - a.latitude) * (b.longitude - a.longitude);
      if (cross.abs() > eps) continue;
      final withinLng =
          p.longitude >=
              (a.longitude < b.longitude ? a.longitude : b.longitude) - eps &&
          p.longitude <=
              (a.longitude > b.longitude ? a.longitude : b.longitude) + eps;
      final withinLat =
          p.latitude >=
              (a.latitude < b.latitude ? a.latitude : b.latitude) - eps &&
          p.latitude <=
              (a.latitude > b.latitude ? a.latitude : b.latitude) + eps;
      if (withinLng && withinLat) return true;
    }
    return false;
  }
}
