import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../geo/roads.dart';
import 'mock.dart';

// What the customer home page shows. Admin edits this in Admin → Homepage.
// Prototype only: kept in memory. The real build stores it in a `home_content`
// table (photos in storage) and the app reads it on launch.

/// Every photo the admin can pick from. The real build uploads new ones.
const photoLibrary = [
  'assets/photos/hero_beach.jpg',
  'assets/photos/hero_mountain.jpg',
  'assets/photos/hero_food.jpg',
  'assets/photos/promo_food.jpg',
  'assets/photos/promo_hotel.jpg',
  'assets/photos/promo_car.jpg',
  'assets/photos/food_lutong.jpg',
  'assets/photos/food_inasal.jpg',
  'assets/photos/food_jollibee.jpg',
  'assets/photos/food_shawarma.jpg',
];

/// Deal card colors the admin can choose from.
const dealColors = <List<Color>>[
  [Color(0xFF03564B), Color(0xFF13806B)],
  [Color(0xFFB45309), Color(0xFFF59E0B)],
  [Color(0xFF1E3A5F), Color(0xFF3B82F6)],
  [Color(0xFF6D28D9), Color(0xFFA855F7)],
  [Color(0xFFBE123C), Color(0xFFF43F5E)],
];

class HeroSlide {
  String photo;
  bool on;
  HeroSlide(this.photo, {this.on = true});
}

class Deal {
  String tag, title, sub, photo;
  int color;
  ShopKind opens;
  bool on;
  Deal(this.tag, this.title, this.sub, this.photo, this.color, this.opens, {this.on = true});
}

enum FeaturedMode { auto, manual }

/// How much each signal counts in the automatic food suggestions (0..1 each).
class SuggestWeights {
  double orders, recommend, distance, reviews;
  SuggestWeights({this.orders = 0.35, this.recommend = 0.2, this.distance = 0.25, this.reviews = 0.2});
  double get sum => orders + recommend + distance + reviews;
}

/// One ranked restaurant with the parts of its score, so admin can see why.
class Suggestion {
  final Restaurant r;
  final int pastOrders;
  final double km;

  /// Each signal scaled to 0..1 across the candidates.
  final double nOrders, nRecommend, nDistance, nReviews;
  final double score;
  final List<String> reasons;
  Suggestion(this.r, this.pastOrders, this.km, this.nOrders, this.nRecommend, this.nDistance, this.nReviews, this.score, this.reasons);
}

class HomeContent extends ChangeNotifier {
  final heroes = <HeroSlide>[
    HeroSlide('assets/photos/hero_beach.jpg'),
    HeroSlide('assets/photos/hero_mountain.jpg'),
    HeroSlide('assets/photos/hero_food.jpg'),
  ];

  final deals = <Deal>[
    Deal('FOOD DEALS', 'Free Delivery Today', 'On food orders above P350', 'assets/photos/promo_food.jpg', 1, ShopKind.food),
    Deal('EXPRESS', 'Send a Parcel from P49', 'Same-day delivery anywhere in Calapan', 'assets/photos/hero_beach.jpg', 0, ShopKind.express),
    Deal('PASALUBONG', 'Mindoro Favorites', 'Calamansi treats, kakanin and crafts', 'assets/photos/hero_mountain.jpg', 2, ShopKind.pasalubong),
  ];

  FeaturedMode mode = FeaturedMode.auto;
  final weights = SuggestWeights();
  bool hideClosed = true;
  int count = 4;

  /// Restaurant ids picked by hand (manual mode), in order.
  final manual = <String>['r1', 'r2', 'r3'];

  List<HeroSlide> get liveHeroes => heroes.where((h) => h.on).toList();
  List<Deal> get liveDeals => deals.where((d) => d.on).toList();

  /// Change something and refresh every screen that shows it.
  void edit(VoidCallback f) {
    f();
    notifyListeners();
  }

  void move<T>(List<T> list, int i, int by) {
    final j = i + by;
    if (j < 0 || j >= list.length) return;
    edit(() => list.insert(j, list.removeAt(i)));
  }

  /// Ranks food places for one customer from: their previous orders, how many
  /// customers recommend the merchant, road distance, and the merchant's reviews.
  List<Suggestion> suggest({SavedAddress? at, String customer = 'You'}) {
    final to = at ?? homeAddress;
    final list = shopsOf(ShopKind.food).where((r) => !hideClosed || r.open).toList();
    if (list.isEmpty) return [];
    final past = {for (final r in list) r.id: pastOrders.where((o) => o.customer == customer && o.restaurant.id == r.id).length};
    final km = {for (final r in list) r.id: RoadNet.I.routes(r.location, to.pin).first.km};
    // Reviews: rating pulled toward 4.0 when there are few reviews, so 5 stars from 3 people does not beat 4.8 from 400.
    double reviewScore(Restaurant r) => (r.rating * r.reviews + 4.0 * 50) / (r.reviews + 50);

    double norm(double v, Iterable<double> all, {bool lowerIsBetter = false}) {
      final lo = all.reduce(math.min), hi = all.reduce(math.max);
      if (hi - lo < 1e-9) return all.length == 1 ? 1 : 0.5;
      final n = (v - lo) / (hi - lo);
      return lowerIsBetter ? 1 - n : n;
    }

    final w = weights;
    final total = w.sum <= 0 ? 1.0 : w.sum;
    final out = <Suggestion>[];
    for (final r in list) {
      final nO = norm(past[r.id]!.toDouble(), past.values.map((e) => e.toDouble()));
      final nR = norm(r.recommend, list.map((e) => e.recommend));
      final nD = norm(km[r.id]!, km.values, lowerIsBetter: true);
      final nV = norm(reviewScore(r), list.map(reviewScore));
      final parts = <(double, String)>[
        (w.orders * nO, past[r.id]! > 0 ? 'You ordered here ${past[r.id]}×' : ''),
        (w.recommend * nR, '${(r.recommend * 100).round()}% recommend'),
        (w.distance * nD, '${km[r.id]!.toStringAsFixed(1)} km away'),
        (w.reviews * nV, '${r.rating} ★ · ${r.reviews} reviews'),
      ]..sort((a, b) => b.$1.compareTo(a.$1));
      final score = parts.fold(0.0, (a, p) => a + p.$1) / total;
      out.add(Suggestion(r, past[r.id]!, km[r.id]!, nO, nR, nD, nV, score, [for (final p in parts) if (p.$2.isNotEmpty && p.$1 > 0) p.$2]));
    }
    out.sort((a, b) => b.score.compareTo(a.score));
    return out;
  }

  /// What the home page shows under the food section.
  List<(Restaurant, String?)> featured() {
    if (mode == FeaturedMode.manual) {
      return [
        for (final id in manual)
          if (restaurants.where((r) => r.id == id).isNotEmpty) (restaurants.firstWhere((r) => r.id == id), null),
      ];
    }
    return [for (final s in suggest().take(count)) (s.r, s.reasons.isEmpty ? null : s.reasons.first)];
  }
}

final homeContent = HomeContent();
