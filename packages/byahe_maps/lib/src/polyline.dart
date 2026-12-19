import 'package:latlong2/latlong.dart';

/// Decodes an encoded polyline. OSRM `polyline6` uses [precision] 6.
List<LatLng> decodePolyline(String encoded, {int precision = 6}) {
  var factor = 1.0;
  for (var i = 0; i < precision; i++) {
    factor *= 10;
  }
  final points = <LatLng>[];
  var index = 0;
  var lat = 0;
  var lng = 0;
  while (index < encoded.length) {
    for (var axis = 0; axis < 2; axis++) {
      var result = 0;
      var shift = 0;
      int byte;
      do {
        byte = encoded.codeUnitAt(index++) - 63;
        result |= (byte & 0x1f) << shift;
        shift += 5;
      } while (byte >= 0x20 && index < encoded.length);
      final delta = (result & 1) != 0 ? ~(result >> 1) : result >> 1;
      if (axis == 0) {
        lat += delta;
      } else {
        lng += delta;
      }
    }
    points.add(LatLng(lat / factor, lng / factor));
  }
  return points;
}
