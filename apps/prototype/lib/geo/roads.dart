import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import 'geo.dart';

/// A SAMPLE road network around Calapan for the prototype only.
/// The real app gets roads from OpenStreetMap tiles and routes from OSRM.
class RoadNet {
  RoadNet._() {
    _build();
  }
  static final RoadNet I = RoadNet._();

  static const cols = 9, rows = 8, spacing = 380.0;
  final nodes = <LatLng>[];
  final edges = <int, Map<int, double>>{}; // node -> {node: road meters}
  final _main = <String>{}; // edges on main roads (faster, same price per km)
  final roads = <List<LatLng>>[]; // for drawing
  final mainRoads = <List<LatLng>>[];

  int id(int i, int j) => j * cols + i;

  void _build() {
    for (var j = 0; j < rows; j++) {
      for (var i = 0; i < cols; i++) {
        final jx = math.sin(i * 1.7 + j * 2.3) * 60;
        final jy = math.cos(i * 2.1 + j * 1.3) * 60;
        nodes.add(Proj.toLatLng((i - cols / 2) * spacing + jx, (j - rows / 2) * spacing + jy));
      }
    }
    bool removed(int i, int j, bool horiz) => ((i * 7 + j * 5 + (horiz ? 1 : 3)) % 6 == 0) && i > 0 && j > 0;
    for (var j = 0; j < rows; j++) {
      for (var i = 0; i < cols; i++) {
        if (i < cols - 1 && !removed(i, j, true)) _link(id(i, j), id(i + 1, j), main: j == 3);
        if (j < rows - 1 && !removed(i, j, false)) _link(id(i, j), id(i, j + 1), main: i == 4);
      }
    }
    // Diagonal national road.
    for (var k = 0; k < 7; k++) {
      _link(id(k, k), id(k + 1, k + 1), main: true);
    }
  }

  void _link(int a, int b, {bool main = false}) {
    final m = straightMeters(nodes[a], nodes[b]);
    edges.putIfAbsent(a, () => {})[b] = m;
    edges.putIfAbsent(b, () => {})[a] = m;
    if (main) _main.add(_key(a, b));
    (main ? mainRoads : roads).add([nodes[a], nodes[b]]);
  }

  int nearest(LatLng p) {
    var best = 0;
    var bd = double.infinity;
    for (var k = 0; k < nodes.length; k++) {
      final d = straightMeters(p, nodes[k]);
      if (d < bd) {
        bd = d;
        best = k;
      }
    }
    return best;
  }

  static String _key(int a, int b) => a < b ? '$a-$b' : '$b-$a';

  /// Shortest path. [weight] turns an edge's meters into the cost to minimise.
  List<int> _dijkstra(int s, int t, double Function(String key, double meters) weight) {
    final dist = {s: 0.0};
    final prev = <int, int>{};
    final done = <int>{};
    while (true) {
      int? u;
      var bu = double.infinity;
      dist.forEach((k, v) {
        if (!done.contains(k) && v < bu) {
          bu = v;
          u = k;
        }
      });
      if (u == null || u == t) break;
      done.add(u!);
      edges[u]!.forEach((v, c) {
        final nd = bu + weight(_key(u!, v), c);
        if (nd < (dist[v] ?? double.infinity)) {
          dist[v] = nd;
          prev[v] = u!;
        }
      });
    }
    final path = <int>[t];
    while (path.last != s) {
      final p = prev[path.last];
      if (p == null) return [s, t];
      path.add(p);
    }
    return path.reversed.toList();
  }

  /// Road routes, CHEAPEST FIRST. The fee is per road km, so the cheapest
  /// route is the shortest one by road distance. Every fee in the app is taken
  /// from `routes(...).first`. A faster route on main roads is offered only as
  /// an option for the rider; it never changes what anyone pays or earns.
  List<RouteOption> routes(LatLng from, LatLng to) {
    final s = nearest(from), t = nearest(to);
    List<LatLng> pts(List<int> ids) => [from, ...ids.map((e) => nodes[e]), to];
    final cheap = _dijkstra(s, t, (_, m) => m);
    final out = [RouteOption('Cheapest', pts(cheap))];
    final seen = {cheap.join(',')};
    void add(String label, List<int> ids) {
      if (seen.add(ids.join(','))) out.add(RouteOption(label, pts(ids)));
    }

    // Main roads count as 30% quicker to ride.
    add('Faster road', _dijkstra(s, t, (k, m) => _main.contains(k) ? m * 0.7 : m));
    final used = {for (var k = 0; k < cheap.length - 1; k++) _key(cheap[k], cheap[k + 1])};
    add('Other road', _dijkstra(s, t, (k, m) => used.contains(k) ? m * 4 : m));
    return out;
  }
}

class RouteOption {
  final String label;
  final List<LatLng> points;
  RouteOption(this.label, this.points);
  double get meters => pathMeters(points);
  double get km => meters / 1000;
  int get minutes => (meters / 1000 / 22 * 60).ceil() + 3; // 22 km/h motorbike in town + pickup buffer
}

/// Fare and fee rules live in ONE place, so the real formula can replace this.
class FareConfig {
  static const baseFee = 49.0; // covers the first 2 km
  static const baseKm = 2.0;
  static const perKm = 12.0;
  static const hexSize = 'H3 res 9 (~174 m edge)';

  static double deliveryFee(double routeKm) {
    final extra = math.max(0, routeKm - baseKm);
    return (baseFee + extra * perKm).ceilToDouble();
  }

  /// Express parcel: same road-distance fee plus a size surcharge (small, medium, large).
  static const parcelSizeFee = [0.0, 20.0, 50.0];
  static double parcelFee(double routeKm, int sizeIndex) => deliveryFee(routeKm) + parcelSizeFee[sizeIndex];
}
