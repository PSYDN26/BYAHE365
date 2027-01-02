import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../widgets/chat.dart';
import '../customer/auth.dart';
import '../data/mock.dart';
import '../geo/roads.dart';
import '../widgets/shell.dart';
import '../widgets/ui.dart';
import 'delivery.dart';

final riderNavKey = GlobalKey<NavigatorState>();

/// Byahe365 Partner app (rider). Android first, iOS-ready.
class RiderApp extends StatelessWidget {
  const RiderApp({super.key});
  @override
  Widget build(BuildContext context) => SplashPage(
    title: 'Partner app for riders',
    email: 'ramon@example.com',
    onLogin: () => riderNavKey.currentState?.pushAndRemoveUntil(
      instant(const LocationNoticePage()),
      (r) => false,
    ),
  );
}

class RiderState extends ChangeNotifier {
  bool online = false;
  int total = 312;
  double rating = 4.9;
  Order? active;
  final history = <DeliveryRecord>[
    DeliveryRecord(
      'BYH-24051',
      'Kusina ni Aling Nena',
      '123 Mabini St., Lalud, Calapan',
      2.8,
      2.9,
      96,
      49,
      'Dec 16, 10:49 AM',
    ),
    DeliveryRecord(
      'BYH-24044',
      'Calapan Pares Hub',
      'Brgy. Ilaya, Calapan',
      1.9,
      1.9,
      100,
      49,
      'Dec 16, 9:15 AM',
    ),
    DeliveryRecord(
      'BYH-24032',
      'Mindoro Grill House',
      'Brgy. Camilmil, Calapan',
      3.6,
      4.4,
      81,
      68,
      'Dec 16, 8:55 AM',
    ),
  ];
  void set(VoidCallback f) {
    f();
    notifyListeners();
  }
}

class DeliveryRecord {
  final String code, restaurant, address, when;
  final double plannedKm, actualKm, earning;
  final int matchPct;
  DeliveryRecord(
    this.code,
    this.restaurant,
    this.address,
    this.plannedKm,
    this.actualKm,
    this.matchPct,
    this.earning,
    this.when,
  );
}

final rider = RiderState();

/// Rider bottom nav, same as React RIDER_NAV.
final riderNav = <NavDef>[
  NavDef(FA.gaugeHigh, 'Dashboard', () => const RiderHomePage()),
  NavDef(FA.list, 'Pool', () => const RiderPoolPage()),
  NavDef(
    FA.truckFast,
    'Delivery',
    () => const RiderDeliveryPage(),
    center: true,
  ),
  NavDef(FA.clockRotateLeft, 'History', () => const RiderHistoryPage()),
  NavDef(FA.solidUser, 'Profile', () => const RiderProfilePage()),
];

Widget rShell(
  BuildContext context, {
  required int active,
  required Widget child,
}) => AppShell(
  nav: riderNav,
  active: active,
  badge: const Badge2('Rider', BColors.orangeText),
  initials: 'RC',
  name: 'Ramon Castillo',
  byaheId: 'BYAHE-R4500',
  unread: 1,
  onBell: () => snack(context, 'Rider inbox: new offers and admin messages'),
  onAvatar: () =>
      Navigator.of(context)
          .pushAndRemoveUntil(instant(const RiderProfilePage()), (r) => false),
  child: child,
);

