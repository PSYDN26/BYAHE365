import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../widgets/shell.dart';
import '../widgets/ui.dart';
import 'customer_app.dart';
import 'express.dart';
import 'food.dart';
import '../data/mock.dart';

class _Service {
  final FaIconData icon;
  final String label, sub;
  final Color color;
  final String? badge;
  final Color? badgeBg;
  const _Service(
    this.icon,
    this.label,
    this.sub,
    this.color, {
    this.badge,
    this.badgeBg,
  });
}

/// MVP services only (D20). No "coming soon" tiles: stores reject them.
const _services = [
  _Service(FA.utensils, 'Food', 'Local meals', BColors.green),
  _Service(
    FA.boxOpen,
    'Express',
    'Send a parcel',
    BColors.green,
    badge: 'FAST',
    badgeBg: BColors.orange,
  ),
  _Service(
    FA.gift,
    'Pasalubong',
    'Mindoro treats',
    BColors.orange,
    badge: 'NEW',
    badgeBg: BColors.green,
  ),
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

  void _open(String service) {
    final page = switch (service) {
      'express' => const ExpressPage(),
      'pasalubong' => const FoodPage(kind: StoreKind.pasalubong),
      _ => const FoodPage(),
    };
    Navigator.of(context).push(instant(page));
  }

  @override
  Widget build(BuildContext context) {
    return cShell(
      context,
      active: 2,
      child: ListenableBuilder(
        listenable: homeContent,
        builder: (context, _) => _body(context),
      ),
    );
  }

  Widget _body(BuildContext context) {
    final deals = homeContent.liveDeals;
    final featured = homeContent.featured(to: cart.address);
    final pasa = storesOf(StoreKind.pasalubong);
    return ListView(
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
                      onTap: () => setState(
                        () => location = 'Calapan City, Oriental Mindoro',
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0x2EFFFFFF),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: const Color(0x40FFFFFF)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            fa(
                              location == null
                                  ? FA.locationCrosshairs
                                  : FA.locationDot,
                              size: 11,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              location ?? 'Tap to enable location',
                              style: ts(12, w: w7, color: Colors.white),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '${greeting()}, Juan',
                      style: ts(28, w: w9, color: Colors.white, h: 1.2),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Your Daily Journey Partner',
                      style: ts(13, color: const Color(0xD1FFFFFF)),
                    ),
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
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x24000000),
                      blurRadius: 24,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    fa(FA.magnifyingGlass, size: 15, color: BColors.green),
                    const SizedBox(width: 10),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => _open('food'),
                        child: Text(
                          'Search food, pasalubong, or send a parcel...',
                          style: ts(14, color: BColors.s400),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: BColors.green,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        'Search',
                        style: ts(12, w: w9, color: Colors.white),
                      ),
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
              boxShadow: const [
                BoxShadow(
                  color: Color(0x14000000),
                  blurRadius: 24,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                for (final sv in _services)
                  Expanded(
                    child: _ServiceTile(
                      sv,
                      onTap: () => _open(sv.label.toLowerCase()),
                    ),
                  ),
              ],
            ),
          ),
        ),
        // Deals (admin: Homepage manager)
        if (deals.isNotEmpty) ...[
          _sectionHead('Deals & Promos'),
          SizedBox(
            height: 114,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(left: 16, right: 16, bottom: 4),
              itemCount: deals.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (_, i) => GestureDetector(
                onTap: () => _open(deals[i].service),
                child: _PromoBanner(deals[i]),
              ),
            ),
          ),
        ],
        // Featured food: manual picks or automatic suggestions
        _sectionHead(
          homeContent.mode == FeaturedMode.auto
              ? 'Recommended for You'
              : 'Featured Food',
          sub: homeContent.mode == FeaturedMode.auto
              ? 'Based on your orders, distance and reviews'
              : 'Picked by Byahe365',
          onAll: () => _open('food'),
        ),
        SizedBox(
          height: 214,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(left: 16, right: 16, bottom: 8),
            itemCount: featured.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (_, i) => _FoodCard(
              featured[i],
              onTap: () =>
                  Navigator.of(context)
                      .push(instant(RestaurantPage(featured[i].r))),
            ),
          ),
        ),
        // Pasalubong shops
        _sectionHead(
          'Pasalubong Shops',
          sub: 'Take home a taste of Mindoro',
          onAll: () => _open('pasalubong'),
        ),
        for (final r in pasa)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Box(
              onTap: () =>
                  Navigator.of(context).push(instant(RestaurantPage(r))),
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  IconTile(
                    FA.gift,
                    size: 48,
                    iconSize: 18,
                    radius: 14,
                    color: BColors.orangeText,
                    bg: r.tint,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(r.name, style: ts(13, w: w8)),
                        const SizedBox(height: 2),
                        Text(r.cuisine, style: ts(11, color: BColors.s500)),
                      ],
                    ),
                  ),
                  fa(FA.solidStar, size: 10, color: BColors.amber),
                  const SizedBox(width: 3),
                  Text(
                    '${r.rating}',
                    style: ts(11, w: w7, color: BColors.s700),
                  ),
                ],
              ),
            ),
          ),
        // Express call to action
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
          child: Box(
            onTap: () => _open('express'),
            radius: 20,
            border: null,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
            gradient: const LinearGradient(
              colors: [BColors.green, BColors.greenLight],
            ),
            shadow: [
              BoxShadow(
                color: BColors.green.withValues(alpha: 0.25),
                blurRadius: 20,
                offset: const Offset(0, 6),
              ),
            ],
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'EXPRESS',
                        style: ts(11, w: w7, color: const Color(0xB3FFFFFF)),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Send a Parcel Now',
                        style: ts(16, w: w9, color: Colors.white),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Road-route fee from ${peso(49)} · cash',
                        style: ts(12, color: const Color(0xBFFFFFFF)),
                      ),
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
                    border: Border.all(
                      color: const Color(0x4DFFFFFF),
                      width: 1.5,
                    ),
                  ),
                  child: fa(FA.arrowRight, size: 16, color: Colors.white),
                ),
              ],
            ),
          ),
        ),
        navGap,
      ],
    );
  }

  Widget _sectionHead(String title, {String? sub, VoidCallback? onAll}) =>
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: ts(15, w: w8)),
                  if (sub != null)
                    Text(sub, style: ts(11, color: BColors.s400)),
                ],
              ),
            ),
            GestureDetector(
              onTap: onAll,
              child: Text(
                'See all',
                style: ts(12, w: w7, color: BColors.green),
              ),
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
    t = Timer.periodic(
      const Duration(milliseconds: 4500),
      (_) => setState(() => cur++),
    );
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final imgs = homeContent.liveHeroes;
    if (imgs.isEmpty)
      imgs.add(HeroSlide('assets/photos/hero_beach.jpg', 'Calapan'));
    final at = cur % imgs.length;
    return SizedBox(
      height: 280,
      child: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 900),
            child: heroImage(imgs[at], width: double.infinity, height: 280),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x6B000000),
                  Color(0x1A000000),
                  Color(0x0A000000),
                ],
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
                for (var i = 0; i < imgs.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 400),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == at ? 18 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: i == at ? 1 : 0.45),
                      borderRadius: BorderRadius.circular(3),
                    ),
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
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: BColors.tileLine),
                ),
                child: fa(s.icon, size: 28, color: s.color),
              ),
              if (s.badge != null)
                Positioned(
                  top: -13,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: s.badgeBg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      s.badge!,
                      style: ts(9, w: w9, color: Colors.white),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            s.label,
            style: ts(13, w: w8, color: const Color(0xFF1E293B)),
          ),
          Text(s.sub, style: ts(10, color: BColors.s500)),
        ],
      ),
    ),
  );
}

