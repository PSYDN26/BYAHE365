import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../widgets/shell.dart';
import '../widgets/ui.dart';
import 'customer_app.dart';
import 'food.dart';

const _heroImages = ['assets/photos/hero_beach.jpg', 'assets/photos/hero_mountain.jpg', 'assets/photos/hero_food.jpg'];

class _Service {
  final FaIconData icon;
  final String label;
  final Color color;
  final String? badge;
  final Color? badgeBg;
  const _Service(this.icon, this.label, this.color, {this.badge, this.badgeBg});
}

const _services = [
  _Service(FA.carSide, 'Car', BColors.green),
  _Service(FA.utensils, 'Food', BColors.green),
  _Service(FA.basketShopping, 'Mart', BColors.green, badge: 'PROMO', badgeBg: BColors.orange),
  _Service(FA.boxOpen, 'Express', BColors.green),
  _Service(FA.ticket, 'Tickets', BColors.green),
  _Service(FA.bellConcierge, 'Dine Out', BColors.orange, badge: 'HOT', badgeBg: BColors.green),
  _Service(FA.receipt, 'Bills', BColors.green),
  _Service(FA.tableCellsLarge, 'More', BColors.s500),
];

const _promos = [
  ('LIMITED TIME', '20% off Car Rides', 'Use code BYAHE20 at checkout', [BColors.green, Color(0xFF13806B)], 'assets/photos/promo_car.jpg'),
  ('FOOD DEALS', 'Free Delivery Today', 'On orders above P350', [Color(0xFFB45309), BColors.orange], 'assets/photos/promo_food.jpg'),
  ('HOTEL PROMO', 'Staycation Sale', 'Up to 40% off partner hotels', [Color(0xFF1E3A5F), BColors.blue], 'assets/photos/promo_hotel.jpg'),
];

const _nearby = [
  ('Jollibee', 'Fast Food - 1.2 km', 4.7, '20 min', 'assets/photos/food_jollibee.jpg'),
  ('Lutong Bahay', 'Filipino - 0.8 km', 4.9, '15 min', 'assets/photos/food_lutong.jpg'),
  ('Shawarma House', 'Middle East - 1.5 km', 4.5, '25 min', 'assets/photos/food_shawarma.jpg'),
  ('Mang Inasal', 'Grilled - 2.0 km', 4.6, '30 min', 'assets/photos/food_inasal.jpg'),
];

String greeting() {
  final h = DateTime.now().hour;
  return h < 12 ? 'Good Morning' : (h < 17 ? 'Good Afternoon' : 'Good Evening');
}

/// Customer home. Same layout as React HomePage (customer persona).
class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String? location;

  void _soon(String what) => snack(context, '$what is not part of the MVP yet. Food is live.');

  @override
  Widget build(BuildContext context) {
    return cShell(
      context,
      active: 2,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              _Hero(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 46),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GestureDetector(
                        onTap: () => setState(() => location = 'Calapan City, Oriental Mindoro'),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: const Color(0x2EFFFFFF),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: const Color(0x40FFFFFF)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              fa(location == null ? FA.locationCrosshairs : FA.locationDot, size: 11, color: Colors.white),
                              const SizedBox(width: 6),
                              Text(location ?? 'Tap to enable location', style: ts(12, w: w7, color: Colors.white)),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text('${greeting()}, Juan', style: ts(28, w: w9, color: Colors.white, h: 1.2)),
                      const SizedBox(height: 4),
                      Text('Your Daily Journey Partner', style: ts(13, color: const Color(0xD1FFFFFF))),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 14,
                right: 14,
                bottom: -22,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: const [BoxShadow(color: Color(0x24000000), blurRadius: 24, offset: Offset(0, 4))],
                  ),
                  child: Row(
                    children: [
                      fa(FA.magnifyingGlass, size: 15, color: BColors.green),
                      const SizedBox(width: 10),
                      Expanded(
                        child: GestureDetector(
                          onTap: () => Navigator.of(context).push(instant(const FoodPage())),
                          child: Text('Search rides, food, hotels, tours...', style: ts(14, color: BColors.s400), overflow: TextOverflow.ellipsis),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(color: BColors.green, borderRadius: BorderRadius.circular(10)),
                        child: Text('Search', style: ts(12, w: w9, color: Colors.white)),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          // Services
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 28, 12, 18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(28),
                boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 24, offset: Offset(0, 4))],
              ),
              child: GridView.count(
                crossAxisCount: 4,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 28,
                crossAxisSpacing: 4,
                childAspectRatio: 0.92,
                padding: EdgeInsets.zero,
                children: [
                  for (final s in _services)
                    _ServiceTile(
                      s,
                      onTap: () {
                        if (s.label == 'Food') {
                          Navigator.of(context).push(instant(const FoodPage()));
                        } else {
                          _soon(s.label);
                        }
                      },
                    ),
                ],
              ),
            ),
          ),
          // Promos
          _sectionHead('Deals & Promos'),
          SizedBox(
            height: 114,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(left: 16, right: 16, bottom: 4),
              itemCount: _promos.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (_, i) => _PromoBanner(_promos[i]),
            ),
          ),
          // Nearby food
          _sectionHead('Nearby Food', sub: 'Delivered to your door', onAll: () => Navigator.of(context).push(instant(const FoodPage()))),
          SizedBox(
            height: 192,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(left: 16, right: 16, bottom: 8),
              itemCount: _nearby.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (_, i) => _FoodCard(_nearby[i], onTap: () => Navigator.of(context).push(instant(const FoodPage()))),
            ),
          ),
          // Quick book
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 20, 14, 8),
            child: Box(
              onTap: () => _soon('Car rides'),
              radius: 20,
              border: null,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
              gradient: const LinearGradient(colors: [BColors.green, BColors.greenLight]),
              shadow: [BoxShadow(color: BColors.green.withValues(alpha: 0.25), blurRadius: 20, offset: const Offset(0, 6))],
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('QUICK BOOK', style: ts(11, w: w7, color: const Color(0xB3FFFFFF))),
                        const SizedBox(height: 3),
                        Text('Book a Car Ride Now', style: ts(16, w: w9, color: Colors.white)),
                        const SizedBox(height: 2),
                        Text('Drivers nearby - 3 min avg wait', style: ts(12, color: const Color(0xBFFFFFFF))),
                      ],
                    ),
                  ),
                  Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0x2EFFFFFF),
                      border: Border.all(color: const Color(0x4DFFFFFF), width: 1.5),
                    ),
                    child: fa(FA.arrowRight, size: 16, color: Colors.white),
                  ),
                ],
              ),
            ),
          ),
          navGap,
        ],
      ),
    );
  }

  Widget _sectionHead(String title, {String? sub, VoidCallback? onAll}) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: ts(15, w: w8)),
              if (sub != null) Text(sub, style: ts(11, color: BColors.s400)),
            ],
          ),
        ),
        GestureDetector(
          onTap: onAll,
          child: Text('See all', style: ts(12, w: w7, color: BColors.green)),
        ),
      ],
    ),
  );
}