/// Prominent disclosure before asking for location (Google Play rule for background location).
class LocationNoticePage extends StatelessWidget {
  const LocationNoticePage({super.key});
  @override
  Widget build(BuildContext context) {
    void next() =>
        Navigator.of(context)
            .pushAndRemoveUntil(instant(const RiderHomePage()), (r) => false);
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Spacer(),
              const IconTile(
                FA.locationCrosshairs,
                size: 72,
                iconSize: 30,
                radius: 20,
              ),
              const SizedBox(height: 20),
              Text(
                'Byahe365 Partner uses your location',
                style: ts(22, w: w9, h: 1.25),
              ),
              const SizedBox(height: 14),
              Text(
                'We collect your location to show you nearby orders, to check your delivery route on the hex map, and to show customers where their food is. '
                'During an active delivery, we also collect location when the app is closed or not in use. A notification shows while this happens. '
                'Tracking stops when the delivery ends or when you go offline.',
                style: ts(14, color: BColors.s600, h: 1.6),
              ),
              const Spacer(),
              GreenButton('Continue', onTap: next),
              const SizedBox(height: 8),
              Center(
                child: TextButton(
                  onPressed: next,
                  child: Text(
                    'Not now',
                    style: ts(14, w: w7, color: BColors.s500),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// React RiderHomePage (dashboard).
class RiderHomePage extends StatefulWidget {
  const RiderHomePage({super.key});
  @override
  State<RiderHomePage> createState() => _RiderHomePageState();
}

class _RiderHomePageState extends State<RiderHomePage> {
  Timer? _offerTimer;

  @override
  void dispose() {
    _offerTimer?.cancel();
    super.dispose();
  }

  void _setOnline(bool v) {
    rider.set(() => rider.online = v);
    _offerTimer?.cancel();
    if (v && rider.active == null) {
      _offerTimer = Timer(const Duration(seconds: 3), () {
        if (mounted && rider.online && rider.active == null)
          showOffer(
            context,
            liveOrders.firstWhere((o) => o.status == OrderStatus.ready),
          );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return rShell(
      context,
      active: 0,
      child: ListenableBuilder(
        listenable: rider,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (rider.active != null) ...[
              Box(
                onTap: () => Navigator.of(context).pushAndRemoveUntil(
                  instant(const RiderDeliveryPage()),
                  (r) => false,
                ),
                border: null,
                radius: 18,
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 16,
                ),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [BColors.green, BColors.sidebarEnd],
                ),
                shadow: [
                  BoxShadow(
                    color: BColors.green.withValues(alpha: 0.3),
                    blurRadius: 20,
                    offset: const Offset(0, 6),
                  ),
                ],
                child: Row(
                  children: [
                    IconTile(
                      FA.truckFast,
                      size: 42,
                      iconSize: 18,
                      radius: 12,
                      color: Colors.white,
                      bg: const Color(0x26FFFFFF),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'You have an active delivery!',
                            style: ts(14, w: w9, color: Colors.white),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Tap to view your current order',
                            style: ts(12, color: const Color(0xB3FFFFFF)),
                          ),
                        ],
                      ),
                    ),
                    fa(
                      FA.chevronRight,
                      size: 13,
                      color: const Color(0x99FFFFFF),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],
            // Status card
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: rider.online
                      ? const [Color(0xFF16A34A), Color(0xFF15803D)]
                      : const [BColors.s700, Color(0xFF1E293B)],
                ),
                boxShadow: [
                  BoxShadow(
                    color:
                        (rider.online ? const Color(0xFF16A34A) : BColors.s700)
                            .withValues(alpha: 0.3),
                    blurRadius: 20,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'RIDER STATUS',
                          style: ts(
                            11,
                            w: w6,
                            color: const Color(0x99FFFFFF),
                            ls: 0.5,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          rider.online ? 'Online' : 'Offline',
                          style: ts(22, w: w9, color: Colors.white),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          rider.online
                              ? 'Accepting new orders'
                              : 'Go online to receive orders',
                          style: ts(12, color: const Color(0x99FFFFFF)),
                        ),
                      ],
                    ),
                  ),
                  Toggle(
                    rider.online,
                    _setOnline,
                    onColor: const Color(0x4DFFFFFF),
                    w: 56,
                    h: 30,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.45,
              padding: EdgeInsets.zero,
              children: [
                _stat(
                  FA.truckFast,
                  BColors.green,
                  '${rider.total}',
                  'Total Deliveries',
                ),
                _stat(
                  FA.solidStar,
                  BColors.amber,
                  '${rider.rating}★',
                  'Your Rating',
                ),
                _stat(
                  FA.solidClock,
                  BColors.blue,
                  rider.active == null ? '0' : '1',
                  'Active Orders',
                ),
                Box(
                  onTap: () => Navigator.of(context).pushAndRemoveUntil(
                    instant(const RiderPoolPage()),
                    (r) => false,
                  ),
                  radius: 14,
                  color: BColors.orange.withValues(alpha: 0.03),
                  border: BColors.orange.withValues(alpha: 0.19),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      IconTile(
                        FA.listCheck,
                        color: BColors.orangeText,
                        size: 32,
                        iconSize: 13,
                        radius: 9,
                      ),
                      const Spacer(),
                      Row(
                        children: [
                          Text(
                            'View',
                            style: ts(14, w: w9, color: BColors.orangeText),
                          ),
                          const SizedBox(width: 4),
                          fa(
                            FA.chevronRight,
                            size: 10,
                            color: BColors.orangeText,
                          ),
                        ],
                      ),
                      Text(
                        'Available Offers',
                        style: ts(11, color: BColors.s400),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Box(
              padding: EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                    child: Text(
                      'QUICK ACTIONS',
                      style: ts(12, w: w7, color: BColors.s500, ls: 0.5),
                    ),
                  ),
                  _qa(
                    FA.list,
                    BColors.orangeText,
                    'Available Offers',
                    'Browse and claim open orders',
                    const RiderPoolPage(),
                  ),
                  _qa(
                    FA.truckFast,
                    BColors.green,
                    'Active Delivery',
                    'View your current order',
                    const RiderDeliveryPage(),
                  ),
                  _qa(
                    FA.clockRotateLeft,
                    BColors.blue,
                    'Delivery History',
                    'Past earnings & deliveries',
                    const RiderHistoryPage(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Box(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'RIDER INFO',
                    style: ts(12, w: w7, color: BColors.s500, ls: 0.5),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const Initials('R', size: 46, color: BColors.orange),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Ramon Castillo', style: ts(14, w: w8)),
                          Text(
                            '0917 000 0000 · MC 4512',
                            style: ts(12, color: BColors.s500),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: rider.online
                                      ? const Color(0xFF16A34A)
                                      : BColors.s400,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                rider.active != null
                                    ? 'Busy'
                                    : (rider.online ? 'Online' : 'Offline'),
                                style: ts(
                                  11,
                                  w: w6,
                                  color: rider.online
                                      ? const Color(0xFF16A34A)
                                      : BColors.s400,
                                ),
                              ),
                              Text(
                                ' · Calapan City',
                                style: ts(11, color: BColors.s400),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
            navGap,
          ],
        ),
      ),
    );
  }

  Widget _stat(FaIconData icon, Color c, String v, String l) => Box(
    radius: 14,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        IconTile(icon, color: c, size: 32, iconSize: 13, radius: 9),
        const Spacer(),
        Text(v, style: ts(18, w: w9)),
        const SizedBox(height: 2),
        Text(l, style: ts(11, color: BColors.s400)),
      ],
    ),
  );

  Widget _qa(FaIconData icon, Color c, String t, String s, Widget page) =>
      InkWell(
        onTap: () =>
            Navigator.of(context)
                .pushAndRemoveUntil(instant(page), (r) => false),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: BColors.s50)),
          ),
          child: Row(
            children: [
              IconTile(icon, color: c, size: 38, iconSize: 15, radius: 11),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t, style: ts(13, w: w7)),
                    Text(s, style: ts(11, color: BColors.s400)),
                  ],
                ),
              ),
              fa(FA.chevronRight, size: 11, color: BColors.s300),
            ],
          ),
        ),
      );
}

/// React "New Delivery Offer" sheet with countdown. Loud alert in the real app.
Future<void> showOffer(BuildContext context, Order o) async {
  final ok = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: false,
    barrierColor: const Color(0x8C000000),
    pageBuilder: (c, _, _) => _OfferSheet(o),
  );
  if (ok == true && context.mounted) {
    rider.set(() => rider.active = o);
    Navigator.of(context)
        .pushAndRemoveUntil(instant(const RiderDeliveryPage()), (r) => false);
  }
}

