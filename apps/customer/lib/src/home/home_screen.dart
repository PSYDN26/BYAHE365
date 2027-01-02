import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_customer/src/home/profile_panel.dart';
import 'package:byahe_notify/byahe_notify.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/feature_orders.dart';
import 'package:feature_profile/feature_profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Customer home shell (approved teal prototype): brand header, floating pill
/// menu with Activity, Food, Home, Express and Profile.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  static const path = '/home';

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  int _index = 2;

  static const _offline = EmptyView(
    icon: Icons.cloud_off_rounded,
    title: 'Offline preview',
    message: 'This works when the app is connected to the server.',
  );

  static const _items = [
    PillNavItem(FA.clockRotateLeft, 'Activity'),
    PillNavItem(FA.utensils, 'Food'),
    PillNavItem(FA.house, 'Home', center: true),
    PillNavItem(FA.boxOpen, 'Express'),
    PillNavItem(FA.user, 'Profile'),
  ];

  void _open(int i) => setState(() => _index = i);

  @override
  Widget build(BuildContext context) {
    final online = ref.watch(backendStatusProvider) == BackendStatus.ready;
    final name = online
        ? ref.watch(myProfileProvider).value?.displayName
        : null;
    final signedIn =
        online && ref.watch(authSessionProvider).value?.userId != null;
    final body = switch (_index) {
      0 => online ? const ActivityList() : _offline,
      1 => online ? const StoreList(kind: StoreKind.restaurant) : _offline,
      3 => online ? const ExpressScreen() : const _ExpressIntro(online: false),
      4 => const ProfilePanel(),
      _ => _Home(onOpen: _open, name: name),
    };
    return MobileShell(
      items: _items,
      index: _index,
      onSelect: _open,
      actions: [AvatarButton(name: name ?? 'Guest', onTap: () => _open(4))],
      child: Column(
        children: [
          if (signedIn) const CallAlertsCard(),
          Expanded(child: body),
        ],
      ),
    );
  }
}

String _greeting(DateTime now) {
  final h = now.hour;
  return h < 12
      ? 'Good morning'
      : h < 17
      ? 'Good afternoon'
      : 'Good evening';
}

class _Home extends ConsumerWidget {
  const _Home({required this.onOpen, required this.name});

  final ValueChanged<int> onOpen;
  final String? name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final online = ref.watch(backendStatusProvider) == BackendStatus.ready;
    final home = online ? ref.watch(homeContentProvider).value : null;
    final pasalubong = online
        ? ref.watch(liveStoresProvider(StoreKind.pasalubong)).value
        : null;
    final addresses = online ? ref.watch(myAddressesProvider).value : null;
    final address = addresses == null || addresses.isEmpty
        ? null
        : addresses.firstWhere(
            (a) => a.isDefault,
            orElse: () => addresses.first,
          );
    final banners = home?.banners ?? const <HomeBanner>[];
    final deals = [
      for (final b in banners)
        if (b.storeId != null || b.service != null) b,
    ];
    final heroPhotos = [
      for (final b in banners) NetworkImage(b.photoUrl) as ImageProvider,
    ];
    final first = name?.trim().split(RegExp(r'\s+')).first;

    void openDeal(HomeBanner b) {
      if (b.storeId != null) {
        unawaited(context.push(OrderPaths.store(b.storeId!)));
      } else if (b.service == ServiceKind.express) {
        onOpen(3);
      } else if (b.service == ServiceKind.pasalubong) {
        unawaited(context.push(OrderPaths.pasalubong));
      } else {
        onOpen(1);
      }
    }

