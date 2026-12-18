import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../data/chat.dart';
import '../data/mock.dart';
import '../widgets/chat_ui.dart';
import '../widgets/shell.dart';
import '../widgets/ui.dart';

final merchantNavKey = GlobalKey<NavigatorState>();
final _rest = restaurants[0];

List<Order> get _mine => liveOrders.where((o) => o.restaurant == _rest).toList();

/// Merchant bottom nav / sidebar, same as React MERCHANT_NAV.
final merchantNav = <NavDef>[
  NavDef(FA.gaugeHigh, 'Dashboard', () => const MerchantDashboard(), center: true),
  NavDef(FA.bagShopping, 'Orders', () => const MerchantOrdersPage()),
  NavDef(FA.utensils, 'Menu', () => const MerchantMenuPage()),
  NavDef(FA.store, 'Restaurant', () => const MerchantRestaurantPage()),
  NavDef(FA.solidUser, 'Profile', () => const MerchantProfilePage()),
];

/// Ticks so new orders arrive while the merchant looks at the portal (loud alert in the real app).
class MerchantFeed extends ChangeNotifier {
  Timer? _t;
  int sent = 0;
  void start() {
    _t ??= Timer.periodic(const Duration(seconds: 20), (_) => _newOrder());
    Future.delayed(const Duration(seconds: 4), _newOrder);
  }

  void changed() => notifyListeners();

  void _newOrder() {
    if (sent >= 3) return;
    sent++;
    final o = makeOrder(
      'BYH-${24090 + sent}',
      ['Carla M.', 'Joel P.', 'Ana R.'][sent - 1],
      _rest,
      addresses[1],
      [CartLine(_rest.menu[sent % 3], 1 + sent % 2), CartLine(_rest.menu[3 + sent % 3], 1)],
      0,
      OrderStatus.pending,
    )..ifUnavailable = sent.isEven ? IfUnavailable.call : IfUnavailable.remove;
    liveOrders.insert(0, o);
    notifyListeners();
    final ctx = merchantNavKey.currentContext;
    if (ctx == null) return;
    // Loud alert: stays on screen (and rings in the real app) until the merchant opens it.
    showDialog(
      context: ctx,
      barrierDismissible: false,
      builder: (c) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 64,
                  height: 64,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: BColors.orange.withValues(alpha: 0.12), shape: BoxShape.circle),
                  child: fa(FA.bellConcierge, size: 28, color: BColors.orangeText),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    fa(FA.volumeHigh, size: 11, color: BColors.s500),
                    const SizedBox(width: 6),
                    Text('NEW ORDER', style: ts(11, w: w8, color: BColors.s500, ls: 0.8)),
                  ],
                ),
                const SizedBox(height: 4),
                Text('#${o.code}', style: ts(20, w: w9)),
                const SizedBox(height: 6),
                Text('${o.itemsText} · ${peso(o.subtotal)}', textAlign: TextAlign.center, style: ts(13, color: BColors.s600)),
                const SizedBox(height: 20),
                GreenButton(
                  'Open Order',
                  color: BColors.green,
                  onTap: () {
                    Navigator.pop(c);
                    merchantNavKey.currentState?.push(instant(MerchantOrderDetailPage(o)));
                  },
                ),
                const SizedBox(height: 8),
                TextButton(onPressed: () => Navigator.pop(c), child: Text('Later', style: ts(13, w: w7, color: BColors.s500))),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

final merchantFeed = MerchantFeed()..start();

Widget mShell(BuildContext context, {required int active, required Widget child, bool hideNav = false}) => ListenableBuilder(
  listenable: merchantFeed,
  builder: (context, _) => AppShell(
    nav: merchantNav,
    active: active,
    hideNav: hideNav,
    badge: const Badge2('Merchant', BColors.blue),
    initials: 'NR',
    name: 'Nena Ramos',
    byaheId: 'BYAHE-M1003',
    unread: _mine.where((o) => o.status == OrderStatus.pending).length,
    onBell: () => Navigator.of(context).pushAndRemoveUntil(instant(const MerchantOrdersPage()), (r) => false),
    onAvatar: () => Navigator.of(context).pushAndRemoveUntil(instant(const MerchantProfilePage()), (r) => false),
    pageBg: BColors.s50,
    child: child,
  ),
);