class _OfferSheet extends StatefulWidget {
  final Order o;
  const _OfferSheet(this.o);
  @override
  State<_OfferSheet> createState() => _OfferSheetState();
}

class _OfferSheetState extends State<_OfferSheet> {
  int left = 30;
  Timer? t;
  @override
  void initState() {
    super.initState();
    t = Timer.periodic(const Duration(seconds: 1), (_) {
      setState(() => left--);
      if (left <= 0) {
        t?.cancel();
        Navigator.pop(context, false);
      }
    });
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.o;
    final km = RoadNet.I.routes(o.restaurant.location, o.dropoff.pin).first.km;
    final urgent = left <= 10;
    return Align(
      alignment: Alignment.bottomCenter,
      child: Material(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(24),
          bottom: Radius.circular(20),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            fa(FA.volumeHigh, size: 11, color: BColors.s500),
                            const SizedBox(width: 6),
                            Text(
                              'NEW DELIVERY OFFER',
                              style: ts(
                                11,
                                w: w7,
                                color: BColors.s500,
                                ls: 0.6,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text('Order Assigned to You', style: ts(18, w: w9)),
                      ],
                    ),
                  ),
                  Container(
                    width: 52,
                    height: 52,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: urgent
                          ? const Color(0xFFFEF2F2)
                          : BColors.orange.withValues(alpha: 0.07),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '$left',
                          style: ts(
                            18,
                            w: w9,
                            color: urgent ? BColors.red : BColors.orangeText,
                            h: 1,
                          ),
                        ),
                        Text('sec', style: ts(9, color: BColors.s400)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: BColors.s50,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    _stop(
                      o.isParcel ? FA.boxOpen : FA.store,
                      BColors.green,
                      o.isParcel ? 'Parcel pickup' : 'Pickup',
                      o.pickupName,
                      o.pickupLine,
                    ),
                    const Padding(
                      padding: EdgeInsets.only(left: 40, top: 10, bottom: 10),
                      child: Divider(height: 1, color: Color(0xFFE8EDF2)),
                    ),
                    _stop(
                      FA.locationDot,
                      BColors.orangeText,
                      'Drop-off',
                      o.dropoff.line,
                      null,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  _metric(
                    FA.pesoSign,
                    BColors.green,
                    peso(FareConfig.deliveryFee(km)),
                    'Earnings',
                  ),
                  const SizedBox(width: 8),
                  _metric(
                    FA.route,
                    BColors.blue,
                    '${km.toStringAsFixed(1)} km',
                    'Road route',
                  ),
                  const SizedBox(width: 8),
                  _metric(
                    FA.bagShopping,
                    BColors.orangeText,
                    '${o.lines.fold(0, (a, l) => a + l.qty)} items',
                    'Items',
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () => Navigator.pop(context, false),
                      child: Container(
                        height: 50,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: BColors.s50,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: BColors.s200),
                        ),
                        child: Text(
                          'Decline',
                          style: ts(14, w: w7, color: BColors.s500),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: GreenButton(
                      'Accept Order',
                      icon: FA.solidCircleCheck,
                      gradient: const LinearGradient(
                        colors: [BColors.green, BColors.sidebarEnd],
                      ),
                      onTap: () => Navigator.pop(context, true),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stop(
    FaIconData icon,
    Color c,
    String label,
    String title,
    String? sub,
  ) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      IconTile(icon, color: c, size: 28, iconSize: 11, radius: 8),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label.toUpperCase(),
              style: ts(11, w: w7, color: BColors.s400, ls: 0.4),
            ),
            Text(title, style: ts(13, w: w7)),
            if (sub != null) Text(sub, style: ts(11, color: BColors.s500)),
          ],
        ),
      ),
    ],
  );

