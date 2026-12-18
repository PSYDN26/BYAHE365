part of 'merchant.dart';

// One merchant account. After login, each device picks a mode:
// - POS (tablet / computer): split screen. Left = order monitor, always on. Right = work area.
// - FOH (phone): chat, calls and deposit checks only.
// - Phone only: a merchant with one phone does everything; new orders show in a quiet strip.

/// True when the merchant page should look like a phone (FOH and Phone only) on a wide screen.
final merchantFramed = ValueNotifier<bool>(false);

final posPaneKey = GlobalKey<NavigatorState>();
final posSelected = ValueNotifier<Order?>(null);

void _useMode(BuildContext context, MerchantMode m) {
  merchantMode.value = m;
  merchantFramed.value = m != MerchantMode.pos;
  final Widget home = switch (m) {
    MerchantMode.pos => const PosShell(),
    MerchantMode.foh => const FohHome(),
    MerchantMode.phone => const MerchantDashboard(),
  };
  merchantNavKey.currentState?.pushAndRemoveUntil(instant(home), (r) => false);
}

/// Log out of the merchant account on this device. Any staff can do it.
Future<void> merchantLogout(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text('Log out?', style: ts(17, w: w8)),
      content: Text('This device leaves ${merchantMode.value.label}. Other devices stay signed in.', style: ts(13, color: BColors.s600)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text('Cancel', style: ts(13, w: w7, color: BColors.s600))),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFFDC2626)),
          onPressed: () => Navigator.pop(c, true),
          child: Text('Log out', style: ts(13, w: w8, color: Colors.white)),
        ),
      ],
    ),
  );
  if (ok != true) return;
  merchantFramed.value = false;
  merchantNavKey.currentState?.pushAndRemoveUntil(instant(const MerchantSignedOutPage()), (r) => false);
}

/// Switch mode / Log out menu for headers (FOH and phone).
class AccountMenu extends StatelessWidget {
  final Color color;
  const AccountMenu({super.key, this.color = BColors.s600});
  @override
  Widget build(BuildContext context) => PopupMenuButton<int>(
    tooltip: 'Account',
    icon: fa(FA.ellipsisVertical, size: 16, color: color),
    onSelected: (v) => v == 0 ? switchMerchantMode(context) : merchantLogout(context),
    itemBuilder: (_) => [
      PopupMenuItem(
        value: 0,
        child: Row(children: [fa(FA.rightLeft, size: 13, color: BColors.s600), const SizedBox(width: 10), Text('Switch mode', style: ts(13, w: w7))]),
      ),
      PopupMenuItem(
        value: 1,
        child: Row(
          children: [
            fa(FA.rightFromBracket, size: 13, color: const Color(0xFFDC2626)),
            const SizedBox(width: 10),
            Text('Log out', style: ts(13, w: w7, color: const Color(0xFFDC2626))),
          ],
        ),
      ),
    ],
  );
}