class _PromoBanner extends StatelessWidget {
  final Deal p;
  const _PromoBanner(this.p);
  @override
  Widget build(BuildContext context) {
    final w = (MediaQuery.of(context).size.width * 0.82)
        .clamp(0, 340)
        .toDouble();
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Container(
        width: w,
        height: 110,
        decoration: BoxDecoration(gradient: LinearGradient(colors: p.colors)),
        child: Stack(
          children: [
            Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              width: w * 0.45,
              child: ShaderMask(
                shaderCallback: (r) => const LinearGradient(
                  colors: [Colors.transparent, Color(0xE6000000)],
                ).createShader(r),
                blendMode: BlendMode.dstIn,
                child: p.image != null
                    ? Image.asset(p.image!, fit: BoxFit.cover)
                    : Center(
                        child: fa(
                          p.service == 'express' ? FA.truckFast : FA.gift,
                          size: 44,
                          color: const Color(0x59FFFFFF),
                        ),
                      ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.tag,
                    style: ts(9, w: w9, color: const Color(0xB3FFFFFF), ls: 1),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    p.title,
                    style: ts(17, w: w9, color: Colors.white, h: 1.2),
                  ),
                  const SizedBox(height: 4),
                  Text(p.sub, style: ts(11, color: const Color(0xBFFFFFFF))),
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
  final Suggestion f;
  final VoidCallback onTap;
  const _FoodCard(this.f, {required this.onTap});
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      width: 164,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: BColors.s100),
        boxShadow: const [
          BoxShadow(
            color: Color(0x12000000),
            blurRadius: 12,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 92,
            width: 164,
            child: f.r.photo != null
                ? Image.asset(f.r.photo!, fit: BoxFit.cover)
                : Container(
                    color: BColors.mint,
                    child: Center(
                      child: fa(FA.utensils, size: 26, color: BColors.green),
                    ),
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  f.r.name,
                  style: ts(13, w: w8),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    fa(FA.solidStar, size: 10, color: BColors.amber),
                    const SizedBox(width: 3),
                    Text(
                      '${f.r.rating}',
                      style: ts(11, w: w7, color: BColors.s700),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        f.r.cuisine,
                        style: ts(11, color: BColors.s500),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                for (final why in f.reasons)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Chip2(
                      why,
                      bg: BColors.green.withValues(alpha: 0.08),
                      fg: BColors.green,
                      size: 10,
                      radius: 6,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