  Widget _metric(FaIconData icon, Color c, String v, String l) => Expanded(
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.withValues(alpha: 0.13)),
      ),
      child: Column(
        children: [
          fa(icon, size: 11, color: c),
          const SizedBox(height: 4),
          Text(v, style: ts(13, w: w8)),
          Text(l, style: ts(10, color: BColors.s400)),
        ],
      ),
    ),
  );
}

/// React RiderPoolPage: "Available Offers".
class RiderPoolPage extends StatelessWidget {
  const RiderPoolPage({super.key});
  @override
  Widget build(BuildContext context) {
    final pool = liveOrders
        .where(
          (o) =>
              o.status == OrderStatus.ready ||
              o.status == OrderStatus.preparing ||
              (o.isParcel && o.status == OrderStatus.pending),
        )
        .toList();
    return rShell(
      context,
      active: 1,
      child: ListenableBuilder(
        listenable: rider,
        builder: (context, _) => Column(
          children: [
            _greenHead(
              'Available Offers',
              '${pool.length} orders available',
              trailing: Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: Color(0x26FFFFFF),
                  shape: BoxShape.circle,
                ),
                child: fa(FA.arrowsRotate, size: 14, color: Colors.white),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Row(
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                          color: Color(0xFF16A34A),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        rider.online ? 'Auto-refreshes every 5 seconds' : 'You are offline. Go online on the Dashboard to grab orders.',
                        style: ts(11, color: BColors.s400),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  for (final o in pool) _offerCard(context, o),
                  navGap,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _offerCard(BuildContext context, Order o) {
    final km = RoadNet.I.routes(o.restaurant.location, o.dropoff.pin).first.km;
    final items = o.lines.fold(0, (a, l) => a + l.qty);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: BColors.s100),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0D0F172A),
              blurRadius: 8,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          children: [
            Container(height: 3, color: BColors.orange),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      IconTile(
                        o.isParcel
                            ? FA.boxOpen
                            : (o.kind == StoreKind.pasalubong
                                  ? FA.gift
                                  : FA.store),
                        size: 34,
                        iconSize: 13,
                        color: o.isParcel ? BColors.orangeText : BColors.s600,
                        bg: BColors.s100,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              o.isParcel
                                  ? 'Express · ${o.pickupName}'
                                  : o.restaurant.name,
                              style: ts(14, w: w8),
                            ),
                            Text(
                              o.isParcel
                                  ? '${o.parcel!.size} parcel · ${o.parcel!.description}'
                                  : (o.kind == StoreKind.pasalubong
                                        ? 'Pasalubong · Calapan City'
                                        : 'Calapan City'),
                              style: ts(11, color: BColors.s500),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                fa(FA.arrowDown, size: 9, color: BColors.s400),
                                const SizedBox(width: 4),
                                Text(
                                  o.dropoff.line.replaceAll(
                                    ', Oriental Mindoro',
                                    '',
                                  ),
                                  style: ts(11, color: BColors.s400),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _chip(
                        FA.route,
                        BColors.blue,
                        '${km.toStringAsFixed(1)} km',
                      ),
                      o.isParcel
                          ? _chip(FA.boxOpen, BColors.s600, o.parcel!.size)
                          : _chip(
                              FA.bagShopping,
                              BColors.s600,
                              '$items item${items == 1 ? '' : 's'}',
                            ),
                      _chip(
                        FA.solidClock,
                        BColors.orangeText,
                        '${o.ageMin}m ago',
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Your earning',
                              style: ts(11, color: BColors.s400),
                            ),
                            Text(
                              '${peso(FareConfig.deliveryFee(km))}.00',
                              style: ts(20, w: w9, color: BColors.orangeText),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(
                        width: 120,
                        child: GreenButton(
                          'Grab Order',
                          height: 44,
                          gradient: orangeGrad,
                          onTap: !rider.online || rider.active != null
                              ? null
                              : () {
                                  rider.set(() => rider.active = o);
                                  Navigator.of(context).pushAndRemoveUntil(
                                    instant(const RiderDeliveryPage()),
                                    (r) => false,
                                  );
                                },
                        ),
                      ),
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

  Widget _chip(FaIconData icon, Color c, String t) => Container(
    margin: const EdgeInsets.only(right: 8),
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(
      color: BColors.s50,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Row(
      children: [
        fa(icon, size: 10, color: c),
        const SizedBox(width: 5),
        Text(
          t,
          style: ts(11, w: w7, color: BColors.s700),
        ),
      ],
    ),
  );
}

Widget _greenHead(
  String title,
  String sub, {
  Widget? trailing,
  Widget? bottom,
}) => Container(
  width: double.infinity,
  padding: const EdgeInsets.fromLTRB(16, 22, 16, 18),
  decoration: const BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [BColors.green, BColors.sidebarEnd],
    ),
  ),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: ts(18, w: w9, color: Colors.white),
                ),
                if (sub.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(sub, style: ts(12, color: const Color(0xB3FFFFFF))),
                ],
              ],
            ),
          ),
          ?trailing,
        ],
      ),
      ?bottom,
    ],
  ),
);

