import 'package:latlong2/latlong.dart';

/// H3 resolution used for tracking and deviation checks (D17).
const int kTrackingH3Resolution = 9;

/// Calapan City center: where a map opens when we know no better point.
const LatLng kCalapanCenter = LatLng(13.4117, 121.1803);

/// Middle of Oriental Mindoro, for the staff map of all towns. Zoom 8 shows it all.
const LatLng kProvinceCenter = LatLng(12.87, 121.19);