    return RefreshIndicator(
      onRefresh: () async {
        ref
          ..invalidate(homeContentProvider)
          ..invalidate(liveStoresProvider(StoreKind.pasalubong));
      },
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              _Hero(
                photos: heroPhotos.isEmpty
                    ? [for (final s in kFallbackSpots) s.image]
                    : heroPhotos,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 46),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _GlassChip(
                        icon: address == null
                            ? FA.locationCrosshairs
                            : FA.locationDot,
                        text: address == null
                            ? 'Set your delivery address'
                            : '${address.barangayName}, ${address.cityName}',
                        onTap: online
                            ? () => unawaited(
                                context.push(ProfilePaths.addresses),
                              )
                            : null,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        first == null
                            ? _greeting(DateTime.now())
                            : '${_greeting(DateTime.now())}, $first',
                        style: bText(
                          28,
                          weight: FontWeight.w800,
                          color: Colors.white,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Your daily journey partner',
                        style: bText(13, color: const Color(0xD1FFFFFF)),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 14,
                right: 14,
                bottom: -22,
                child: _SearchBar(
                  onTap: () => unawaited(context.push(OrderPaths.search)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 34),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: _ServicesCard(
              onFood: () => onOpen(1),
              onExpress: () => onOpen(3),
              onPasalubong: () =>
                  unawaited(context.push(OrderPaths.pasalubong)),
            ),
          ),
          if (deals.isNotEmpty) ...[
            const SectionHead('Deals & promos'),
            SizedBox(
              height: 114,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: deals.length,
                separatorBuilder: (_, _) => const SizedBox(width: BSpace.md),
                itemBuilder: (_, i) =>
                    _PromoCard(deals[i], onTap: () => openDeal(deals[i])),
              ),
            ),
          ],
          if (home != null && home.featured.isNotEmpty) ...[
            SectionHead(
              'Featured food',
              subtitle: 'Picked for you by Byahe365',
              onAll: () => onOpen(1),
            ),
            SizedBox(
              height: 206,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: home.featured.length,
                separatorBuilder: (_, _) => const SizedBox(width: BSpace.md),
                itemBuilder: (_, i) => _StoreCard(
                  home.featured[i],
                  reasons: home.reasons[home.featured[i].id] ?? const [],
                  onTap: () => unawaited(
                    context.push(OrderPaths.store(home.featured[i].id)),
                  ),
                ),
              ),
            ),
          ],
          if (pasalubong != null && pasalubong.isNotEmpty) ...[
            SectionHead(
              'Pasalubong shops',
              subtitle: 'Take home a taste of Mindoro',
              onAll: () => unawaited(context.push(OrderPaths.pasalubong)),
            ),
            for (final s in pasalubong.take(3))
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: BCard(
                  padding: const EdgeInsets.all(BSpace.md),
                  onTap: () => unawaited(context.push(OrderPaths.store(s.id))),
                  child: Row(
                    children: [
                      Photo(s.logoUrl, size: 48, icon: Icons.redeem_rounded),
                      const SizedBox(width: BSpace.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.name,
                              style: bText(13, weight: FontWeight.w800),
                            ),
                            if (s.description != null)
                              Text(
                                s.description!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: bText(11, color: BColors.s500),
                              ),
                          ],
                        ),
                      ),
                      if (s.ratingAvg != null) _Rating(s.ratingAvg!),
                    ],
                  ),
                ),
              ),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
            child: _ExpressCta(onTap: () => onOpen(3)),
          ),
        ],
      ),
    );
  }
}

class _Hero extends StatefulWidget {
  const _Hero({required this.photos, required this.child});

  final List<ImageProvider> photos;
  final Widget child;

  @override
  State<_Hero> createState() => _HeroState();
}

class _HeroState extends State<_Hero> {
  int _i = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(
      const Duration(milliseconds: 4500),
      (_) => setState(() => _i++),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final photos = widget.photos;
    final at = _i % photos.length;
    return SizedBox(
      height: 280,
      child: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 900),
            child: SizedBox.expand(
              key: ValueKey(at),
              child: Image(
                image: photos[at],
                fit: BoxFit.cover,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) =>
                    const ColoredBox(color: BColors.green),
              ),
            ),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x6B000000),
                  Color(0x33000000),
                  Color(0x80000000),
                ],
                stops: [0, 0.5, 1],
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
                      width: k == at ? 18 : 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(
                          alpha: k == at ? 1 : 0.45,
                        ),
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

class _GlassChip extends StatelessWidget {
  const _GlassChip({required this.icon, required this.text, this.onTap});

  final FaIconData icon;
  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0x2EFFFFFF),
    shape: const StadiumBorder(side: BorderSide(color: Color(0x40FFFFFF))),
    child: InkWell(
      customBorder: const StadiumBorder(),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            FaIcon(icon, size: 11, color: Colors.white),
            const SizedBox(width: 6),
            Text(
              text,
              style: bText(12, weight: FontWeight.w700, color: Colors.white),
            ),
          ],
        ),
      ),
    ),
  );
}

class _SearchBar extends StatelessWidget {
  const _SearchBar({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Search food and pasalubong',
    child: Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Ink(
          padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            boxShadow: const [
              BoxShadow(
                color: Color(0x24000000),
                blurRadius: 24,
                offset: Offset(0, 4),
              ),
            ],
            color: Colors.white,
          ),
          child: Row(
            children: [
              const FaIcon(FA.magnifyingGlass, size: 15, color: BColors.green),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Search food and pasalubong…',
                  overflow: TextOverflow.ellipsis,
                  style: bText(14, color: BColors.s400),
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
                  style: bText(
                    12,
                    weight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _ServicesCard extends StatelessWidget {
  const _ServicesCard({
    required this.onFood,
    required this.onExpress,
    required this.onPasalubong,
  });

  final VoidCallback onFood;
  final VoidCallback onExpress;
  final VoidCallback onPasalubong;

  @override
  Widget build(BuildContext context) => Container(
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
        Expanded(
          child: _ServiceTile(
            icon: FA.utensils,
            label: 'Food',
            sub: 'Local meals',
            color: BColors.green,
            onTap: onFood,
          ),
        ),
        Expanded(
          child: _ServiceTile(
            icon: FA.boxOpen,
            label: 'Express',
            sub: 'Send a parcel',
            color: BColors.green,
            badge: 'FAST',
            badgeColor: BColors.orange,
            onTap: onExpress,
          ),
        ),
        Expanded(
          child: _ServiceTile(
            icon: FA.gift,
            label: 'Pasalubong',
            sub: 'Mindoro treats',
            color: BColors.orange,
            badge: 'NEW',
            badgeColor: BColors.green,
            onTap: onPasalubong,
          ),
        ),
      ],
    ),
  );
}

class _ServiceTile extends StatelessWidget {
  const _ServiceTile({
    required this.icon,
    required this.label,
    required this.sub,
    required this.color,
    required this.onTap,
    this.badge,
    this.badgeColor,
  });

  final FaIconData icon;
  final String label;
  final String sub;
  final Color color;
  final String? badge;
  final Color? badgeColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '$label. $sub',
    child: InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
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
                  color: const Color(0xFFF4F6F5),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFE7EBE9)),
                ),
                child: FaIcon(icon, size: 28, color: color),
              ),
              if (badge != null)
                Positioned(
                  top: -13,
                  child: Tag(
                    badge!,
                    background: badgeColor,
                    foreground: Colors.white,
                    size: 9,
                  ),
                ),
            ],
          ),
          const SizedBox(height: BSpace.sm),
          Text(
            label,
            style: bText(
              13,
              weight: FontWeight.w800,
              color: const Color(0xFF1E293B),
            ),
          ),
          Text(sub, style: bText(10, color: BColors.s500)),
        ],
      ),
    ),
  );
}