class MerchantSignedOutPage extends StatelessWidget {
  const MerchantSignedOutPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: BColors.s50,
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Wordmark(logo: 40, text: 20),
              const SizedBox(height: 24),
              Text('You are logged out', style: ts(20, w: w9)),
              const SizedBox(height: 6),
              Text('Byahe365 Merchant · ${_rest.name}', textAlign: TextAlign.center, style: ts(13, color: BColors.s500)),
              const SizedBox(height: 22),
              GreenButton(
                'Sign in again',
                color: BColors.green,
                onTap: () => Navigator.of(context).pushAndRemoveUntil(instant(const MerchantModePage()), (r) => false),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

void switchMerchantMode(BuildContext context) {
  merchantFramed.value = false;
  merchantNavKey.currentState?.pushAndRemoveUntil(instant(const MerchantModePage()), (r) => false);
}

/// After login: pick the mode for this device.
class MerchantModePage extends StatelessWidget {
  const MerchantModePage({super.key});

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width > 760;
    final cards = [
      (
        MerchantMode.pos,
        FA.cashRegister,
        'POS mode',
        'Tablet or computer at the counter',
        'Split screen. Small menu on the left, work area in the middle, live orders always on the right. New orders blink until accepted. No pop-ups.',
      ),
      (
        MerchantMode.foh,
        FA.headset,
        'FOH mode',
        'Phone of the front-of-house staff',
        'Chat with customers, make and receive calls, confirm deposits and "call me first" orders. Only FOH makes calls.',
      ),
      (
        MerchantMode.phone,
        FA.mobileScreenButton,
        'Phone only',
        'For stores with one phone',
        'Everything on one phone. New orders do not pop up: a blinking strip on top tells you. They blink until you accept them.',
      ),
    ];
    return Scaffold(
      backgroundColor: BColors.s50,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 980),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                const Wordmark(logo: 34, text: 18),
                const SizedBox(height: 24),
                Text('Choose a mode for this device', style: ts(24, w: w9)),
                const SizedBox(height: 6),
                Text('Signed in as Nena Ramos · ${_rest.name}. One account; each device uses one mode.', style: ts(13, color: BColors.s500)),
                const SizedBox(height: 22),
                Wrap(
                  spacing: 14,
                  runSpacing: 14,
                  children: [
                    for (final c in cards)
                      SizedBox(
                        width: wide ? 300 : double.infinity,
                        child: Box(
                          radius: 18,
                          padding: const EdgeInsets.all(20),
                          onTap: () => _useMode(context, c.$1),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              IconTile(c.$2, color: c.$1 == MerchantMode.foh ? BColors.orangeText : BColors.green, size: 48, iconSize: 20, radius: 14),
                              const SizedBox(height: 14),
                              Text(c.$3, style: ts(17, w: w9)),
                              const SizedBox(height: 2),
                              Text(c.$4, style: ts(12, w: w7, color: BColors.green)),
                              const SizedBox(height: 10),
                              Text(c.$5, style: ts(12.5, color: BColors.s600, h: 1.45)),
                              const SizedBox(height: 14),
                              Row(
                                children: [
                                  Text('Use on this device', style: ts(13, w: w8, color: BColors.green)),
                                  const SizedBox(width: 6),
                                  fa(FA.arrowRight, size: 11, color: BColors.green),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                Text('A mode runs on one device at a time. Opening it on a new device signs the old one out of that mode.', style: ts(12, color: BColors.s400)),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => merchantLogout(context),
                    icon: fa(FA.rightFromBracket, size: 13, color: const Color(0xFFDC2626)),
                    label: Text('Log out', style: ts(13, w: w8, color: const Color(0xFFDC2626))),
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

/// Soft blinking background for new orders no one has accepted yet.
class Blink extends StatefulWidget {
  final bool on;
  final Widget Function(Color bg, Color line) builder;
  const Blink({super.key, required this.on, required this.builder});
  @override
  State<Blink> createState() => _BlinkState();
}

class _BlinkState extends State<Blink> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 650));

  @override
  void initState() {
    super.initState();
    if (widget.on) _c.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(Blink old) {
    super.didUpdateWidget(old);
    if (widget.on && !_c.isAnimating) _c.repeat(reverse: true);
    if (!widget.on) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (context, _) => widget.on
        ? widget.builder(Color.lerp(const Color(0xFFFFEDD5), const Color(0xFFFDBA74), _c.value)!, BColors.orange)
        : widget.builder(Colors.white, BColors.s200),
  );
}

/// Phone only: a quiet strip on top instead of a pop-up.
class NewOrderStrip extends StatelessWidget {
  final int count;
  final VoidCallback onTap;
  const NewOrderStrip(this.count, {super.key, required this.onTap});
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Blink(
      on: true,
      builder: (bg, line) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        decoration: BoxDecoration(color: bg, border: Border(bottom: BorderSide(color: line))),
        child: Row(
          children: [
            fa(FA.bellConcierge, size: 13, color: BColors.orangeText),
            const SizedBox(width: 8),
            Expanded(child: Text('$count new order${count == 1 ? '' : 's'} · tap to view', style: ts(13, w: w8, color: const Color(0xFF9A3412)))),
            fa(FA.chevronRight, size: 11, color: BColors.orangeText),
          ],
        ),
      ),
    ),
  );
}

// ---------------------------------------------------------------- POS mode

class PosShell extends StatelessWidget {
  const PosShell({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: BColors.s50,
    // Collapsed sidebar | work area (explore) | live orders (always on).
    body: Row(
      children: [
        const PosRail(),
        Expanded(
          child: Navigator(
            key: posPaneKey,
            onGenerateRoute: (_) => instant(const MerchantDashboard()),
          ),
        ),
        Container(width: 1, color: BColors.s200),
        const SizedBox(width: 340, child: PosMonitor()),
      ],
    ),
  );
}

/// Which page the POS work area shows (for the rail highlight).
final posTab = ValueNotifier<int>(0);

void posGo(int i) {
  posSelected.value = null;
  posTab.value = i;
  posPaneKey.currentState?.pushAndRemoveUntil(instant(merchantNav[i].page()), (r) => false);
}

/// POS: collapsed sidebar with icons only. Switch mode and Log out stay at the bottom.
class PosRail extends StatelessWidget {
  const PosRail({super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: 72,
    color: BColors.s900,
    child: SafeArea(
      child: ValueListenableBuilder<int>(
        valueListenable: posTab,
        builder: (context, tab, _) => Column(
          children: [
            const SizedBox(height: 14),
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: BColors.green, borderRadius: BorderRadius.circular(12)),
              child: Text('B', style: ts(18, w: w9, color: Colors.white)),
            ),
            const SizedBox(height: 6),
            Text('POS', style: ts(10, w: w8, color: const Color(0x99FFFFFF), ls: 0.6)),
            const SizedBox(height: 18),
            for (final i in const [0, 1, 2, 3, 4])
              _item(merchantNav[i].icon, merchantNav[i].label, tab == i, () => posGo(i)),
            const Spacer(),
            _item(FA.rightLeft, 'Switch mode', false, () => switchMerchantMode(context)),
            _item(FA.rightFromBracket, 'Log out', false, () => merchantLogout(context)),
            const SizedBox(height: 14),
          ],
        ),
      ),
    ),
  );

  Widget _item(FaIconData icon, String label, bool on, VoidCallback onTap) => Tooltip(
    message: label,
    preferBelow: false,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Material(
        color: on ? BColors.green : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: SizedBox(
            width: 52,
            height: 52,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                fa(icon, size: 16, color: on ? Colors.white : const Color(0xB3FFFFFF)),
                const SizedBox(height: 4),
                Text(
                  const {'Switch mode': 'Switch', 'Dashboard': 'Home'}[label] ?? label,
                  maxLines: 1,
                  overflow: TextOverflow.clip,
                  style: ts(9, w: w7, color: on ? Colors.white : const Color(0x99FFFFFF)),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

void posOpen(Order o) {
  posSelected.value = o;
  posTab.value = 1;
  posPaneKey.currentState?.pushAndRemoveUntil(instant(MerchantOrderDetailPage(o)), (r) => r.isFirst);
}

/// Right side of POS: every order of the day (live orders). It never changes when the work area changes.
class PosMonitor extends StatelessWidget {
  const PosMonitor({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([merchantFeed, chatHub, posSelected]),
    builder: (context, _) {
      final all = _mine;
      List<Order> by(List<OrderStatus> s) => all.where((o) => s.contains(o.status)).toList();
      final sections = [
        ('New', by([OrderStatus.pending])),
        ('Preparing', by([OrderStatus.accepted, OrderStatus.preparing])),
        ('Ready · rider', by([OrderStatus.ready, OrderStatus.assigned])),
        ('Done', by([OrderStatus.pickedUp, OrderStatus.delivered, OrderStatus.cancelled])),
      ];
      final unseen = unseenOrders.length;
      return Container(
        color: Colors.white,
        child: Column(
          children: [
            Container(
              color: BColors.s900,
              padding: const EdgeInsets.fromLTRB(16, 16, 12, 14),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(width: 8, height: 8, decoration: const BoxDecoration(color: Color(0xFF22C55E), shape: BoxShape.circle)),
                            const SizedBox(width: 6),
                            Text('ORDER MONITOR', style: ts(11, w: w8, color: const Color(0xB3FFFFFF), ls: 0.8)),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(_rest.name, style: ts(15, w: w8, color: Colors.white)),
                      ],
                    ),
                  ),
                  if (unseen > 0) Chip2('$unseen NEW', bg: BColors.orange, fg: Colors.white, size: 11, radius: 6),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(10, 10, 10, 20),
                children: [
                  for (final (title, list) in sections) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(6, 10, 6, 6),
                      child: Text('${title.toUpperCase()} · ${list.length}', style: ts(11, w: w8, color: BColors.s400, ls: 0.6)),
                    ),
                    if (list.isEmpty)
                      Padding(padding: const EdgeInsets.fromLTRB(6, 0, 6, 6), child: Text('None', style: ts(12, color: BColors.s300))),
                    for (final o in list) _tile(o),
                  ],
                ],
              ),
            ),
          ],
        ),
      );
    },
  );

  Widget _tile(Order o) {
    final sel = posSelected.value == o;
    final blink = o.status == OrderStatus.pending && !o.merchantSeen;
    final m = mStatus(o.status);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: GestureDetector(
        onTap: () => posOpen(o),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Blink(
            on: blink,
            builder: (bg, line) => Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: blink ? bg : (sel ? BColors.mint : Colors.white),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: blink ? line : (sel ? BColors.green : BColors.s200), width: sel || blink ? 1.5 : 1),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text('#${o.code}', style: ts(14, w: w9))),
                      if (blink) const Chip2('NEW', bg: BColors.orangeDeep, fg: Colors.white, size: 9, radius: 5) else Chip2(m.$1, bg: m.$3, fg: m.$2, size: 9, radius: 5),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text('${o.customer} · ${o.ageMin} min ago', style: ts(11, color: BColors.s500)),
                  const SizedBox(height: 4),
                  Text(o.itemsText, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12, color: BColors.s700)),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Text(peso(o.subtotal), style: ts(13, w: w9, color: BColors.green)),
                      const Spacer(),
                      if (o.deposit > 0) _depositChip(o),
                      if (o.ifUnavailable == IfUnavailable.call && o.status == OrderStatus.pending) ...[
                        const SizedBox(width: 4),
                        const Chip2('CALL ME', bg: Color(0xFFEFF6FF), fg: BColors.blue, size: 9, radius: 5),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Widget _depositChip(Order o) => switch (o.depositState) {
  DepositState.waiting => const Chip2('DEPOSIT: WAITING', bg: Color(0xFFFFF7ED), fg: BColors.orangeText, size: 9, radius: 5),
  DepositState.proofSent => const Chip2('DEPOSIT: CHECK PROOF', bg: Color(0xFFFEF3C7), fg: Color(0xFF92400E), size: 9, radius: 5),
  DepositState.confirmed => const Chip2('DEPOSIT PAID', bg: Color(0xFFDCFCE7), fg: Color(0xFF166534), size: 9, radius: 5),
  DepositState.expired => const Chip2('NO DEPOSIT', bg: BColors.s100, fg: BColors.s600, size: 9, radius: 5),
  DepositState.none => const SizedBox(),
};

/// POS work area: the page itself. Navigation is in the collapsed sidebar.
class PosPane extends StatelessWidget {
  final int active;
  final Widget child;
  const PosPane({super.key, required this.active, required this.child});

  @override
  Widget build(BuildContext context) {
    if (posTab.value != active) WidgetsBinding.instance.addPostFrameCallback((_) => posTab.value = active);
    return Scaffold(backgroundColor: BColors.s50, body: child);
  }
}

// ---------------------------------------------------------------- FOH mode

/// FOH phone: conversations, calls and deposit checks. Nothing else.
class FohHome extends StatefulWidget {
  const FohHome({super.key});
  @override
  State<FohHome> createState() => _FohHomeState();
}

class _FohHomeState extends State<FohHome> {
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: BColors.s50,
    body: SafeArea(
      child: ListenableBuilder(
        listenable: Listenable.merge([merchantFeed, chatHub]),
        builder: (context, _) {
          final mine = _mine.where((o) => !o.isParcel).toList();
          final proofs = mine.where((o) => o.depositState == DepositState.proofSent && o.status != OrderStatus.cancelled).toList();
          final waiting = mine.where((o) => o.depositState == DepositState.waiting && o.status != OrderStatus.cancelled).toList();
          final calls = mine.where((o) => o.status == OrderStatus.pending && o.ifUnavailable == IfUnavailable.call && o.removed.isNotEmpty).toList();
          final open = mine.where((o) => chatHub.gate(o, ChatSide.merchant) == ChatGate.open).toList();
          final handed = mine.where((o) => chatHub.gate(o, ChatSide.merchant) == ChatGate.readOnly).toList();
          return Column(
            children: [
              Container(
                color: BColors.s900,
                padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
                child: Row(
                  children: [
                    IconTile(FA.headset, color: BColors.orange, size: 38, iconSize: 15, radius: 10, bg: const Color(0x26FF7A1A)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('FOH · ${_rest.name}', style: ts(15, w: w8, color: Colors.white)),
                          Text('Chat, calls and deposit checks', style: ts(11, color: const Color(0x99FFFFFF))),
                        ],
                      ),
                    ),
                    AccountMenu(color: const Color(0xCCFFFFFF)),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(14),
                  children: [
                    _head('Needs you', proofs.length + calls.length),
                    if (proofs.isEmpty && calls.isEmpty) _empty('Nothing to confirm right now.'),
                    for (final o in proofs) _proofCard(o),
                    for (final o in calls) _callCard(o),
                    if (waiting.isNotEmpty) ...[
                      _head('Waiting for deposit', waiting.length),
                      for (final o in waiting) _waitingCard(o),
                    ],
                    _head('Chats', open.length),
                    if (open.isEmpty) _empty('No open chats.'),
                    for (final o in open) _chatCard(o),
                    if (handed.isNotEmpty) ...[
                      _head('Handed off to rider (read only)', handed.length),
                      for (final o in handed) _chatCard(o),
                    ],
                  ],
                ),
              ),
            ],
          );
        },
      ),
    ),
  );

  Widget _head(String t, int n) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
    child: Text('${t.toUpperCase()} · $n', style: ts(11, w: w8, color: BColors.s400, ls: 0.6)),
  );

  Widget _empty(String t) => Padding(padding: const EdgeInsets.fromLTRB(4, 0, 4, 6), child: Text(t, style: ts(13, color: BColors.s400)));

  Widget _top(Order o, String what) => Row(
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('#${o.code} · ${o.customer}', style: ts(14, w: w8)),
            Text(what, style: ts(12, color: BColors.s500)),
          ],
        ),
      ),
      IconButton(
        tooltip: 'Open chat',
        onPressed: () => Navigator.of(context).push(instant(ChatPage(o, ChatSide.merchant))),
        icon: fa(FA.solidComments, size: 16, color: BColors.green),
      ),
    ],
  );