(String, Color, Color) mStatus(OrderStatus s) => switch (s) {
  OrderStatus.pending => ('Pending', BColors.orangeText, const Color(0xFFFFF7ED)),
  OrderStatus.accepted => ('Accepted', BColors.blue, const Color(0xFFEFF6FF)),
  OrderStatus.preparing => ('Preparing', const Color(0xFFB45309), const Color(0xFFFFFBEB)),
  OrderStatus.ready => ('Ready', const Color(0xFF16A34A), const Color(0xFFF0FDF4)),
  OrderStatus.assigned => ('Rider Assigned', BColors.purple, const Color(0xFFF5F3FF)),
  OrderStatus.pickedUp => ('On the Way', const Color(0xFF0E7490), const Color(0xFFECFEFF)),
  OrderStatus.delivered => ('Delivered', BColors.green, BColors.mint),
  OrderStatus.cancelled => ('Cancelled', const Color(0xFFDC2626), const Color(0xFFFEF2F2)),
};

Widget mChip(OrderStatus s) {
  final m = mStatus(s);
  return Chip2(m.$1, bg: m.$3, fg: m.$2);
}

void _open(BuildContext context, Widget page) => Navigator.of(context).push(instant(page));
void _tab(BuildContext context, Widget page) => Navigator.of(context).pushAndRemoveUntil(instant(page), (r) => false);