class _PromoCard extends StatelessWidget {
  const _PromoCard(this.banner, {required this.onTap});

  final HomeBanner banner;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final width = (MediaQuery.sizeOf(context).width * 0.82)
        .clamp(0, 340)
        .toDouble();
    return Semantics(
      button: true,
      label: banner.title,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: SizedBox(
            width: width,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.network(
                  banner.photoUrl,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const DecoratedBox(
                    decoration: BoxDecoration(gradient: kOrangeGradient),
                  ),
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xE6E8650A), Color(0x00E8650A)],
                      stops: [0.35, 1],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(BSpace.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: width * 0.62,
                        child: Text(
                          banner.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: bText(
                            17,
                            weight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      if (banner.subtitle != null)
                        SizedBox(
                          width: width * 0.62,
                          child: Text(
                            banner.subtitle!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: bText(11, color: const Color(0xE6FFFFFF)),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StoreCard extends StatelessWidget {
  const _StoreCard(
    this.store, {
    required this.onTap,
    this.reasons = const [],
  });

  final Store store;
  final VoidCallback onTap;

  /// Why the store is suggested (automatic mode), shown instead of the
  /// description.
  final List<String> reasons;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 176,
    child: BCard(
      padding: EdgeInsets.zero,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            child: SizedBox(
              height: 118,
              width: double.infinity,
              child: (store.coverUrl ?? store.logoUrl) != null
                  ? Image.network(
                      (store.coverUrl ?? store.logoUrl)!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) =>
                          const ColoredBox(color: BColors.mint),
                    )
                  : const ColoredBox(
                      color: BColors.mint,
                      child: Center(
                        child: FaIcon(FA.utensils, color: BColors.green),
                      ),
                    ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            child: Text(
              store.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: bText(13, weight: FontWeight.w800),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
            child: Row(
              children: [
                if (store.ratingAvg != null) _Rating(store.ratingAvg!),
                if (reasons.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      reasons.join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: bText(
                        11,
                        color: BColors.green,
                        weight: FontWeight.w700,
                      ),
                    ),
                  ),
                ] else if (store.description != null) ...[
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      store.description!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: bText(11, color: BColors.s500),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _Rating extends StatelessWidget {
  const _Rating(this.value);

  final double value;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const FaIcon(FA.solidStar, size: 10, color: Color(0xFFF59E0B)),
      const SizedBox(width: 3),
      Text(
        value.toStringAsFixed(1),
        style: bText(11, weight: FontWeight.w700, color: BColors.s700),
      ),
    ],
  );
}

class _ExpressCta extends StatelessWidget {
  const _ExpressCta({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => BCard(
    onTap: onTap,
    radius: 20,
    bordered: false,
    gradient: const LinearGradient(colors: [BColors.green, BColors.greenLight]),
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'EXPRESS',
                style: bText(
                  11,
                  weight: FontWeight.w700,
                  color: const Color(0xB3FFFFFF),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                'Send a parcel now',
                style: bText(16, weight: FontWeight.w800, color: Colors.white),
              ),
              const SizedBox(height: 2),
              Text(
                'Fee from the shortest road route · cash',
                style: bText(12, color: const Color(0xBFFFFFFF)),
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
            border: Border.all(color: const Color(0x4DFFFFFF), width: 1.5),
          ),
          child: const FaIcon(FA.arrowRight, size: 16, color: Colors.white),
        ),
      ],
    ),
  );
}

class _ExpressIntro extends StatelessWidget {
  const _ExpressIntro({required this.online});

  final bool online;

  @override
  Widget build(BuildContext context) => EmptyView(
    icon: Icons.local_shipping_rounded,
    title: 'Send a parcel',
    message: online
        ? 'Book a rider. The fee uses the shortest road route. Cash only.'
        : 'Booking works when the app is connected to the server.',
    actionLabel: online ? 'Book a rider' : null,
    onAction: online ? () async => context.push(OrderPaths.express) : null,
  );
}
