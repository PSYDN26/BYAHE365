import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

/// Local flat projection around Calapan City. Good enough for a few km.
/// The real app uses H3 (h3 package in Dart, h3-pg in Supabase).
class Proj {
  static const origin = LatLng(13.4117, 121.1803);
  static final _mx = 111320 * math.cos(origin.latitude * math.pi / 180);
  static const _my = 110540.0;

  static math.Point<double> toXY(LatLng p) => math.Point(
    (p.longitude - origin.longitude) * _mx,
    (p.latitude - origin.latitude) * _my,
  );

  static LatLng toLatLng(double x, double y) =>
      LatLng(origin.latitude + y / _my, origin.longitude + x / _mx);
}

/// One hex cell (axial coordinates). Pointy-top.
class Hex {
  final int q, r;
  const Hex(this.q, this.r);

  @override
  bool operator ==(Object other) =>
      other is Hex && other.q == q && other.r == r;
  @override
  int get hashCode => Object.hash(q, r);

  int distanceTo(Hex o) =>
      ((q - o.q).abs() + (r - o.r).abs() + (q + r - o.q - o.r).abs()) ~/ 2;

  /// A short id that looks like an H3 index in the UI.
  String get id {
    final a = (q + 5000).toRadixString(16).padLeft(4, '0');
    final b = (r + 5000).toRadixString(16).padLeft(4, '0');
    return '89$a${b}fff';
  }
}

/// Hex grid with the same cell size as H3 resolution 9 (edge about 174 m).
class HexGrid {
  final double size;
  const HexGrid({this.size = 174});

  static const h3Resolution = 9;

  Hex cellOf(LatLng p) {
    final xy = Proj.toXY(p);
    final q = (math.sqrt(3) / 3 * xy.x - 1 / 3 * xy.y) / size;
    final r = (2 / 3 * xy.y) / size;
    return _round(q, r);
  }

  LatLng center(Hex h) {
    final x = size * (math.sqrt(3) * h.q + math.sqrt(3) / 2 * h.r);
    final y = size * (1.5 * h.r);
    return Proj.toLatLng(x, y);
  }

  List<LatLng> boundary(Hex h) {
    final c = Proj.toXY(center(h));
    return List.generate(6, (i) {
      final a = (60 * i - 30) * math.pi / 180;
      return Proj.toLatLng(c.x + size * math.cos(a), c.y + size * math.sin(a));
    });
  }

  /// Every cell the path passes through, in order, no repeats in a row.
  List<Hex> cellsAlong(List<LatLng> path, {double step = 25}) {
    final out = <Hex>[];
    for (var i = 0; i < path.length - 1; i++) {
      final a = Proj.toXY(path[i]), b = Proj.toXY(path[i + 1]);
      final d = a.distanceTo(b);
      final n = math.max(1, (d / step).ceil());
      for (var k = 0; k <= n; k++) {
        final t = k / n;
        final h = cellOf(
          Proj.toLatLng(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t),
        );
        if (out.isEmpty || out.last != h) out.add(h);
      }
    }
    return out;
  }

  /// Cells within k rings of any cell in [cells]. This is the allowed corridor.
  Set<Hex> corridor(Iterable<Hex> cells, int k) {
    final s = <Hex>{};
    for (final c in cells) {
      for (var dq = -k; dq <= k; dq++) {
        for (var dr = math.max(-k, -dq - k); dr <= math.min(k, -dq + k); dr++) {
          s.add(Hex(c.q + dq, c.r + dr));
        }
      }
    }
    return s;
  }

  /// How many hexes the point is away from the planned route.
  int offRouteBy(LatLng p, List<Hex> route) {
    final h = cellOf(p);
    var best = 1 << 30;
    for (final c in route) {
      best = math.min(best, h.distanceTo(c));
    }
    return best;
  }

  Hex _round(double q, double r) {
    final s = -q - r;
    var rq = q.round(), rr = r.round(), rs = s.round();
    final dq = (rq - q).abs(), dr = (rr - r).abs(), ds = (rs - s).abs();
    if (dq > dr && dq > ds) {
      rq = -rr - rs;
    } else if (dr > ds) {
      rr = -rq - rs;
    }
    return Hex(rq, rr);
  }
}

double pathMeters(List<LatLng> path) {
  const d = Distance();
  var m = 0.0;
  for (var i = 0; i < path.length - 1; i++) {
    m += d.as(LengthUnit.Meter, path[i], path[i + 1]);
  }
  return m;
}

double straightMeters(LatLng a, LatLng b) =>
    const Distance().as(LengthUnit.Meter, a, b);

/// Point at fraction t (0..1) along a path, by distance.
LatLng pointAlong(List<LatLng> path, double t) {
  if (path.length < 2) return path.first;
  final total = pathMeters(path);
  var target = total * t.clamp(0, 1);
  const d = Distance();
  for (var i = 0; i < path.length - 1; i++) {
    final seg = d.as(LengthUnit.Meter, path[i], path[i + 1]);
    if (target <= seg || i == path.length - 2) {
      final f = seg == 0 ? 0.0 : (target / seg).clamp(0.0, 1.0);
      return LatLng(
        path[i].latitude + (path[i + 1].latitude - path[i].latitude) * f,
        path[i].longitude + (path[i + 1].longitude - path[i].longitude) * f,
      );
    }
    target -= seg;
  }
  return path.last;
}

/// The traveled part of the path up to t.
List<LatLng> pathUntil(List<LatLng> path, double t) {
  final total = pathMeters(path);
  var target = total * t.clamp(0, 1);
  const d = Distance();
  final out = <LatLng>[path.first];
  for (var i = 0; i < path.length - 1; i++) {
    final seg = d.as(LengthUnit.Meter, path[i], path[i + 1]);
    if (target <= seg) {
      out.add(pointAlong([path[i], path[i + 1]], seg == 0 ? 0 : target / seg));
      return out;
    }
    out.add(path[i + 1]);
    target -= seg;
  }
  return out;
}