/// React MerchantDashboard.
class MerchantDashboard extends StatelessWidget {
  const MerchantDashboard({super.key});
  @override
  Widget build(BuildContext context) => mShell(
    context,
    active: 0,
    child: ListenableBuilder(
      listenable: merchantFeed,
      builder: (context, _) {
        final active = _mine.where((o) => o.status != OrderStatus.delivered && o.status != OrderStatus.cancelled).toList();
        final revenue = _mine.fold<double>(0, (a, o) => a + o.subtotal) + 1311;
        return ListView(
          padding: EdgeInsets.zero,
          children: [
            Container(
              color: BColors.green,
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Merchant Dashboard', style: ts(13, color: const Color(0xB3FFFFFF))),
                  const SizedBox(height: 6),
                  Text(_rest.name, style: ts(20, w: w9, color: Colors.white)),
                  const SizedBox(height: 6),
                  const Chip2('ACTIVE', bg: Color(0x33FFFFFF), fg: Colors.white, size: 10, radius: 6),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      _stat(FA.fire, BColors.orange, '${active.length}', 'Active Orders'),
                      const SizedBox(width: 10),
                      _stat(FA.receipt, BColors.blue, '${_mine.length}', "Today's Orders"),
                      const SizedBox(width: 10),
                      _stat(FA.pesoSign, BColors.green, peso(revenue), "Today's Revenue"),
                    ],
                  ),
                  const SizedBox(height: 16),
                  GridView(
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 10, crossAxisSpacing: 10, mainAxisExtent: 118),
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    padding: EdgeInsets.zero,
                    children: [
                      _tile(context, FA.bagShopping, BColors.orangeText, 'Live Orders', '${active.length} active', const MerchantOrdersPage()),
                      _tile(context, FA.utensils, BColors.blue, 'Manage Menu', 'Add & edit items', const MerchantMenuPage()),
                      _tile(context, FA.store, BColors.green, 'Restaurant', 'Edit profile', const MerchantRestaurantPage()),
                      _tile(context, FA.solidClock, BColors.purple, 'Hours', 'Set schedule', const MerchantRestaurantPage()),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(child: Text('Active Orders', style: ts(14, w: w8))),
                      GestureDetector(
                        onTap: () => _tab(context, const MerchantOrdersPage()),
                        child: Text('See all', style: ts(12, w: w8, color: BColors.green)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  for (final o in active)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Box(
                        onTap: () => _open(context, MerchantOrderDetailPage(o)),
                        radius: 12,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('#${o.code}', style: ts(14, w: w8)),
                                  Text('${o.lines.length} items · ${peso(o.subtotal)}', style: ts(11, color: BColors.s500)),
                                ],
                              ),
                            ),
                            mChip(o.status),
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

  Widget _stat(FaIconData icon, Color c, String v, String l) => Expanded(
    child: Box(
      radius: 14,
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
      child: Column(
        children: [
          fa(icon, size: 20, color: c),
          const SizedBox(height: 6),
          FittedBox(child: Text(v, style: ts(16, w: w9))),
          const SizedBox(height: 2),
          Text(l, style: ts(10, w: w6, color: BColors.s500), textAlign: TextAlign.center),
        ],
      ),
    ),
  );

  Widget _tile(BuildContext context, FaIconData icon, Color c, String t, String s, Widget page) => Box(
    onTap: () => _tab(context, page),
    radius: 14,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        IconTile(icon, color: c, size: 40, iconSize: 17, radius: 12),
        const Spacer(),
        Text(t, style: ts(14, w: w8)),
        const SizedBox(height: 2),
        Text(s, style: ts(11, color: BColors.s400)),
      ],
    ),
  );
}

/// React MerchantOrdersPage: New / In Progress / Done tabs.
class MerchantOrdersPage extends StatefulWidget {
  const MerchantOrdersPage({super.key});
  @override
  State<MerchantOrdersPage> createState() => _MerchantOrdersPageState();
}

class _MerchantOrdersPageState extends State<MerchantOrdersPage> {
  int tab = 0;
  @override
  Widget build(BuildContext context) => mShell(
    context,
    active: 1,
    child: ListenableBuilder(
      listenable: merchantFeed,
      builder: (context, _) {
        bool inTab(Order o, int t) => switch (t) {
          0 => o.status == OrderStatus.pending,
          1 => [OrderStatus.accepted, OrderStatus.preparing, OrderStatus.ready, OrderStatus.assigned].contains(o.status),
          _ => [OrderStatus.pickedUp, OrderStatus.delivered, OrderStatus.cancelled].contains(o.status),
        };
        final list = _mine.where((o) => inTab(o, tab)).toList();
        return Column(
          children: [
            Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
              child: Row(
                children: [
                  Expanded(child: Text('Orders', style: ts(18, w: w8))),
                  GestureDetector(
                    onTap: () => setState(() {}),
                    child: IconTile(FA.arrowsRotate, size: 36, iconSize: 14, radius: 10, bg: BColors.green.withValues(alpha: 0.06)),
                  ),
                ],
              ),
            ),
            UnderTabs(const ['New', 'In Progress', 'Done'], tab, (i) => setState(() => tab = i), expand: true, counts: {0: _mine.where((o) => inTab(o, 0)).length}),
            Expanded(
              child: list.isEmpty
                  ? Center(child: Text('No orders here', style: ts(13, w: w7, color: BColors.s400)))
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        for (final o in list)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Box(
                              onTap: () => _open(context, MerchantOrderDetailPage(o)),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(child: Text('#${o.code}', style: ts(15, w: w8))),
                                      mChip(o.status),
                                    ],
                                  ),
                                  Text('${o.ageMin} min ago · ${o.lines.length} items', style: ts(11, color: BColors.s400)),
                                  const SizedBox(height: 10),
                                  Text(o.lines.map((l) => '${l.item.name} ×${l.qty}').join(', '), style: ts(12, color: BColors.s600)),
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      Expanded(child: Text(peso(o.subtotal), style: ts(13, w: w9, color: BColors.green))),
                                      fa(FA.chevronRight, size: 12, color: BColors.s300),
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
}

/// React MerchantOrderDetailPage: Accept / Decline, then Start Preparing, Mark as Ready.
class MerchantOrderDetailPage extends StatefulWidget {
  final Order o;
  const MerchantOrderDetailPage(this.o, {super.key});
  @override
  State<MerchantOrderDetailPage> createState() => _MerchantOrderDetailPageState();
}

class _MerchantOrderDetailPageState extends State<MerchantOrderDetailPage> {
  bool _called = false;

  /// One order line. While the order is new, the shop taps it to mark it not available.
  Widget _line(CartLine l, bool pending) {
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          if (pending) ...[
            Container(
              width: 20,
              height: 20,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: l.unavailable ? const Color(0xFFDC2626) : Colors.white,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: l.unavailable ? const Color(0xFFDC2626) : BColors.s300, width: 1.5),
              ),
              child: l.unavailable ? fa(FA.xmark, size: 11, color: Colors.white) : null,
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Text(
              '${l.item.name} × ${l.qty}',
              style: ts(13, color: l.unavailable ? BColors.s400 : BColors.s700).copyWith(decoration: l.unavailable ? TextDecoration.lineThrough : null),
            ),
          ),
          if (l.unavailable) ...[
            const Chip2('NOT AVAILABLE', bg: Color(0xFFFEE2E2), fg: Color(0xFF991B1B), size: 9, radius: 6),
            const SizedBox(width: 8),
          ],
          Text(l.unavailable ? peso(0) : peso(l.qty * l.item.price), style: ts(13, w: w8, color: l.unavailable ? BColors.s400 : BColors.green)),
        ],
      ),
    );
    if (!pending) return row;
    return GestureDetector(
      onTap: () => setState(() => l.unavailable = !l.unavailable),
      child: MouseRegion(cursor: SystemMouseCursors.click, child: row),
    );
  }

  /// The customer's tick from checkout, and the Call button when they asked for a call.
  Widget _choiceCard(BuildContext context, Order o, bool pending) {
    final call = o.ifUnavailable == IfUnavailable.call;
    final needCall = pending && call && o.removed.isNotEmpty;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: needCall ? const Color(0xFFFFF7ED) : BColors.mint,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: needCall ? const Color(0xFFFED7AA) : const Color(0xFFB2EBE2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              fa(call ? FA.phone : FA.listCheck, size: 13, color: needCall ? BColors.orangeText : BColors.green),
              const SizedBox(width: 8),
              Expanded(
                child: Text.rich(
                  TextSpan(text: 'If an item is not available: ', children: [TextSpan(text: o.ifUnavailable.label, style: ts(13, w: w8))]),
                  style: ts(13, color: BColors.s700),
                ),
              ),
            ],
          ),
          if (needCall) ...[
            const SizedBox(height: 8),
            Text(
              _called
                  ? 'Called. Accept without the item if the customer agreed, or decline if they want to cancel.'
                  : 'The customer asked to be called before you change the order.',
              style: ts(12, color: const Color(0xFF9A3412), h: 1.4),
            ),
            const SizedBox(height: 10),
            GreenButton(
              _called ? 'Call again' : 'Call ${o.customer}',
              icon: FA.phone,
              color: BColors.orangeDeep,
              height: 44,
              onTap: () async {
                await Navigator.of(context).push(
                  instant(CallPage(o, ChatSide.rider, o.customer, 'Customer · from ${o.restaurant.name}', gate: () => o.status == OrderStatus.pending)),
                );
                if (mounted) setState(() => _called = true);
              },
            ),
          ] else if (pending && o.removed.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('The customer is told the item was removed and the new total.', style: ts(12, color: BColors.s600)),
          ],
        ],
      ),
    );
  }

  void _set(OrderStatus s) {
    setState(() => widget.o.status = s);
    merchantFeed.changed();
    if (s == OrderStatus.ready) {
      Future.delayed(const Duration(seconds: 4), () {
        if (widget.o.status == OrderStatus.ready) {
          widget.o.rider = 'Carlo B.';
          _set(OrderStatus.assigned);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.o;
    final m = mStatus(o.status);
    final pending = o.status == OrderStatus.pending;
    final allOut = o.lines.every((l) => l.unavailable);
    return mShell(
      context,
      active: 1,
      hideNav: true,
      child: Column(
        children: [
          PageHead(
            'Order #${o.code}',
            sub: '${o.placed.month}/${o.placed.day}/${o.placed.year}, ${TimeOfDay.fromDateTime(o.placed).format(context)}',
            trailing: Chip2(o.status == OrderStatus.pending ? 'Waiting for Confirmation' : m.$1, bg: m.$3, fg: m.$2),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Box(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text('Order Items', style: ts(14, w: w8))),
                          if (pending) Text('Tap an item that is out', style: ts(11, color: BColors.s400)),
                        ],
                      ),
                      const SizedBox(height: 10),
                      for (final l in o.lines) _line(l, pending),
                      const Divider(height: 20, color: BColors.s100),
                      Row(
                        children: [
                          Expanded(child: Text('Total', style: ts(14, w: w8))),
                          Text(peso(o.subtotal), style: ts(14, w: w9, color: BColors.green)),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (!o.isParcel) _choiceCard(context, o, pending),
                Box(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Delivery Address', style: ts(14, w: w8)),
                      const SizedBox(height: 8),
                      Text(o.dropoff.line, style: ts(13, color: BColors.s600)),
                      const SizedBox(height: 14),
                      Text('Special Instructions', style: ts(14, w: w8)),
                      const SizedBox(height: 8),
                      Text('No onions', style: ts(13, color: BColors.s600)),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (o.rider != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF5F3FF),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFDDD6FE)),
                    ),
                    child: Row(
                      children: [
                        fa(FA.motorcycle, size: 15, color: BColors.purple),
                        const SizedBox(width: 10),
                        Text('Rider Assigned: ${o.rider}', style: ts(13, w: w7, color: BColors.purple)),
                      ],
                    ),
                  ),
                if (o.status == OrderStatus.ready)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: const Color(0xFFF0FDF4), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFBBF7D0))),
                    child: Row(
                      children: [
                        const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF16A34A))),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Notifying Riders... Nearby riders are being notified automatically. This usually takes under a minute.',
                            style: ts(12, w: w6, color: const Color(0xFF166534), h: 1.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(color: const Color(0xFFFFF7ED), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFFED7AA))),
                  child: Row(
                    children: [
                      fa(FA.solidClock, size: 15, color: BColors.orange),
                      const SizedBox(width: 10),
                      Text.rich(
                        TextSpan(
                          text: 'Prep time: ',
                          children: [TextSpan(text: '15 min', style: ts(13, w: w9, color: const Color(0xFF9A3412)))],
                        ),
                        style: ts(13, color: const Color(0xFF9A3412)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                if (o.status == OrderStatus.pending) ...[
                  GreenButton(
                    allOut
                        ? 'All items unavailable'
                        : o.removed.isEmpty
                        ? 'Accept Order'
                        : 'Accept without ${o.removed.length} item${o.removed.length == 1 ? '' : 's'} · ${peso(o.subtotal)}',
                    icon: FA.solidCircleCheck,
                    color: allOut ? BColors.s300 : BColors.green,
                    height: 52,
                    onTap: allOut ? null : () => _set(OrderStatus.accepted),
                  ),
                  const SizedBox(height: 10),
                  GestureDetector(
                    onTap: () => _set(OrderStatus.cancelled),
                    child: Container(
                      height: 50,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: const Color(0xFFFEF2F2), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFFECACA), width: 1.5)),
                      child: Text('Decline Order', style: ts(14, w: w8, color: const Color(0xFFDC2626))),
                    ),
                  ),
                ],
                if (o.status == OrderStatus.accepted)
                  GreenButton('Start Preparing', icon: FA.fireBurner, color: BColors.green, height: 52, onTap: () => _set(OrderStatus.preparing)),
                if (o.status == OrderStatus.preparing)
                  GreenButton('Mark as Ready', icon: FA.box, color: BColors.green, height: 52, onTap: () => _set(OrderStatus.ready)),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// React MerchantMenuPage.
class MerchantMenuPage extends StatefulWidget {
  const MerchantMenuPage({super.key});
  @override
  State<MerchantMenuPage> createState() => _MerchantMenuPageState();
}

class _MerchantMenuPageState extends State<MerchantMenuPage> {
  int tab = 0;
  @override
  Widget build(BuildContext context) {
    final cats = <String>[];
    for (final m in _rest.menu) {
      if (!cats.contains(m.category)) cats.add(m.category);
    }
    final items = _rest.menu.where((m) => m.category == cats[tab]).toList();
    return mShell(
      context,
      active: 2,
      child: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Row(
              children: [
                Expanded(child: Text('Menu', style: ts(18, w: w8))),
                _smallBtn('+ Category', BColors.s100, BColors.s900, () => snack(context, 'Add category')),
              ],
            ),
          ),
          UnderTabs(cats, tab, (i) => setState(() => tab = i)),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  children: [
                    Expanded(child: Text('${cats[tab]} (${items.length})', style: ts(13, w: w8))),
                    _smallBtn('+ Add Item', BColors.green, Colors.white, () => snack(context, 'Add item form')),
                  ],
                ),
                const SizedBox(height: 12),
                for (final m in items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Box(
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(m.name, style: ts(14, w: w8)),
                                const SizedBox(height: 4),
                                Text(peso(m.price), style: ts(13, w: w8, color: BColors.green)),
                              ],
                            ),
                          ),
                          Toggle(m.available, (v) => setState(() => m.available = v)),
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: () => snack(context, 'Edit ${m.name}'),
                            child: Container(
                              width: 32,
                              height: 32,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), border: Border.all(color: BColors.s200)),
                              child: fa(FA.pen, size: 12, color: BColors.s600),
                            ),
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
      ),
    );
  }

  Widget _smallBtn(String t, Color bg, Color fg, VoidCallback onTap) => GestureDetector(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
      child: Text(t, style: ts(12, w: w8, color: fg)),
    ),
  );
}