  Widget _proofCard(Order o) {
    final proof = chatHub.thread(o).msgs.lastWhere((m) => m.kind == MsgKind.proof);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Box(
        color: const Color(0xFFFFFBEB),
        border: const Color(0xFFFDE68A),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _top(o, 'Check deposit ${peso(o.deposit)} in ${settingsOf(o.restaurant).channel.label}'),
            const SizedBox(height: 8),
            const ReceiptThumb(),
            if ((proof.ref ?? '').isNotEmpty) ...[const SizedBox(height: 6), Text('Ref. no. ${proof.ref}', style: ts(12, w: w7))],
            const SizedBox(height: 10),
            DepositVerifyButtons(o),
          ],
        ),
      ),
    );
  }

  Widget _callCard(Order o) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Box(
      color: const Color(0xFFEFF6FF),
      border: const Color(0xFFBFDBFE),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _top(o, 'Out of: ${o.removed.map((l) => l.item.name).join(', ')}. Customer asked for a call.'),
          const SizedBox(height: 10),
          GreenButton(
            'Call ${o.customer}',
            icon: FA.phone,
            color: BColors.green,
            height: 44,
            onTap: () => Navigator.of(context).push(
              instant(CallPage(o, ChatSide.merchant, o.customer, 'Customer · from ${o.restaurant.name}', gate: () => o.status == OrderStatus.pending)),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _waitingCard(Order o) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Box(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _top(o, 'Deposit ${peso(o.deposit)} · auto-cancels in ${mmss(chatHub.depositTimeLeft(o))} (demo)'),
          const SizedBox(height: 4),
          TextButton(
            onPressed: () => chatHub.merchantCancel(o, 'no deposit received'),
            child: Text('Cancel order: no deposit', style: ts(12, w: w8, color: const Color(0xFFDC2626))),
          ),
        ],
      ),
    ),
  );

  Widget _chatCard(Order o) {
    final v = chatHub.visible(o, ChatSide.merchant).where((m) => m.side != ChatSide.system).toList();
    final last = v.isEmpty ? 'No messages yet' : v.last.text;
    final unread = chatHub.unread(o, ChatSide.merchant);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Box(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Initials(o.customer.substring(0, 1), size: 36),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${o.customer} · #${o.code}', style: ts(14, w: w8)),
                      Text(last, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12, color: BColors.s500)),
                    ],
                  ),
                ),
                if (unread > 0) Chip2('$unread', bg: BColors.orange, fg: Colors.white, size: 10),
              ],
            ),
            const SizedBox(height: 10),
            ChatCallBar(o, ChatSide.merchant),
          ],
        ),
      ),
    );
  }
}
