import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../data/home_content.dart';
import '../data/mock.dart';
import '../widgets/shell.dart';
import '../widgets/ui.dart';
import 'customer_app.dart';
import 'express.dart';
import 'food.dart';

class _Service {
  final FaIconData icon;
  final String label, sub;
  final ShopKind kind;
  final String? badge;
  const _Service(this.icon, this.label, this.sub, this.kind, {this.badge});
}

/// The three live services. Nothing on the home page is "coming soon".
const _services = [
  _Service(FA.utensils, 'Food', 'Local restaurants', ShopKind.food),
  _Service(FA.boxOpen, 'Express', 'Send a parcel', ShopKind.express, badge: 'SAME DAY'),
  _Service(FA.gift, 'Pasalubong', 'Mindoro souvenirs', ShopKind.pasalubong),
];

/// Opens the page for one service.
Widget servicePage(ShopKind k) => k == ShopKind.express ? const ExpressPage() : ShopListPage(kind: k);

String greeting() {
  final h = DateTime.now().hour;
  return h < 12 ? 'Good Morning' : (h < 17 ? 'Good Afternoon' : 'Good Evening');
}

/// Customer home. Hero photos, deals and featured food come from Admin → Homepage.
class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String? location;

  void _open(ShopKind k) => Navigator.of(context).push(instant(servicePage(k)));

  @override
  Widget build(BuildContext context) {
    return cShell(
      context,
      active: 1,
      child: ListenableBuilder(
        listenable: homeContent,
        builder: (context, _) {
          final deals = homeContent.liveDeals;
          final featured = homeContent.featured();
          final auto = homeContent.mode == FeaturedMode.auto;
          return ListView(
            padding: EdgeInsets.zero,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  _Hero(
                    photos: [for (final h in homeContent.liveHeroes) h.photo],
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
                    child: GestureDetector(
                      onTap: () => _open(ShopKind.food),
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
                              child: Text('Search food, shops, pasalubong...', style: ts(14, color: BColors.s400), overflow: TextOverflow.ellipsis),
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
                  ),
                ],
              ),
              const SizedBox(height: 22),
              // Services
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(8, 26, 8, 18),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 24, offset: Offset(0, 4))],
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [for (final s in _services) Expanded(child: _ServiceTile(s, onTap: () => _open(s.kind)))],
                  ),
                ),
              ),
              if (deals.isNotEmpty) ...[
                _sectionHead('Deals & Promos'),
                SizedBox(
                  height: 114,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.only(left: 16, right: 16, bottom: 4),
                    itemCount: deals.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    itemBuilder: (_, i) => _PromoBanner(deals[i], onTap: () => _open(deals[i].opens)),
                  ),
                ),
              ],
              if (featured.isNotEmpty) ...[
                _sectionHead(
                  auto ? 'Recommended for You' : 'Featured Food',
                  sub: auto ? 'Based on your orders, reviews and distance' : 'Delivered to your door',
                  onAll: () => _open(ShopKind.food),
                ),
                SizedBox(
                  height: 206,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.only(left: 16, right: 16, bottom: 8),
                    itemCount: featured.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    itemBuilder: (_, i) => _FoodCard(
                      featured[i].$1,
                      reason: featured[i].$2,
                      onTap: () => Navigator.of(context).push(instant(RestaurantPage(featured[i].$1))),
                    ),
                  ),
                ),
              ],
              // Quick send
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 20, 14, 8),
                child: Box(
                  onTap: () => _open(ShopKind.express),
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
                            Text('EXPRESS', style: ts(11, w: w7, color: const Color(0xB3FFFFFF))),
                            const SizedBox(height: 3),
                            Text('Send a Parcel Now', style: ts(16, w: w9, color: Colors.white)),
                            const SizedBox(height: 2),
                            Text('Same-day delivery in Calapan · cash', style: ts(12, color: const Color(0xBFFFFFFF))),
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
              // Pasalubong strip
              _sectionHead('Pasalubong', sub: 'Take home a taste of Mindoro', onAll: () => _open(ShopKind.pasalubong)),
              SizedBox(
                height: 86,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.only(left: 16, right: 16, bottom: 6),
                  itemCount: shopsOf(ShopKind.pasalubong).length,
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (_, i) {
                    final r = shopsOf(ShopKind.pasalubong)[i];
                    return Box(
                      onTap: () => Navigator.of(context).push(instant(RestaurantPage(r))),
                      radius: 16,
                      padding: const EdgeInsets.all(12),
                      child: SizedBox(
                        width: 200,
                        child: Row(
                          children: [
                            Container(
                              width: 52,
                              height: 52,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(color: r.tint, borderRadius: BorderRadius.circular(14)),
                              child: Icon(r.icon, color: BColors.orangeText, size: 24),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(r.name, style: ts(13, w: w8), maxLines: 1, overflow: TextOverflow.ellipsis),
                                  Text(r.cuisine, style: ts(11, color: BColors.s500), maxLines: 1, overflow: TextOverflow.ellipsis),
                                  const SizedBox(height: 2),
                                  Row(
                                    children: [
                                      fa(FA.solidStar, size: 9, color: BColors.amber),
                                      const SizedBox(width: 3),
                                      Text('${r.rating}', style: ts(11, w: w7, color: BColors.s700)),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              navGap,
            ],
          );
        },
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
        if (onAll != null)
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
  final List<String> photos;
  const _Hero({required this.child, required this.photos});
  @override
  State<_Hero> createState() => _HeroState();
}

class _HeroState extends State<_Hero> {
  int cur = 0;
  Timer? t;
  @override
  void initState() {
    super.initState();
    t = Timer.periodic(const Duration(milliseconds: 4500), (_) {
      if (widget.photos.length > 1) setState(() => cur = (cur + 1) % widget.photos.length);
    });
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final photos = widget.photos;
    final i = photos.isEmpty ? 0 : cur % photos.length;
    return SizedBox(
      height: 280,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (photos.isEmpty)
            const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: [BColors.green, BColors.greenLight])))
          else
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 900),
              child: Image.asset(photos[i], key: ValueKey(photos[i]), fit: BoxFit.cover, width: double.infinity, height: 280),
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
          if (photos.length > 1)
            Positioned(
              bottom: 86,
              left: 0,
              right: 0,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var k = 0; k < photos.length; k++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 400),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: k == i ? 18 : 6,
                      height: 6,
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: k == i ? 1 : 0.45), borderRadius: BorderRadius.circular(3)),
                    ),
                ],
              ),
            ),
          widget.child,
        ],
      ),
    );
  }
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
                width: 70,
                height: 70,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: BColors.tile,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: BColors.tileLine),
                ),
                child: fa(s.icon, size: 28, color: s.kind == ShopKind.pasalubong ? BColors.orange : BColors.green),
              ),
              if (s.badge != null)
                Positioned(
                  top: -12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: BColors.orange, borderRadius: BorderRadius.circular(999)),
                    child: Text(s.badge!, style: ts(8, w: w9, color: Colors.white)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(s.label, style: ts(13, w: w8, color: const Color(0xFF1E293B))),
          Text(s.sub, style: ts(10, color: BColors.s400), textAlign: TextAlign.center),
        ],
      ),
    ),
  );
}