/// React RiderHistoryPage.
Order? _orderOf(String code) =>
    [...liveOrders, ...pastOrders].where((o) => o.code == code).firstOrNull;

class RiderHistoryPage extends StatelessWidget {
  const RiderHistoryPage({super.key});
  @override
  Widget build(BuildContext context) => rShell(
    context,
    active: 3,
    child: ListenableBuilder(
      listenable: rider,
      builder: (context, _) {
        final earned = rider.history.fold<double>(0, (a, h) => a + h.earning);
        return Column(
          children: [
            _greenHead(
              'Delivery History',
              '',
              bottom: Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Row(
                  children: [
                    _glass(
                      FA.truckFast,
                      '${rider.history.length}',
                      'Total Deliveries',
                    ),
                    const SizedBox(width: 10),
                    _glass(FA.pesoSign, '${peso(earned)}.00', 'Total Earned'),
                  ],
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  for (final h in rider.history)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Box(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(h.restaurant, style: ts(14, w: w8)),
                                  const SizedBox(height: 3),
                                  Text(
                                    h.address,
                                    style: ts(12, color: BColors.s500),
                                  ),
                                  const SizedBox(height: 6),
                                  Row(
                                    children: [
                                      fa(
                                        FA.solidClock,
                                        size: 9,
                                        color: BColors.s400,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        h.when,
                                        style: ts(11, color: BColors.s400),
                                      ),
                                      const SizedBox(width: 10),
                                      fa(
                                        FA.route,
                                        size: 9,
                                        color: BColors.s400,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        '${h.plannedKm} km',
                                        style: ts(11, color: BColors.s400),
                                      ),
                                      const SizedBox(width: 10),
                                      fa(
                                        FA.hexagonNodes,
                                        size: 9,
                                        color: h.matchPct < 90
                                            ? BColors.orangeText
                                            : BColors.s400,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        '${h.matchPct}% on route',
                                        style: ts(
                                          11,
                                          color: h.matchPct < 90
                                              ? BColors.orangeText
                                              : BColors.s400,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  '${peso(h.earning)}.00',
                                  style: ts(
                                    15,
                                    w: w9,
                                    color: BColors.orangeText,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                const Chip2(
                                  'DELIVERED',
                                  bg: Color(0xFFF0FDF4),
                                  fg: Color(0xFF16A34A),
                                  size: 10,
                                ),
                                if (_orderOf(h.code) != null) ...[
                                  const SizedBox(height: 8),
                                  GestureDetector(
                                    onTap: () => openChat(
                                      context,
                                      _orderOf(h.code)!,
                                      ChatSide.rider,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        fa(
                                          FA.solidCommentDots,
                                          size: 11,
                                          color: BColors.green,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          'Chat · Report',
                                          style: ts(
                                            11,
                                            w: w8,
                                            color: BColors.green,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  navGap,
                ],
              ),
            ),
          ],
        );
      },
    ),
  );

  Widget _glass(FaIconData icon, String v, String l) => Expanded(
    child: Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0x1AFFFFFF),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          fa(icon, size: 14, color: const Color(0xCCFFFFFF)),
          const SizedBox(height: 8),
          Text(
            v,
            style: ts(18, w: w9, color: Colors.white),
          ),
          Text(l, style: ts(11, color: const Color(0x99FFFFFF))),
        ],
      ),
    ),
  );
}

/// Rider profile: same card style as the customer profile, plus account deletion.
class RiderProfilePage extends StatelessWidget {
  const RiderProfilePage({super.key});
  @override
  Widget build(BuildContext context) => rShell(
    context,
    active: 4,
    child: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Box(
          radius: 20,
          gradient: const LinearGradient(
            colors: [BColors.green, Color(0xFF036A5C)],
          ),
          border: null,
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              const Initials('RC', size: 60, color: BColors.orange),
              const SizedBox(width: 16),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Ramon Castillo',
                    style: ts(18, w: w9, color: Colors.white),
                  ),
                  Text(
                    'BYAHE-R4500 · Delivery Rider',
                    style: ts(12, color: const Color(0xBFFFFFFF)),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Box(
          radius: 20,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Eyebrow('Vehicle & Documents'),
              const SizedBox(height: 10),
              _kv(FA.motorcycle, 'Vehicle', 'Motorcycle · MC 4512'),
              _kv(FA.solidIdCard, "Driver's license", 'Approved'),
              _kv(FA.shieldHalved, 'KYC Status', 'Approved'),
              _kv(
                FA.locationCrosshairs,
                'Location',
                'Only while online / on delivery',
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        GreenButton(
          'Sign Out',
          icon: FA.rightFromBracket,
          color: const Color(0xFFDC2626),
          onTap: () =>
              Navigator.of(context)
                  .pushAndRemoveUntil(instant(const RiderApp()), (r) => false),
        ),
        const SizedBox(height: 10),
        Center(
          child: TextButton(
            onPressed: () => snack(
              context,
              'Delete account: asks to confirm, then removes profile and documents',
            ),
            child: Text(
              'Delete my account',
              style: ts(12, w: w7, color: BColors.s400),
            ),
          ),
        ),
        navGap,
      ],
    ),
  );

  Widget _kv(FaIconData icon, String k, String v) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Row(
      children: [
        SizedBox(width: 28, child: fa(icon, size: 13, color: BColors.green)),
        SizedBox(
          width: 120,
          child: Text(k, style: ts(12, color: BColors.s500)),
        ),
        Expanded(
          child: Text(v, style: ts(13, w: w7)),
        ),
      ],
    ),
  );
}
