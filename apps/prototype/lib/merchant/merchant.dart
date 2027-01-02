import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../data/mock.dart';
import '../widgets/chat.dart';
import '../widgets/photo_upload.dart';
import '../widgets/shell.dart';
import '../widgets/ui.dart';

part 'modes.dart';

final merchantNavKey = GlobalKey<NavigatorState>();
final _rest = restaurants[0];

List<Order> get _mine =>
    liveOrders.where((o) => o.restaurant == _rest).toList();

/// Merchant bottom nav / sidebar, same as React MERCHANT_NAV.
final merchantNav = <NavDef>[
  NavDef(
    FA.gaugeHigh,
    'Dashboard',
    () => const MerchantDashboard(),
    center: true,
  ),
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
      sent == 3
          ? [
              CartLine(_rest.menu[3], 4),
              CartLine(_rest.menu[4], 2),
            ] // large order: needs a deposit
          : [
              CartLine(_rest.menu[sent % 3], 1 + sent % 2),
              CartLine(_rest.menu[3 + sent % 3], 1),
            ],
      0,
      OrderStatus.pending,
    )..ifMissing = sent == 2 ? IfMissing.call : IfMissing.remove;
    o.deposit = _rest.depositFor(o.total);
    liveOrders.insert(0, o);
    notifyListeners();
    // No pop-up (Sherwin, Dec 18): the POS order list / the new-order bar shows it and blinks until accepted.
    // Real app: alert sound loops until someone taps Accept.
    if (o.deposit > 0) {
      chatHub.watch(o);
      // Demo: the customer sends proof 25 s later.
      Timer(const Duration(seconds: 25), () {
        if (o.needsDeposit && o.active)
          chatHub.addProof(o, asset: 'assets/photos/proof_sample.jpg');
      });
    }
  }
}

final merchantFeed = MerchantFeed()..start();

/// [active] = index in merchantNav, or give [label] (e.g. 'Chats'). The nav list depends on the mode.
Widget mShell(
  BuildContext context, {
  int active = -1,
  String? label,
  required Widget child,
  bool hideNav = false,
}) => ListenableBuilder(
  listenable: merchantFeed,
  builder: (context, _) => AppShell(
    nav: navNow,
    active: navNow.indexWhere(
      (n) =>
          n.label == (label ?? (active >= 0 ? merchantNav[active].label : '')),
    ),
    hideNav: hideNav,
    badge: Badge2(switch (merchantMode.value) {
      MerchantMode.pos => 'POS',
      MerchantMode.foh => 'FOH',
      MerchantMode.solo => 'One-phone',
      null => 'Merchant',
    }, BColors.blue),
    collapsed: posMode,
    actions: [
      ShellAction(FA.arrowsRotate, 'Change mode', () => setMerchantMode(null)),
      ShellAction(FA.arrowRightFromBracket, 'Log out', merchantLogout),
    ],
    initials: 'NR',
    name: 'Nena Ramos',
    byaheId: 'BYAHE-M1003',
    unread: _mine.where((o) => o.status == OrderStatus.pending).length,
    onBell: () => Navigator.of(context)
        .pushAndRemoveUntil(instant(const MerchantOrdersPage()), (r) => false),
    onAvatar: () => Navigator.of(context)
        .pushAndRemoveUntil(instant(const MerchantProfilePage()), (r) => false),
    pageBg: BColors.s50,
    child: child,
  ),
);

(String, Color, Color) mStatus(OrderStatus s) => switch (s) {
  OrderStatus.pending => (
    'Pending',
    BColors.orangeText,
    const Color(0xFFFFF7ED),
  ),
  OrderStatus.accepted => ('Accepted', BColors.blue, const Color(0xFFEFF6FF)),
  OrderStatus.preparing => (
    'Preparing',
    const Color(0xFFB45309),
    const Color(0xFFFFFBEB),
  ),
  OrderStatus.ready => (
    'Ready',
    const Color(0xFF16A34A),
    const Color(0xFFF0FDF4),
  ),
  OrderStatus.assigned => (
    'Rider Assigned',
    BColors.purple,
    const Color(0xFFF5F3FF),
  ),
  OrderStatus.pickedUp => (
    'On the Way',
    const Color(0xFF0E7490),
    const Color(0xFFECFEFF),
  ),
  OrderStatus.delivered => ('Delivered', BColors.green, BColors.mint),
  OrderStatus.cancelled => (
    'Cancelled',
    const Color(0xFFDC2626),
    const Color(0xFFFEF2F2),
  ),
};

Widget mChip(OrderStatus s) {
  final m = mStatus(s);
  return Chip2(m.$1, bg: m.$3, fg: m.$2);
}

void _open(BuildContext context, Widget page) =>
    Navigator.of(context).push(instant(page));
