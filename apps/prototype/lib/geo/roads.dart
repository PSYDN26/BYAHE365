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
  final edges = <int, Map<int, double>>{}; // node -> {node: cost}
  final roads = <List<LatLng>>[]; // for drawing
  final mainRoads = <List<LatLng>>[];

  int id(int i, int j) => j * cols + i;

  void _build() {
    for (var j = 0; j < rows; j++) {
      for (var i = 0; i < cols; i++) {
        final jx = math.sin(i * 1.7 + j * 2.3) * 60;
        final jy = math.cos(i * 2.1 + j * 1.3) * 60;
        nodes.add(
          Proj.toLatLng(
            (i - cols / 2) * spacing + jx,
            (j - rows / 2) * spacing + jy,
          ),
        );
      }
    }
    bool removed(int i, int j, bool horiz) =>
        ((i * 7 + j * 5 + (horiz ? 1 : 3)) % 6 == 0) && i > 0 && j > 0;
    for (var j = 0; j < rows; j++) {
      for (var i = 0; i < cols; i++) {
        if (i < cols - 1 && !removed(i, j, true))
          _link(id(i, j), id(i + 1, j), main: j == 3);
        if (j < rows - 1 && !removed(i, j, false))
          _link(id(i, j), id(i, j + 1), main: i == 4);
      }
    }
    // Diagonal national road.
    for (var k = 0; k < 7; k++) {
      _link(id(k, k), id(k + 1, k + 1), main: true);
    }
  }

  void _link(int a, int b, {bool main = false}) {
    final m = straightMeters(nodes[a], nodes[b]);
    final cost = main ? m * 0.7 : m; // main roads are faster
    edges.putIfAbsent(a, () => {})[b] = cost;
    edges.putIfAbsent(b, () => {})[a] = cost;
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

  List<int> _dijkstra(int s, int t, Map<String, double> penalty) {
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
        final key = u! < v ? '$u-$v' : '$v-$u';
        final nd = bu + c * (penalty[key] ?? 1);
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

  /// Road route options, CHEAPEST FIRST (D22: every fee uses the cheapest
  /// road route). Callers can use `.first` or [cheapest].
  List<RouteOption> routes(LatLng from, LatLng to) {
    final out = _options(from, to)..sort((x, y) => x.km.compareTo(y.km));
    return [
      for (var i = 0; i < out.length; i++)
        RouteOption(i == 0 ? 'Cheapest route' : 'Other road', out[i].points),
    ];
  }

  /// The route every fee is based on.
  RouteOption cheapest(LatLng from, LatLng to) => routes(from, to).first;

  List<RouteOption> _options(LatLng from, LatLng to) {
    final s = nearest(from), t = nearest(to);
    final a = _dijkstra(s, t, {});
    final pen = <String, double>{};
    for (var k = 0; k < a.length - 1; k++) {
      final u = a[k], v = a[k + 1];
      pen[u < v ? '$u-$v' : '$v-$u'] = 4;
    }
    final b = _dijkstra(s, t, pen);
    List<LatLng> pts(List<int> ids) => [from, ...ids.map((e) => nodes[e]), to];
    final out = [RouteOption('Fastest', pts(a))];
    if (b.join(',') != a.join(',')) out.add(RouteOption('Other road', pts(b)));
    return out;
  }
}

class RouteOption {
  final String label;
  final List<LatLng> points;
  RouteOption(this.label, this.points);
  double get meters => pathMeters(points);
  double get km => meters / 1000;
  int get minutes =>
      (meters / 1000 / 22 * 60).ceil() +
      3; // 22 km/h motorbike in town + pickup buffer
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
}
