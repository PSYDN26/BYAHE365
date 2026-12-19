import 'package:byahe_maps/byahe_maps.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('decodes the Google sample (precision 5)', () {
    final pts = decodePolyline('_p~iF~ps|U_ulLnnqC_mqNvxq`@', precision: 5);
    expect(pts.map((p) => [p.latitude, p.longitude]).toList(), [
      [38.5, -120.2],
      [40.7, -120.95],
      [43.252, -126.453],
    ]);
  });

  test('empty polyline is empty', () {
    expect(decodePolyline(''), isEmpty);
  });
}
