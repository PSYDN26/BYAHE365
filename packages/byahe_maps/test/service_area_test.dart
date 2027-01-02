import 'package:byahe_maps/byahe_maps.dart';
import 'package:flutter_test/flutter_test.dart';

// The pilot outline from the migration (lng, lat pairs).
const Map<String, Object> _mindoro = {
  'type': 'MultiPolygon',
  'coordinates': [
    [
      [
        [121.02, 13.56],
        [121.30, 13.56],
        [121.62, 13.10],
        [121.58, 12.60],
        [121.35, 12.22],
        [121.05, 12.20],
        [120.95, 12.60],
        [121.00, 13.10],
        [120.85, 13.50],
        [121.02, 13.56],
      ],
    ],
  ],
};

void main() {
  final area = ServiceAreaMap.fromRows([
    {'name': 'Oriental Mindoro', 'geojson': _mindoro},
  ]);

  test('Calapan is inside, Manila is outside', () {
    expect(area.contains(const LatLng(13.4115, 121.1803)), isTrue);
    expect(area.contains(const LatLng(14.5995, 120.9842)), isFalse);
  });

  test('a point on the edge counts as inside (like st_covers)', () {
    expect(area.contains(const LatLng(13.56, 121.10)), isTrue);
  });

  test('holes are outside', () {
    final withHole = ServiceAreaMap.fromRows([
      {
        'name': 'Ring',
        'geojson': {
          'type': 'Polygon',
          'coordinates': [
            [
              [121.0, 13.0],
              [121.4, 13.0],
              [121.4, 13.4],
              [121.0, 13.4],
              [121.0, 13.0],
            ],
            [
              [121.1, 13.1],
              [121.3, 13.1],
              [121.3, 13.3],
              [121.1, 13.3],
              [121.1, 13.1],
            ],
          ],
        },
      },
    ]);
    expect(withHole.contains(const LatLng(13.2, 121.2)), isFalse);
    expect(withHole.contains(const LatLng(13.05, 121.05)), isTrue);
  });

  test('bad rows are skipped, not trusted', () {
    final map = ServiceAreaMap.fromRows([
      {'name': 'Broken', 'geojson': 'nope'},
      {
        'name': 'Point',
        'geojson': {
          'type': 'Point',
          'coordinates': [121.1, 13.4],
        },
      },
    ]);
    expect(map.isEmpty, isTrue);
  });
}