/// React MerchantRestaurantPage: Restaurant Profile form.
class MerchantRestaurantPage extends StatefulWidget {
  const MerchantRestaurantPage({super.key});
  @override
  State<MerchantRestaurantPage> createState() => _MerchantRestaurantPageState();
}

class _MerchantRestaurantPageState extends State<MerchantRestaurantPage> {
  @override
  Widget build(BuildContext context) => mShell(
    context,
    active: 3,
    child: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Restaurant Profile', style: ts(18, w: w8)),
        const SizedBox(height: 14),
        Box(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: Text('Status', style: ts(13, w: w7, color: BColors.s700))),
                  Text(_rest.open ? 'Active' : 'Closed', style: ts(13, w: w8, color: _rest.open ? const Color(0xFF16A34A) : BColors.s400)),
                  const SizedBox(width: 10),
                  Toggle(_rest.open, (v) => setState(() => _rest.open = v)),
                ],
              ),
              const SizedBox(height: 16),
              Field(label: 'Name', hint: 'Restaurant name', initial: _rest.name),
              const SizedBox(height: 14),
              const Field(label: 'Description', hint: 'Short description', initial: 'Home-style Filipino meals in Calapan.', lines: 3),
              const SizedBox(height: 14),
              Field(label: 'Category', hint: 'Category', initial: _rest.category),
              const SizedBox(height: 14),
              const Field(label: 'Opening hours', hint: '8:00 AM – 9:00 PM', initial: '8:00 AM – 9:00 PM, Mon–Sun'),
              const SizedBox(height: 14),
              const Field(label: 'Cover Photo URL', hint: 'https://...'),
              const SizedBox(height: 14),
              const Field(label: 'Logo URL', hint: 'https://...'),
              const SizedBox(height: 20),
              GreenButton('Save Changes', color: BColors.green, onTap: () => snack(context, 'Saved successfully!')),
            ],
          ),
        ),
        navGap,
      ],
    ),
  );
}

class MerchantProfilePage extends StatelessWidget {
  const MerchantProfilePage({super.key});
  @override
  Widget build(BuildContext context) => mShell(
    context,
    active: 4,
    child: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Box(
          radius: 20,
          gradient: const LinearGradient(colors: [BColors.green, BColors.greenDark]),
          border: null,
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              const Initials('NR', size: 60, color: BColors.orange),
              const SizedBox(width: 16),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Nena Ramos', style: ts(18, w: w9, color: Colors.white)),
                  Text('BYAHE-M1003 · Merchant owner', style: ts(12, color: const Color(0xBFFFFFFF))),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Box(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Eyebrow('Order alerts'),
              const SizedBox(height: 10),
              Row(
                children: [
                  fa(FA.volumeHigh, size: 14, color: BColors.green),
                  const SizedBox(width: 10),
                  Expanded(child: Text('Loud sound for new orders (repeats until opened)', style: ts(13, w: w6))),
                  Toggle(true, (_) {}),
                ],
              ),
            ],
          ),
        ),
        navGap,
      ],
    ),
  );
}