void _tab(BuildContext context, Widget page) =>
    Navigator.of(context).pushAndRemoveUntil(instant(page), (r) => false);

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
        final active = _mine
            .where(
              (o) =>
                  o.status != OrderStatus.delivered &&
                  o.status != OrderStatus.cancelled,
            )
            .toList();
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
                  Text(
                    'Merchant Dashboard',
                    style: ts(13, color: const Color(0xB3FFFFFF)),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _rest.name,
                    style: ts(20, w: w9, color: Colors.white),
                  ),
                  const SizedBox(height: 6),
                  const Chip2(
                    'ACTIVE',
                    bg: Color(0x33FFFFFF),
                    fg: Colors.white,
                    size: 10,
                    radius: 6,
                  ),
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
                      _stat(
                        FA.fire,
                        BColors.orange,
                        '${active.length}',
                        'Active Orders',
                      ),
                      const SizedBox(width: 10),
                      _stat(
                        FA.receipt,
                        BColors.blue,
                        '${_mine.length}',
                        "Today's Orders",
                      ),
                      const SizedBox(width: 10),
                      _stat(
                        FA.pesoSign,
                        BColors.green,
                        peso(revenue),
                        "Today's Revenue",
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  GridView(
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 10,
                          mainAxisExtent: 118,
                        ),
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    padding: EdgeInsets.zero,
                    children: [
                      _tile(
                        context,
                        FA.bagShopping,
                        BColors.orangeText,
                        'Live Orders',
                        '${active.length} active',
                        const MerchantOrdersPage(),
                      ),
                      _tile(
                        context,
                        FA.utensils,
                        BColors.blue,
                        'Manage Menu',
                        'Add & edit items',
                        const MerchantMenuPage(),
                      ),
                      _tile(
                        context,
                        FA.store,
                        BColors.green,
                        'Restaurant',
                        'Edit profile',
                        const MerchantRestaurantPage(),
                      ),
                      _tile(
                        context,
                        FA.solidClock,
                        BColors.purple,
                        'Hours',
                        'Set schedule',
                        const MerchantRestaurantPage(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: Text('Active Orders', style: ts(14, w: w8)),
                      ),
                      GestureDetector(
                        onTap: () => _tab(context, const MerchantOrdersPage()),
                        child: Text(
                          'See all',
                          style: ts(12, w: w8, color: BColors.green),
                        ),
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
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('#${o.code}', style: ts(14, w: w8)),
                                  Text(
                                    '${o.lines.length} items · ${peso(o.subtotal)}',
                                    style: ts(11, color: BColors.s500),
                                  ),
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
          FittedBox(
            child: Text(v, style: ts(16, w: w9)),
          ),
          const SizedBox(height: 2),
          Text(
            l,
            style: ts(10, w: w6, color: BColors.s500),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    ),
  );

  Widget _tile(
    BuildContext context,
    FaIconData icon,
    Color c,
    String t,
    String s,
    Widget page,
  ) => Box(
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
          1 => [
            OrderStatus.accepted,
            OrderStatus.preparing,
            OrderStatus.ready,
            OrderStatus.assigned,
          ].contains(o.status),
          _ => [
            OrderStatus.pickedUp,
            OrderStatus.delivered,
            OrderStatus.cancelled,
          ].contains(o.status),
        };
        final list = _mine.where((o) => inTab(o, tab)).toList();
        return Column(
          children: [
            Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text('Orders', style: ts(18, w: w8)),
                  ),
                  GestureDetector(
                    onTap: () => setState(() {}),
                    child: IconTile(
                      FA.arrowsRotate,
                      size: 36,
                      iconSize: 14,
                      radius: 10,
                      bg: BColors.green.withValues(alpha: 0.06),
                    ),
                  ),
                ],
              ),
            ),
            UnderTabs(
              const ['New', 'In Progress', 'Done'],
              tab,
              (i) => setState(() => tab = i),
              expand: true,
              counts: {0: _mine.where((o) => inTab(o, 0)).length},
            ),
            Expanded(
              child: list.isEmpty
                  ? Center(
                      child: Text(
                        'No orders here',
                        style: ts(13, w: w7, color: BColors.s400),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        for (final o in list)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Box(
                              onTap: () =>
                                  _open(context, MerchantOrderDetailPage(o)),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '#${o.code}',
                                          style: ts(15, w: w8),
                                        ),
                                      ),
                                      mChip(o.status),
                                    ],
                                  ),
                                  Text(
                                    '${o.ageMin} min ago · ${o.lines.length} items',
                                    style: ts(11, color: BColors.s400),
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    o.lines
                                        .map((l) => '${l.item.name} ×${l.qty}')
                                        .join(', '),
                                    style: ts(12, color: BColors.s600),
                                  ),
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          peso(o.subtotal),
                                          style: ts(
                                            13,
                                            w: w9,
                                            color: BColors.green,
                                          ),
                                        ),
                                      ),
                                      fa(
                                        FA.chevronRight,
                                        size: 12,
                                        color: BColors.s300,
                                      ),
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
  State<MerchantOrderDetailPage> createState() =>
      _MerchantOrderDetailPageState();
}

class _MerchantOrderDetailPageState extends State<MerchantOrderDetailPage> {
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

  bool called = false;

  bool get pending => widget.o.status == OrderStatus.pending;

  @override
  void initState() {
    super.initState();
    posSelected.value = widget.o.code;
  }