class _PromoBanner extends StatelessWidget {
  final Deal d;
  final VoidCallback onTap;
  const _PromoBanner(this.d, {required this.onTap});
  @override
  Widget build(BuildContext context) {
    final w = (MediaQuery.of(context).size.width * 0.82).clamp(0, 340).toDouble();
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Container(
          width: w,
          height: 110,
          decoration: BoxDecoration(gradient: LinearGradient(colors: dealColors[d.color % dealColors.length])),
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
                  child: Image.asset(d.photo, fit: BoxFit.cover),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(d.tag.toUpperCase(), style: ts(9, w: w9, color: const Color(0xB3FFFFFF), ls: 1)),
                    const SizedBox(height: 4),
                    SizedBox(
                      width: w * 0.62,
                      child: Text(d.title, style: ts(17, w: w9, color: Colors.white, h: 1.2), maxLines: 2, overflow: TextOverflow.ellipsis),
                    ),
                    const SizedBox(height: 4),
                    SizedBox(
                      width: w * 0.62,
                      child: Text(d.sub, style: ts(11, color: const Color(0xBFFFFFFF)), maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FoodCard extends StatelessWidget {
  final Restaurant r;
  final String? reason;
  final VoidCallback onTap;
  const _FoodCard(this.r, {required this.onTap, this.reason});
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      width: 160,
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
          SizedBox(
            height: 96,
            width: 160,
            child: r.photo != null
                ? Image.asset(r.photo!, fit: BoxFit.cover)
                : Container(
                    color: r.tint,
                    alignment: Alignment.center,
                    child: Icon(r.icon, size: 34, color: BColors.green.withValues(alpha: 0.6)),
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(r.name, style: ts(13, w: w8), maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(r.cuisine, style: ts(11, color: BColors.s500), maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 6),
                Row(
                  children: [
                    fa(FA.solidStar, size: 10, color: BColors.amber),
                    const SizedBox(width: 3),
                    Text('${r.rating}', style: ts(11, w: w7, color: BColors.s700)),
                    const Spacer(),
                    Chip2('${r.eta.split('–').first.replaceAll(' min', '').trim()} min',bg: BColors.green.withValues(alpha: 0.08), fg: BColors.green, size: 10, radius: 6),
                  ],
                ),
                if (reason != null) ...[
                  const SizedBox(height: 6),
                  Text(reason!, style: ts(10, w: w7, color: BColors.orangeText), maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