class _Hero extends StatefulWidget {
  final Widget child;
  const _Hero({required this.child});
  @override
  State<_Hero> createState() => _HeroState();
}

class _HeroState extends State<_Hero> {
  int cur = 0;
  Timer? t;
  @override
  void initState() {
    super.initState();
    t = Timer.periodic(const Duration(milliseconds: 4500), (_) => setState(() => cur = (cur + 1) % _heroImages.length));
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 280,
    child: Stack(
      fit: StackFit.expand,
      children: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 900),
          child: Image.asset(_heroImages[cur], key: ValueKey(cur), fit: BoxFit.cover, width: double.infinity, height: 280),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x6B000000), Color(0x1A000000), Color(0x0A000000)],
              stops: [0, 0.55, 1],
            ),
          ),
        ),
        Positioned(
          bottom: 86,
          left: 0,
          right: 0,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < _heroImages.length; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 400),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: i == cur ? 18 : 6,
                  height: 6,
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: i == cur ? 1 : 0.45), borderRadius: BorderRadius.circular(3)),
                ),
            ],
          ),
        ),
        widget.child,
      ],
    ),
  );
}

class _ServiceTile extends StatelessWidget {
  final _Service s;
  final VoidCallback onTap;
  const _ServiceTile(this.s, {required this.onTap});
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: MouseRegion(
      cursor: SystemMouseCursors.click,
      child: Column(
        children: [
          Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.topCenter,
            children: [
              Container(
                width: 64,
                height: 64,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: BColors.tile,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: BColors.tileLine),
                ),
                child: fa(s.icon, size: 26, color: s.color),
              ),
              if (s.badge != null)
                Positioned(
                  top: -13,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(color: s.badgeBg, borderRadius: BorderRadius.circular(999)),
                    child: Text(s.badge!, style: ts(9, w: w9, color: Colors.white)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(s.label, style: ts(12, w: w8, color: const Color(0xFF1E293B))),
        ],
      ),
    ),
  );
}

class _PromoBanner extends StatelessWidget {
  final (String, String, String, List<Color>, String) p;
  const _PromoBanner(this.p);
  @override
  Widget build(BuildContext context) {
    final w = (MediaQuery.of(context).size.width * 0.82).clamp(0, 340).toDouble();
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Container(
        width: w,
        height: 110,
        decoration: BoxDecoration(gradient: LinearGradient(colors: p.$4)),
        child: Stack(
          children: [
            Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              width: w * 0.45,
              child: ShaderMask(
                shaderCallback: (r) => const LinearGradient(colors: [Colors.transparent, Color(0xE6000000)]).createShader(r),
                blendMode: BlendMode.dstIn,
                child: Image.asset(p.$5, fit: BoxFit.cover),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p.$1, style: ts(9, w: w9, color: const Color(0xB3FFFFFF), ls: 1)),
                  const SizedBox(height: 4),
                  Text(p.$2, style: ts(17, w: w9, color: Colors.white, h: 1.2)),
                  const SizedBox(height: 4),
                  Text(p.$3, style: ts(11, color: const Color(0xBFFFFFFF))),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FoodCard extends StatelessWidget {
  final (String, String, double, String, String) f;
  final VoidCallback onTap;
  const _FoodCard(this.f, {required this.onTap});
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      width: 156,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: BColors.s100),
        boxShadow: const [BoxShadow(color: Color(0x12000000), blurRadius: 12, offset: Offset(0, 2))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(height: 96, width: 156, child: Image.asset(f.$5, fit: BoxFit.cover)),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(f.$1, style: ts(13, w: w8)),
                const SizedBox(height: 2),
                Text(f.$2, style: ts(11, color: BColors.s500)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    fa(FA.solidStar, size: 10, color: BColors.amber),
                    const SizedBox(width: 3),
                    Text('${f.$3}', style: ts(11, w: w7, color: BColors.s700)),
                    const Spacer(),
                    Chip2(f.$4, bg: BColors.green.withValues(alpha: 0.08), fg: BColors.green, size: 10, radius: 6),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