  Widget _talkRow(Order o) {
    final open = chatOpenFor(o, ChatSide.merchant);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Expanded(
            child: GreenButton(
              merchantCanTalk && open ? 'Chat with customer' : 'View chat',
              icon: FA.solidCommentDots,
              height: 44,
              color: BColors.green,
              onTap: () => openChat(
                context,
                o,
                ChatSide.merchant,
                readOnly: !merchantCanTalk,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: merchantCanTalk
                ? GreenButton(
                    'Call customer',
                    icon: FA.phone,
                    height: 44,
                    color: open ? BColors.orange : BColors.s300,
                    onTap: () => startCall(context, o, ChatSide.merchant),
                  )
                : Container(
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: BColors.s100,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      'Calls: FOH phone',
                      style: ts(12, w: w7, color: BColors.s500),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _cancelAfterDeposit(Order o) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: Colors.white,
        title: Text('Cancel this order?', style: ts(16, w: w9)),
        content: Text(
          o.depositOk
              ? 'The customer paid a ${peso(o.deposit)} deposit to your account. Return it to them. The customer can file a ticket with Byahe365 support.'
              : 'The customer is told right away in the chat.',
          style: ts(13, color: BColors.s600, h: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: Text(
              'Keep order',
              style: ts(13, w: w7, color: BColors.s500),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(
              'Cancel order',
              style: ts(13, w: w8, color: const Color(0xFFDC2626)),
            ),
          ),
        ],
      ),
    );
    if (ok != true) return;
    chatHub.cancel(
      o,
      '${o.restaurant.name} cancelled the order.${o.depositOk ? ' Your deposit must be returned by the store. You can file a ticket with Byahe365 support.' : ''}',
    );
    merchantFeed.changed();
    if (mounted) setState(() {});
  }

  /// Customer's checkout choice + what the merchant must do next.
  Widget _missingBox(Order o) {
    final miss = o.missing;
    final all = miss.length == o.lines.length;
    final call = o.ifMissing == IfMissing.call;
    final text = miss.isEmpty
        ? (call
              ? 'If you mark an item not available, call the customer first.'
              : 'If you mark an item not available, it is removed and the customer is told.')
        : all
        ? 'No item is available. Decline the order. The customer is told right away.'
        : call
        ? (called
              ? 'You called the customer. Accept to remove ${miss.length} item(s), or decline.'
              : 'Call the customer before you accept. The number stays hidden.')
        : 'Accept removes ${miss.length} item(s). New total ${peso(o.subtotal)}. The customer gets a notice.';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7ED),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFED7AA)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              fa(
                call ? FA.phone : FA.solidSquareMinus,
                size: 13,
                color: BColors.orangeText,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'If an item is not available: ${o.ifMissing.label}',
                  style: ts(13, w: w8, color: const Color(0xFF9A3412)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(text, style: ts(12, color: const Color(0xFF9A3412), h: 1.45)),
          if (call && miss.isNotEmpty && !all) ...[
            const SizedBox(height: 10),
            GestureDetector(
              onTap: () {
                setState(() => called = true);
                if (merchantCanTalk) {
                  startCall(context, o, ChatSide.merchant, store: true);
                } else {
                  snack(context, 'Marked as called by FOH.');
                }
              },
              child: Container(
                height: 42,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: BColors.orange,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    fa(FA.phone, size: 13, color: Colors.white),
                    const SizedBox(width: 8),
                    Text(
                      !merchantCanTalk
                          ? (called
                                ? 'FOH called the customer ✓'
                                : 'FOH phone: mark when called')
                          : (called ? 'Call customer again' : 'Call customer'),
                      style: ts(14, w: w8, color: Colors.white),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _accept() {
    final o = widget.o;
    final n = o.missing.length;
    _set(OrderStatus.accepted);
    if (n > 0)
      snack(
        context,
        'Accepted without $n item(s). Customer notified. New total ${peso(o.subtotal)}.',
      );
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.o;
    final m = mStatus(o.status);
    final miss = o.missing;
    final allMissing = miss.length == o.lines.length;
    final mustCall =
        o.ifMissing == IfMissing.call && miss.isNotEmpty && !called;
    return mShell(
      context,
      active: 1,
      hideNav: true,
      child: Column(
        children: [
          PageHead(
            'Order #${o.code}',
            sub:
                '${o.placed.month}/${o.placed.day}/${o.placed.year}, ${TimeOfDay.fromDateTime(o.placed).format(context)}',
            trailing: Chip2(
              o.status == OrderStatus.pending
                  ? 'Waiting for Confirmation'
                  : m.$1,
              bg: m.$3,
              fg: m.$2,
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Box(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Order Items', style: ts(14, w: w8)),
                      if (pending)
                        Text(
                          'Tap "Mark not available" on an item you cannot make.',
                          style: ts(11, color: BColors.s500),
                        ),
                      const SizedBox(height: 10),
                      for (final l in o.lines)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${l.item.name} × ${l.qty}',
                                  style:
                                      ts(
                                        13,
                                        color: l.unavailable
                                            ? BColors.s400
                                            : BColors.s700,
                                      ).copyWith(
                                        decoration: l.unavailable
                                            ? TextDecoration.lineThrough
                                            : null,
                                      ),
                                ),
                              ),
                              if (pending) ...[
                                GestureDetector(
                                  onTap: () => setState(
                                    () => l.unavailable = !l.unavailable,
                                  ),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: l.unavailable
                                          ? const Color(0xFFFEF2F2)
                                          : Colors.white,
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: l.unavailable
                                            ? const Color(0xFFFCA5A5)
                                            : BColors.s200,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        fa(
                                          l.unavailable
                                              ? FA.solidCircleXmark
                                              : FA.ban,
                                          size: 10,
                                          color: l.unavailable
                                              ? const Color(0xFFDC2626)
                                              : BColors.s500,
                                        ),
                                        const SizedBox(width: 5),
                                        Text(
                                          l.unavailable
                                              ? 'Not available'
                                              : 'Mark not available',
                                          style: ts(
                                            11,
                                            w: w7,
                                            color: l.unavailable
                                                ? const Color(0xFFDC2626)
                                                : BColors.s600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                              ] else if (l.unavailable) ...[
                                Text(
                                  'Removed',
                                  style: ts(
                                    11,
                                    w: w7,
                                    color: const Color(0xFFDC2626),
                                  ),
                                ),
                                const SizedBox(width: 10),
                              ],
                              Text(
                                peso(l.qty * l.item.price),
                                style:
                                    ts(
                                      13,
                                      w: w8,
                                      color: l.unavailable
                                          ? BColors.s400
                                          : BColors.green,
                                    ).copyWith(
                                      decoration: l.unavailable
                                          ? TextDecoration.lineThrough
                                          : null,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      const Divider(height: 20, color: BColors.s100),
                      Row(
                        children: [
                          Expanded(
                            child: Text('Total', style: ts(14, w: w8)),
                          ),
                          Text(
                            peso(o.subtotal),
                            style: ts(14, w: w9, color: BColors.green),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (o.deposit > 0) ...[
                  DepositPanel(o),
                  const SizedBox(height: 12),
                ],
                if (o.active && !o.handedOff) _talkRow(o),
                if (pending && !o.isParcel) _missingBox(o),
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
                        Text(
                          'Rider Assigned: ${o.rider}',
                          style: ts(13, w: w7, color: BColors.purple),
                        ),
                      ],
                    ),
                  ),
                if (o.status == OrderStatus.ready)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0FDF4),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFBBF7D0)),
                    ),
                    child: Row(
                      children: [
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Color(0xFF16A34A),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Notifying Riders... Nearby riders are being notified automatically. This usually takes under a minute.',
                            style: ts(
                              12,
                              w: w6,
                              color: const Color(0xFF166534),
                              h: 1.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF7ED),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFFED7AA)),
                  ),
                  child: Row(
                    children: [
                      fa(FA.solidClock, size: 15, color: BColors.orange),
                      const SizedBox(width: 10),
                      Text.rich(
                        TextSpan(
                          text: 'Prep time: ',
                          children: [
                            TextSpan(
                              text: '15 min',
                              style: ts(
                                13,
                                w: w9,
                                color: const Color(0xFF9A3412),
                              ),
                            ),
                          ],
                        ),
                        style: ts(13, color: const Color(0xFF9A3412)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                if (o.status == OrderStatus.pending) ...[
                  if (!allMissing)
                    Opacity(
                      opacity: mustCall || o.needsDeposit ? 0.45 : 1,
                      child: GreenButton(
                        o.needsDeposit
                            ? 'Accept after the deposit is confirmed'
                            : (miss.isEmpty
                                  ? 'Accept Order'
                                  : 'Accept without ${miss.length} item(s) · ${peso(o.subtotal)}'),
                        icon: FA.solidCircleCheck,
                        color: BColors.green,
                        height: 52,
                        onTap: o.needsDeposit
                            ? () => snack(
                                context,
                                'Large order: confirm the deposit first.',
                              )
                            : (mustCall
                                  ? () => snack(
                                      context,
                                      'Call the customer first. They asked for a call.',
                                    )
                                  : _accept),
                      ),
                    ),
                  const SizedBox(height: 10),
                  GestureDetector(
                    onTap: () => _set(OrderStatus.cancelled),
                    child: Container(
                      height: 50,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: const Color(0xFFFECACA),
                          width: 1.5,
                        ),
                      ),
                      child: Text(
                        'Decline Order',
                        style: ts(14, w: w8, color: const Color(0xFFDC2626)),
                      ),
                    ),
                  ),
                ],
                if (o.status == OrderStatus.accepted)
                  GreenButton(
                    'Start Preparing',
                    icon: FA.fireBurner,
                    color: BColors.green,
                    height: 52,
                    onTap: () => _set(OrderStatus.preparing),
                  ),
                if (o.status == OrderStatus.preparing)
                  GreenButton(
                    'Mark as Ready',
                    icon: FA.box,
                    color: BColors.green,
                    height: 52,
                    onTap: () => _set(OrderStatus.ready),
                  ),
                if ([
                  OrderStatus.accepted,
                  OrderStatus.preparing,
                  OrderStatus.ready,
                ].contains(o.status)) ...[
                  const SizedBox(height: 10),
                  TextButton(
                    onPressed: () => _cancelAfterDeposit(o),
                    child: Text(
                      'Cancel order',
                      style: ts(13, w: w8, color: const Color(0xFFDC2626)),
                    ),
                  ),
                ],
                const SizedBox(height: 24),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Category order the merchant manages. Starts from the sample menu.
final merchantCats = <String>{for (final m in _rest.menu) m.category}.toList();

int _countIn(String c) => _rest.menu.where((m) => m.category == c).length;

Widget _smallBtn(
  String t,
  Color bg,
  Color fg,
  VoidCallback onTap, {
  FaIconData? icon,
}) => GestureDetector(
  onTap: onTap,
  child: Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          fa(icon, size: 11, color: fg),
          const SizedBox(width: 6),
        ],
        Text(
          t,
          style: ts(12, w: w8, color: fg),
        ),
      ],
    ),
  ),
);

Widget _iconBox(FaIconData icon, VoidCallback? onTap, {bool danger = false}) =>
    GestureDetector(
      onTap: onTap,
      child: Container(
        width: 32,
        height: 32,
        margin: const EdgeInsets.only(left: 6),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: BColors.s200),
          color: Colors.white,
        ),
        child: fa(
          icon,
          size: 12,
          color: onTap == null
              ? BColors.s300
              : (danger ? const Color(0xFFDC2626) : BColors.s600),
        ),
      ),
    );

/// Keeps forms about 640 px wide on desktop.
EdgeInsets _formPad(BuildContext context) {
  final w =
      MediaQuery.of(context).size.width -
      (MediaQuery.of(context).size.width >= 768 ? 256 : 0);
  final side = w > 672 ? (w - 640) / 2 : 16.0;
  return EdgeInsets.fromLTRB(side, 16, side, 16);
}

Widget _thumb(MenuItem m, {double size = 52}) => Container(
  width: size,
  height: size,
  clipBehavior: Clip.antiAlias,
  alignment: Alignment.center,
  decoration: BoxDecoration(
    color: BColors.s50,
    borderRadius: BorderRadius.circular(10),
    border: Border.all(color: BColors.s100),
  ),
  child: m.photo != null
      ? Image.memory(m.photo!, fit: BoxFit.cover, width: size, height: size)
      : fa(FA.utensils, size: 16, color: BColors.s300),
);

/// React MerchantMenuPage.
class MerchantMenuPage extends StatefulWidget {
  const MerchantMenuPage({super.key});
  @override
  State<MerchantMenuPage> createState() => _MerchantMenuPageState();
}

class _MerchantMenuPageState extends State<MerchantMenuPage> {
  int tab = 0;

  Future<void> _open(Widget page) async {
    await Navigator.of(context).push(instant(page));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final cats = merchantCats;
    if (tab >= cats.length) tab = 0;
    final items = cats.isEmpty
        ? <MenuItem>[]
        : _rest.menu.where((m) => m.category == cats[tab]).toList();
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
                Expanded(
                  child: Text('Menu', style: ts(18, w: w8)),
                ),
                _smallBtn(
                  'Categories',
                  BColors.s100,
                  BColors.s900,
                  () => _open(const MerchantCategoriesPage()),
                  icon: FA.layerGroup,
                ),
              ],
            ),
          ),
          if (cats.isNotEmpty)
            UnderTabs(cats, tab, (i) => setState(() => tab = i)),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        cats.isEmpty
                            ? 'No category yet'
                            : '${cats[tab]} (${items.length})',
                        style: ts(13, w: w8),
                      ),
                    ),
                    _smallBtn(
                      '+ Add Item',
                      BColors.green,
                      Colors.white,
                      () => cats.isEmpty
                          ? _open(const MerchantCategoriesPage())
                          : _open(MerchantItemPage(null, category: cats[tab])),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (items.isEmpty)
                  Box(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        fa(FA.bowlFood, size: 26, color: BColors.s300),
                        const SizedBox(height: 10),
                        Text(
                          'No items in this category yet.',
                          style: ts(13, color: BColors.s500),
                        ),
                      ],
                    ),
                  ),
                for (final m in items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Box(
                      child: Row(
                        children: [
                          _thumb(m),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(m.name, style: ts(14, w: w8)),
                                const SizedBox(height: 4),
                                Text(
                                  peso(m.price),
                                  style: ts(13, w: w8, color: BColors.green),
                                ),
                              ],
                            ),
                          ),
                          Toggle(
                            m.available,
                            (v) => setState(() => m.available = v),
                          ),
                          _iconBox(FA.pen, () => _open(MerchantItemPage(m))),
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
}

/// Add, rename, sort and delete menu categories.
class MerchantCategoriesPage extends StatefulWidget {
  const MerchantCategoriesPage({super.key});
  @override
  State<MerchantCategoriesPage> createState() => _MerchantCategoriesPageState();
}

class _MerchantCategoriesPageState extends State<MerchantCategoriesPage> {
  final name = TextEditingController();

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  void _add() {
    final n = name.text.trim();
    if (n.isEmpty) return snack(context, 'Type a category name.');
    if (merchantCats.any((c) => c.toLowerCase() == n.toLowerCase()))
      return snack(context, '"$n" is already a category.');
    setState(() => merchantCats.add(n));
    name.clear();
    snack(context, 'Category "$n" added.');
  }

  Future<void> _rename(int i) async {
    final old = merchantCats[i];
    final c = TextEditingController(text: old);
    final n = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: Colors.white,
        title: Text('Rename category', style: ts(16, w: w9)),
        content: SizedBox(
          width: 360,
          child: Field(hint: 'Category name', controller: c),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: Text(
              'Cancel',
              style: ts(13, w: w7, color: BColors.s500),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(d, c.text.trim()),
            child: Text(
              'Save',
              style: ts(13, w: w8, color: BColors.green),
            ),
          ),
        ],
      ),
    );
    if (n == null || n.isEmpty || n == old) return;
    setState(() {
      merchantCats[i] = n;
      for (final m in _rest.menu.where((m) => m.category == old)) {
        m.category = n;
      }
    });
  }

  void _delete(int i) {
    final c = merchantCats[i];
    final n = _countIn(c);
    if (n > 0)
      return snack(context, 'Move or delete the $n item(s) in "$c" first.');
    setState(() => merchantCats.removeAt(i));
  }

  @override
  Widget build(BuildContext context) => mShell(
    context,
    active: 2,
    hideNav: true,
    child: Column(
      children: [
        const PageHead(
          'Menu categories',
          sub: 'Customers see them in this order',
        ),
        Expanded(
          child: ListView(
            padding: _formPad(context),
            children: [
              Box(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Add category', style: ts(14, w: w8)),
                    const SizedBox(height: 4),
                    Text(
                      'Examples: Silog Meals, Merienda, Drinks, Pasalubong boxes',
                      style: ts(11, color: BColors.s500),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Field(hint: 'Category name', controller: name),
                        ),
                        const SizedBox(width: 10),
                        SizedBox(
                          width: 110,
                          child: GreenButton(
                            'Add',
                            color: BColors.green,
                            height: 48,
                            onTap: _add,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              for (var i = 0; i < merchantCats.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Box(
                    child: Row(
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: BColors.mint,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '${i + 1}',
                            style: ts(12, w: w8, color: BColors.greenDark),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(merchantCats[i], style: ts(14, w: w8)),
                              Text(
                                '${_countIn(merchantCats[i])} item(s)',
                                style: ts(11, color: BColors.s500),
                              ),
                            ],
                          ),
                        ),
                        _iconBox(
                          FA.arrowUp,
                          i == 0
                              ? null
                              : () => setState(
                                  () => merchantCats.insert(
                                    i - 1,
                                    merchantCats.removeAt(i),
                                  ),
                                ),
                        ),
                        _iconBox(
                          FA.arrowDown,
                          i == merchantCats.length - 1
                              ? null
                              : () => setState(
                                  () => merchantCats.insert(
                                    i + 1,
                                    merchantCats.removeAt(i),
                                  ),
                                ),
                        ),
                        _iconBox(FA.pen, () => _rename(i)),
                        _iconBox(
                          FA.solidTrashCan,
                          () => _delete(i),
                          danger: true,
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

/// Add or edit one menu item. Photo is uploaded and saved as WebP.
class MerchantItemPage extends StatefulWidget {
  final MenuItem? item;
  final String? category;
  const MerchantItemPage(this.item, {super.key, this.category});
  @override
  State<MerchantItemPage> createState() => _MerchantItemPageState();
}

class _MerchantItemPageState extends State<MerchantItemPage> {
  late final name = TextEditingController(text: widget.item?.name ?? '');
  late final desc = TextEditingController(text: widget.item?.desc ?? '');
  late final price = TextEditingController(
    text: widget.item == null ? '' : widget.item!.price.toStringAsFixed(0),
  );
  late String cat =
      widget.item?.category ??
      widget.category ??
      (merchantCats.isEmpty ? '' : merchantCats.first);
  late bool available = widget.item?.available ?? true;
  WebpPhoto? photo;

  @override
  void dispose() {
    name.dispose();
    desc.dispose();
    price.dispose();
    super.dispose();
  }

  void _save() {
    final n = name.text.trim();
    final p = double.tryParse(price.text.trim());
    if (n.isEmpty) return snack(context, 'Type the item name.');
    if (p == null || p <= 0)
      return snack(context, 'Type a price in pesos, for example 120.');
    if (cat.isEmpty) return snack(context, 'Pick a category.');
    final m = widget.item;
    if (m == null) {
      _rest.menu.add(
        MenuItem(
          n,
          desc.text.trim(),
          p,
          cat,
          available: available,
          photo: photo?.bytes,
        ),
      );
    } else {
      m
        ..name = n
        ..desc = desc.text.trim()
        ..price = p
        ..category = cat
        ..available = available;
      if (photo != null) m.photo = photo!.bytes;
    }
    Navigator.of(context).pop();
    snack(context, m == null ? '"$n" added to $cat.' : 'Saved "$n".');
  }

  void _delete() {
    _rest.menu.remove(widget.item);
    Navigator.of(context).pop();
    snack(context, 'Item deleted.');
  }

  @override
  Widget build(BuildContext context) {
    final edit = widget.item != null;
    return mShell(
      context,
      active: 2,
      hideNav: true,
      child: Column(
        children: [
          PageHead(
            edit ? 'Edit item' : 'Add item',
            sub: edit ? widget.item!.name : 'New menu item',
          ),
          Expanded(
            child: ListView(
              padding: _formPad(context),
              children: [
                Box(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      PhotoUploadBox(
                        label: 'Item photo',
                        use: PhotoUse.item,
                        photo: photo,
                        height: 180,
                        onPicked: (p) => setState(() => photo = p),
                      ),
                      if (photo == null && widget.item?.photo != null) ...[
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.memory(
                            widget.item!.photo!,
                            height: 120,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      Field(
                        label: 'Item name',
                        hint: 'e.g. Tapsilog',
                        controller: name,
                      ),
                      const SizedBox(height: 14),
                      Field(
                        label: 'Description',
                        hint: 'What is in it? Good for how many?',
                        controller: desc,
                        lines: 2,
                      ),
                      const SizedBox(height: 14),
                      Field(
                        label: 'Price (₱)',
                        hint: 'e.g. 120',
                        controller: price,
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'Category',
                        style: ts(12, w: w7, color: BColors.s700),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final c in merchantCats)
                            GestureDetector(
                              onTap: () => setState(() => cat = c),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: cat == c
                                      ? BColors.green
                                      : Colors.white,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: cat == c
                                        ? BColors.green
                                        : BColors.s200,
                                    width: 1.5,
                                  ),
                                ),
                                child: Text(
                                  c,
                                  style: ts(
                                    12,
                                    w: w7,
                                    color: cat == c
                                        ? Colors.white
                                        : BColors.s700,
                                  ),
                                ),
                              ),
                            ),
                          GestureDetector(
                            onTap: () async {
                              await Navigator.of(
                                context,
                              ).push(instant(const MerchantCategoriesPage()));
                              if (mounted) setState(() {});
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: BColors.s50,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: BColors.s300),
                              ),
                              child: Text(
                                '+ New category',
                                style: ts(12, w: w7, color: BColors.green),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Available now', style: ts(13, w: w7)),
                                Text(
                                  'Turn off when sold out for today',
                                  style: ts(11, color: BColors.s500),
                                ),
                              ],
                            ),
                          ),
                          Toggle(
                            available,
                            (v) => setState(() => available = v),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      GreenButton(
                        edit ? 'Save Changes' : 'Add Item',
                        color: BColors.green,
                        onTap: _save,
                      ),
                      if (edit) ...[
                        const SizedBox(height: 10),
                        TextButton(
                          onPressed: _delete,
                          child: Text(
                            'Delete item',
                            style: ts(
                              13,
                              w: w8,
                              color: const Color(0xFFDC2626),
                            ),
                          ),
                        ),
                      ],
                    ],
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
}

/// React MerchantRestaurantPage: Restaurant Profile form.
class MerchantRestaurantPage extends StatefulWidget {
  const MerchantRestaurantPage({super.key});
  @override
  State<MerchantRestaurantPage> createState() => _MerchantRestaurantPageState();
}

class _MerchantRestaurantPageState extends State<MerchantRestaurantPage> {
  WebpPhoto? cover, logo;

  Future<void> _time(DayHours d, bool from) async {
    final t = await showTimePicker(
      context: context,
      initialTime: from ? d.from : d.to,
    );
    if (t == null) return;
    setState(() => from ? d.from = t : d.to = t);
  }

  Widget _timeBtn(DayHours d, bool from) => GestureDetector(
    onTap: d.open ? () => _time(d, from) : null,
    child: Container(
      width: 96,
      padding: const EdgeInsets.symmetric(vertical: 8),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: d.open ? Colors.white : BColors.s50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: BColors.s200, width: 1.5),
      ),
      child: Text(
        (from ? d.from : d.to).format(context),
        style: ts(13, w: w7, color: d.open ? BColors.s900 : BColors.s400),
      ),
    ),
  );

  final _minC = TextEditingController(
    text: _rest.depositMin.toStringAsFixed(0),
  );
  final _valC = TextEditingController(
    text: _rest.depositValue.toStringAsFixed(0),
  );
  final _accC = TextEditingController(text: _rest.qrAccount);
  WebpPhoto? qr;

  @override
  void dispose() {
    _minC.dispose();
    _valC.dispose();
    _accC.dispose();
    super.dispose();
  }

  Widget _catsPicker() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'Store categories (up to 3)',
        style: ts(12, w: w7, color: BColors.s700),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final c in storeCategories)
            GestureDetector(
              onTap: () => setState(() {
                if (_rest.cats.contains(c)) {
                  if (_rest.cats.length > 1) _rest.cats.remove(c);
                } else if (_rest.cats.length < 3) {
                  _rest.cats.add(c);
                } else {
                  snack(context, 'Pick up to 3. Remove one first.');
                }
              }),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: _rest.cats.contains(c) ? BColors.green : Colors.white,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: _rest.cats.contains(c)
                        ? BColors.green
                        : BColors.s200,
                    width: 1.5,
                  ),
                ),
                child: Text(
                  c,
                  style: ts(
                    12,
                    w: w7,
                    color: _rest.cats.contains(c) ? Colors.white : BColors.s700,
                  ),
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 6),
      Text(
        'The list is managed by Byahe365 admin. Customers filter stores by these.',
        style: ts(11, color: BColors.s500),
      ),
    ],
  );

  Widget _depositSettings() {
    final r = _rest;
    final status = switch (r.qrStatus) {
      QrStatus.approved => (
        'Approved by Byahe365',
        BColors.okText,
        BColors.okBg,
      ),
      QrStatus.pending => (
        'Waiting for admin check',
        const Color(0xFF92400E),
        const Color(0xFFFEF3C7),
      ),
      QrStatus.rejected => (
        'Rejected · upload again',
        const Color(0xFFDC2626),
        const Color(0xFFFEF2F2),
      ),
      QrStatus.none => ('No QR yet', BColors.s600, BColors.s100),
    };
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: BColors.s50,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: BColors.s200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Large order deposit', style: ts(14, w: w8)),
                    Text(
                      'Ask a deposit before you cook a big cash order.',
                      style: ts(11, color: BColors.s500),
                    ),
                  ],
                ),
              ),
              Toggle(r.depositOn, (v) => setState(() => r.depositOn = v)),
            ],
          ),
          if (r.depositOn) ...[
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Field(
                    label: 'Large order from (₱ order total)',
                    hint: '1000',
                    controller: _minC,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Field(
                    label: r.depositPct ? 'Deposit (%)' : 'Deposit (₱)',
                    hint: r.depositPct ? '30' : '300',
                    controller: _valC,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                for (final pct in [true, false]) ...[
                  GestureDetector(
                    onTap: () => setState(() => r.depositPct = pct),
                    child: Chip2(
                      pct ? 'Percent of total' : 'Fixed amount',
                      bg: r.depositPct == pct ? BColors.green : Colors.white,
                      fg: r.depositPct == pct ? Colors.white : BColors.s700,
                      size: 12,
                      radius: 10,
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PhotoUploadBox(
                  label: 'Deposit QR',
                  use: PhotoUse.qr,
                  photo: qr,
                  asset: r.depositQr == null ? r.depositQrAsset : null,
                  height: 140,
                  width: 140,
                  onPicked: (p) => setState(() {
                    qr = p;
                    r.depositQr = p.bytes;
                    r.qrStatus = QrStatus.pending; // a new QR is checked again
                  }),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 20),
                      Field(
                        label: 'Account name shown under the QR',
                        hint: 'GCash · Juan D. · 0917 *** 1234',
                        controller: _accC,
                      ),
                      const SizedBox(height: 8),
                      Chip2(
                        status.$1,
                        bg: status.$3,
                        fg: status.$2,
                        size: 11,
                        radius: 8,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Customers see the QR only after Byahe365 checks it. The money goes straight to you, not through Byahe365.',
                        style: ts(11, color: BColors.s500, h: 1.4),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  void _saveDeposit() {
    _rest
      ..depositMin = double.tryParse(_minC.text.trim()) ?? _rest.depositMin
      ..depositValue = double.tryParse(_valC.text.trim()) ?? _rest.depositValue;
    if (_accC.text.trim() != _rest.qrAccount) {
      _rest.qrAccount = _accC.text.trim();
      if (_rest.qrStatus == QrStatus.approved)
        _rest.qrStatus = QrStatus.pending;
    }
  }

  Widget _hours() {
    final hs = _rest.hours;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Opening hours',
                style: ts(12, w: w7, color: BColors.s700),
              ),
            ),
            GestureDetector(
              onTap: () => setState(() {
                for (final d in hs.skip(1)) {
                  d
                    ..open = hs.first.open
                    ..from = hs.first.from
                    ..to = hs.first.to;
                }
              }),
              child: Text(
                'Copy Monday to all days',
                style: ts(12, w: w8, color: BColors.green),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        for (final d in hs)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                SizedBox(
                  width: 96,
                  child: Text(d.day, style: ts(13, w: w7)),
                ),
                Toggle(d.open, (v) => setState(() => d.open = v), w: 38, h: 22),
                const SizedBox(width: 10),
                if (d.open) ...[
                  _timeBtn(d, true),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text('to', style: ts(12, color: BColors.s500)),
                  ),
                  _timeBtn(d, false),
                ] else
                  Text(
                    'Closed',
                    style: ts(13, w: w7, color: BColors.s400),
                  ),
              ],
            ),
          ),
        Text(
          'Customers can order only inside these hours. The status switch above closes the store right away.',
          style: ts(11, color: BColors.s500, h: 1.4),
        ),
      ],
    );
  }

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
                  Expanded(
                    child: Text(
                      'Status',
                      style: ts(13, w: w7, color: BColors.s700),
                    ),
                  ),
                  Text(
                    _rest.open ? 'Active' : 'Closed',
                    style: ts(
                      13,
                      w: w8,
                      color: _rest.open
                          ? const Color(0xFF16A34A)
                          : BColors.s400,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Toggle(_rest.open, (v) => setState(() => _rest.open = v)),
                ],
              ),
              const SizedBox(height: 16),
              PhotoUploadBox(
                label: 'Cover banner',
                use: PhotoUse.banner,
                photo: cover,
                asset: _rest.photo,
                height: 150,
                onPicked: (p) => setState(() {
                  cover = p;
                  _rest.cover = p.bytes;
                }),
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PhotoUploadBox(
                    label: 'Logo',
                    use: PhotoUse.logo,
                    photo: logo,
                    height: 110,
                    width: 110,
                    onPicked: (p) => setState(() {
                      logo = p;
                      _rest.logo = p.bytes;
                    }),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 24),
                      child: Text(
                        'Upload from your phone or computer. Pictures are made smaller and saved as WebP, so the app loads fast. Links are not accepted.',
                        style: ts(11, color: BColors.s500, h: 1.45),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Field(
                label: 'Name',
                hint: 'Restaurant name',
                initial: _rest.name,
              ),
              const SizedBox(height: 14),
              const Field(
                label: 'Description',
                hint: 'Short description',
                initial: 'Home-style Filipino meals in Calapan.',
                lines: 3,
              ),
              const SizedBox(height: 14),
              _catsPicker(),
              const SizedBox(height: 18),
              _hours(),
              const SizedBox(height: 18),
              _depositSettings(),
              const SizedBox(height: 20),
              GreenButton(
                'Save Changes',
                color: BColors.green,
                onTap: () {
                  setState(_saveDeposit);
                  snack(context, 'Saved successfully!');
                },
              ),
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
          gradient: const LinearGradient(
            colors: [BColors.green, Color(0xFF036A5C)],
          ),
          border: null,
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              const Initials('NR', size: 60, color: BColors.orange),
              const SizedBox(width: 16),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Nena Ramos',
                    style: ts(18, w: w9, color: Colors.white),
                  ),
                  Text(
                    'BYAHE-M1003 · Merchant owner',
                    style: ts(12, color: const Color(0xBFFFFFFF)),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Box(
          child: Row(
            children: [
              IconTile(
                FA.cashRegister,
                color: BColors.green,
                size: 40,
                iconSize: 16,
                radius: 12,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'This device: ${merchantMode.value?.label ?? '-'}',
                      style: ts(14, w: w8),
                    ),
                    Text(
                      'One account. Each mode runs on one device at a time.',
                      style: ts(11, color: BColors.s500),
                    ),
                  ],
                ),
              ),
              GestureDetector(
                onTap: () => setMerchantMode(null),
                child: Text(
                  'Change mode',
                  style: ts(12, w: w8, color: BColors.green),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Box(
          onTap: merchantLogout,
          child: Row(
            children: [
              IconTile(
                FA.arrowRightFromBracket,
                color: const Color(0xFFDC2626),
                size: 40,
                iconSize: 16,
                radius: 12,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Log out',
                  style: ts(14, w: w8, color: const Color(0xFFDC2626)),
                ),
              ),
              fa(FA.chevronRight, size: 12, color: BColors.s300),
            ],
          ),
        ),
        const SizedBox(height: 12),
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
                  Expanded(
                    child: Text(
                      'Loud sound for new orders (repeats until opened)',
                      style: ts(13, w: w6),
                    ),
                  ),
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
