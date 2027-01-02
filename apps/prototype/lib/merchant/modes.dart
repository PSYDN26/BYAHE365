part of 'merchant.dart';

/// D30: one merchant account, three ways to use a device. Each mode runs on one device at a time.
enum MerchantMode { pos, foh, solo }

extension MerchantModeX on MerchantMode {
  String get label => switch (this) {
    MerchantMode.pos => 'POS mode',
    MerchantMode.foh => 'FOH mode',
    MerchantMode.solo => 'One-phone mode',
  };
}

final merchantMode = ValueNotifier<MerchantMode?>(
  switch (Uri.base.queryParameters['mode']) {
    'pos' => MerchantMode.pos,
    'foh' => MerchantMode.foh,
    'solo' => MerchantMode.solo,
    _ => null,
  },
);

/// FOH and one-phone modes are phone screens.
bool get merchantPhone =>
    merchantMode.value == MerchantMode.foh ||
    merchantMode.value == MerchantMode.solo;
bool get posMode => merchantMode.value == MerchantMode.pos;

/// Only FOH makes and gets calls (one-phone mode is FOH too). POS reads chats and confirms deposits.
bool get merchantCanTalk => merchantMode.value != MerchantMode.pos;

final fohNav = <NavDef>[
  NavDef(FA.moneyBillWave, 'Deposits', () => const FohDepositsPage()),
  NavDef(FA.solidComments, 'Chats', () => const FohChatsPage(), center: true),
  NavDef(FA.solidUser, 'Profile', () => const MerchantProfilePage()),
];

final soloNav = <NavDef>[
  NavDef(FA.bagShopping, 'Orders', () => const MerchantOrdersPage()),
  NavDef(FA.solidComments, 'Chats', () => const FohChatsPage()),
  NavDef(
    FA.gaugeHigh,
    'Dashboard',
    () => const MerchantDashboard(),
    center: true,
  ),
  NavDef(FA.utensils, 'Menu', () => const MerchantMenuPage()),
  NavDef(FA.solidUser, 'Profile', () => const MerchantProfilePage()),
];

List<NavDef> get navNow => switch (merchantMode.value) {
  MerchantMode.foh => fohNav,
  MerchantMode.solo => soloNav,
  _ => merchantNav,
};

void setMerchantMode(MerchantMode? m) {
  merchantMode.value = m;
  // The app frame changes (phone or full screen), so start again from home.
  Future.microtask(
    () => merchantNavKey.currentState?.pushAndRemoveUntil(
      instant(const MerchantHome()),
      (r) => false,
    ),
  );
}

/// Log out: the device leaves its mode, so another device can take it.
void merchantLogout() {
  merchantSignedOut = true;
  setMerchantMode(null);
}

bool merchantSignedOut = false;

class MerchantSignedOutPage extends StatelessWidget {
  const MerchantSignedOutPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: BColors.s50,
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Wordmark(logo: 40, text: 22),
              const SizedBox(height: 20),
              Text('You are logged out', style: ts(20, w: w9)),
              const SizedBox(height: 6),
              Text(
                'This device no longer holds a merchant mode.',
                textAlign: TextAlign.center,
                style: ts(13, color: BColors.s500),
              ),
              const SizedBox(height: 20),
              GreenButton(
                'Sign in again',
                color: BColors.green,
                onTap: () {
                  merchantSignedOut = false;
                  merchantNavKey.currentState?.pushAndRemoveUntil(
                    instant(const MerchantHome()),
                    (r) => false,
                  );
                },
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Order the POS is working on (highlighted in the left list).
final posSelected = ValueNotifier<String?>(null);

/// Shared blink for orders that nobody accepted yet.
final _blink = ValueNotifier(false);
Timer? _blinkTimer;
void _startBlink() => _blinkTimer ??= Timer.periodic(
  const Duration(milliseconds: 650),
  (_) => _blink.value = !_blink.value,
);

List<Order> get _pending =>
    _mine.where((o) => o.status == OrderStatus.pending).toList();
List<Order> get _proofs =>
    _mine.where((o) => o.proofWaiting && o.active).toList();

class MerchantHome extends StatelessWidget {
  const MerchantHome({super.key});
  @override
  Widget build(BuildContext context) => switch (merchantMode.value) {
    null when merchantSignedOut => const MerchantSignedOutPage(),
    null => const MerchantModePage(),
    MerchantMode.foh => const FohChatsPage(),
    _ => const MerchantDashboard(),
  };
}

/// After login: pick how this device is used.
class MerchantModePage extends StatelessWidget {
  const MerchantModePage({super.key});

  Widget _card(
    BuildContext context,
    MerchantMode m,
    FaIconData icon,
    String device,
    String body,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Box(
      onTap: () => setMerchantMode(m),
      padding: const EdgeInsets.all(18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconTile(
            icon,
            color: BColors.green,
            size: 48,
            iconSize: 20,
            radius: 14,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(m.label, style: ts(16, w: w9)),
                    const SizedBox(width: 8),
                    Chip2(
                      device,
                      bg: BColors.mint,
                      fg: BColors.greenDark,
                      size: 10,
                      radius: 6,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(body, style: ts(12, color: BColors.s600, h: 1.45)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          fa(FA.chevronRight, size: 13, color: BColors.s300),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: BColors.s50,
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(20),
          children: [
            const Center(child: Wordmark(logo: 40, text: 22)),
            const SizedBox(height: 18),
            Text(
              'Welcome, Nena',
              textAlign: TextAlign.center,
              style: ts(20, w: w9),
            ),
            Text(
              '${_rest.name} · BYAHE-M1003',
              textAlign: TextAlign.center,
              style: ts(12, color: BColors.s500),
            ),
            const SizedBox(height: 18),
            Text('How will you use this device?', style: ts(14, w: w8)),
            const SizedBox(height: 10),
            _card(
              context,
              MerchantMode.pos,
              FA.cashRegister,
              'Tablet · Computer',
              'Work on the left. Live order list always on the right. No pop-ups. Accept orders, mark items not available, confirm deposits.',
            ),
            _card(
              context,
              MerchantMode.foh,
              FA.mobileScreenButton,
              'Phone',
              'Front of house: chat and calls with customers, confirm deposits and "call me" items.',
            ),
            _card(
              context,
              MerchantMode.solo,
              FA.mobileScreen,
              'Only one phone',
              'For stores with one phone: orders, chats and calls together. New orders show in a bar on top, not a pop-up.',
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                fa(FA.circleInfo, size: 12, color: BColors.s400),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'One account. Each mode can be open on one device at a time. Change mode or log out from the side menu or Profile.',
                    style: ts(11, color: BColors.s500),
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

/// Wraps the merchant navigator. POS on a wide screen: order list on the left, never covered.
/// Phones: a slim bar on top that blinks for new orders and deposit proofs (no pop-up).
class MerchantFrame extends StatelessWidget {
  final Widget child;
  const MerchantFrame({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    _startBlink();
    return ListenableBuilder(
      listenable: Listenable.merge([
        merchantFeed,
        chatHub,
        _blink,
        posSelected,
      ]),
      builder: (context, _) {
        final m = merchantMode.value;
        if (m == null) return child;
        final wide = MediaQuery.of(context).size.width >= 900;
        if (m == MerchantMode.pos && wide) {
          // Sherwin, Dec 19: collapsed side menu | explorer (left) | live orders (right).
          return Row(
            children: [
              Expanded(child: child),
              Container(width: 1, color: BColors.s200),
              const SizedBox(width: 340, child: OrderMonitor()),
            ],
          );
        }
        final bar = _NewOrderBar(mode: m);
        if (!bar.visible) return child;
        return Column(
          children: [
            bar,
            Expanded(
              child: MediaQuery.removePadding(
                context: context,
                removeTop: true,
                child: child,
              ),
            ),
          ],
        );
      },
    );
  }
}

void _openOrder(Order o) {
  posSelected.value = o.code;
  merchantNavKey.currentState?.push(instant(MerchantOrderDetailPage(o)));
}

/// Right side of POS mode. Always visible.
class OrderMonitor extends StatelessWidget {
  const OrderMonitor({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    // Listens itself: the parent passes it as a const widget.
    listenable: Listenable.merge([merchantFeed, chatHub, _blink, posSelected]),
    builder: (context, _) => _list(),
  );

  Widget _list() {
    final newOnes = _pending;
    final working = _mine
        .where(
          (o) => [
            OrderStatus.accepted,
            OrderStatus.preparing,
            OrderStatus.ready,
            OrderStatus.assigned,
          ].contains(o.status),
        )
        .toList();
    return Material(
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: BColors.s100)),
            ),
            child: Row(
              children: [
                fa(FA.cashRegister, size: 15, color: BColors.green),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Live orders', style: ts(16, w: w9)),
                ),
                if (newOnes.isNotEmpty)
                  Row(
                    children: [
                      fa(
                        FA.volumeHigh,
                        size: 12,
                        color: _blink.value
                            ? BColors.orange
                            : BColors.orangeText,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Ringing',
                        style: ts(11, w: w8, color: BColors.orangeText),
                      ),
                    ],
                  )
                else
                  Text(
                    'All accepted',
                    style: ts(11, w: w7, color: BColors.s400),
                  ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                _head('New · tap Accept to stop the alert', newOnes.length),
                if (newOnes.isEmpty) _empty('No new orders'),
                for (final o in newOnes) _OrderTile(o),
                const SizedBox(height: 10),
                _head('In progress', working.length),
                if (working.isEmpty) _empty('Nothing in progress'),
                for (final o in working) _OrderTile(o),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: BColors.s100)),
            ),
            child: Text(
              'POS mode · calls and chat replies are on the FOH phone',
              style: ts(10, color: BColors.s400),
            ),
          ),
        ],
      ),
    );
  }

  Widget _head(String t, int n) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
    child: Row(
      children: [
        Expanded(
          child: Text(
            t.toUpperCase(),
            style: ts(10, w: w8, color: BColors.s500, ls: 0.6),
          ),
        ),
        Chip2('$n', bg: BColors.s100, fg: BColors.s700, size: 10, radius: 6),
      ],
    ),
  );

  Widget _empty(String t) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Text(
      t,
      textAlign: TextAlign.center,
      style: ts(12, color: BColors.s400),
    ),
  );
}

class _OrderTile extends StatelessWidget {
  final Order o;
  const _OrderTile(this.o);
  @override
  Widget build(BuildContext context) {
    final isNew = o.status == OrderStatus.pending;
    final on = isNew && _blink.value;
    final sel = posSelected.value == o.code;
    return GestureDetector(
      onTap: () => _openOrder(o),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isNew
              ? (on ? const Color(0xFFFED7AA) : const Color(0xFFFFEDD5))
              : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: sel
                ? BColors.green
                : (isNew ? BColors.orange : BColors.s200),
            width: sel ? 2 : 1.5,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (isNew) ...[
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: on ? BColors.orange : BColors.orangeText,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: Text('#${o.code}', style: ts(14, w: w9)),
                ),
                mChip(o.status),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${o.customer} · ${o.ageMin} min ago',
              style: ts(11, color: BColors.s500),
            ),
            const SizedBox(height: 4),
            Text(
              o.itemsText,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: ts(12, color: BColors.s700),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                Chip2(
                  peso(o.total),
                  bg: BColors.mint,
                  fg: BColors.greenDark,
                  size: 10,
                  radius: 6,
                ),
                if (o.deposit > 0)
                  Chip2(
                    o.depositOk
                        ? 'Deposit OK'
                        : (o.proofWaiting
                              ? 'Proof to check'
                              : 'Deposit ${peso(o.deposit)} · waiting'),
                    bg: o.depositOk ? BColors.okBg : const Color(0xFFFEF3C7),
                    fg: o.depositOk ? BColors.okText : const Color(0xFF92400E),
                    size: 10,
                    radius: 6,
                  ),
                if (o.ifMissing == IfMissing.call)
                  const Chip2(
                    'Call me if missing',
                    bg: Color(0xFFEFF6FF),
                    fg: BColors.blue,
                    size: 10,
                    radius: 6,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Phone: slim bar instead of a pop-up. It never covers the screen.
class _NewOrderBar extends StatelessWidget {
  final MerchantMode mode;
  const _NewOrderBar({required this.mode});

  List<Order> get _new => mode == MerchantMode.foh ? const [] : _pending;
  bool get visible => _new.isNotEmpty || _proofs.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final n = _new.length, p = _proofs.length;
    final parts = [
      if (n > 0) '$n new order${n > 1 ? 's' : ''}',
      if (p > 0) '$p deposit proof${p > 1 ? 's' : ''} to check',
    ];
    final on = _blink.value;
    return Material(
      color: on ? BColors.orange : BColors.orangeDeep,
      child: InkWell(
        onTap: () => _sheet(),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            14,
            MediaQuery.of(context).padding.top + 8,
            14,
            8,
          ),
          child: Row(
            children: [
              fa(
                n > 0 ? FA.bellConcierge : FA.moneyBillWave,
                size: 14,
                color: Colors.white,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  parts.join(' · '),
                  style: ts(13, w: w8, color: Colors.white),
                ),
              ),
              Text(
                'View',
                style: ts(12, w: w8, color: Colors.white),
              ),
              const SizedBox(width: 4),
              fa(FA.chevronDown, size: 10, color: Colors.white),
            ],
          ),
        ),
      ),
    );
  }

  void _sheet() {
    final ctx = merchantNavKey.currentContext;
    if (ctx == null) return;
    final list = [..._new, ..._proofs.where((o) => !_new.contains(o))];
    showModalBottomSheet(
      context: ctx,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (c) => ListenableBuilder(
        listenable: Listenable.merge([merchantFeed, chatHub, _blink]),
        builder: (c, _) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Needs you now', style: ts(17, w: w9)),
              const SizedBox(height: 2),
              Text(
                'The bar stays until each order is accepted and each proof is checked.',
                style: ts(12, color: BColors.s500),
              ),
              const SizedBox(height: 12),
              for (final o in list)
                GestureDetector(
                  onTap: () {
                    Navigator.pop(c);
                    _openOrder(o);
                  },
                  child: _OrderTile(o),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// FOH (and one-phone): chats with customers, store part of each order thread.
class FohChatsPage extends StatelessWidget {
  const FohChatsPage({super.key});
  @override
  Widget build(BuildContext context) => mShell(
    context,
    label: 'Chats',
    child: ListenableBuilder(
      listenable: Listenable.merge([merchantFeed, chatHub]),
      builder: (context, _) {
        final open = _mine.where((o) => o.active && !o.handedOff).toList();
        final past = _mine
            .where((o) => !(o.active && !o.handedOff))
            .take(6)
            .toList();
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('Customer chats', style: ts(18, w: w8)),
            Text(
              'Open until the rider picks up. Then read only.',
              style: ts(12, color: BColors.s500),
            ),
            const SizedBox(height: 14),
            if (open.isEmpty)
              Text('No open chats', style: ts(13, color: BColors.s400)),
            for (final o in open) _chatRow(context, o, true),
            const SizedBox(height: 12),
            const Eyebrow('Handed off or finished (read only)'),
            const SizedBox(height: 8),
            for (final o in past) _chatRow(context, o, false),
            navGap,
          ],
        );
      },
    ),
  );

  Widget _chatRow(BuildContext context, Order o, bool open) {
    final msgs = chatHub
        .visible(o, ChatSide.merchant)
        .where((m) => m.from != null)
        .toList();
    final last = msgs.isEmpty ? 'No messages yet' : msgs.last.text;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Box(
        onTap: () =>
            openChat(context, o, ChatSide.merchant, readOnly: !merchantCanTalk),
        child: Row(
          children: [
            Initials(
              o.customer.split(' ').map((e) => e[0]).take(2).join(),
              size: 42,
              color: open ? BColors.green : BColors.s400,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(o.customer, style: ts(14, w: w8)),
                      ),
                      Text('#${o.code}', style: ts(11, color: BColors.s400)),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    last,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ts(12, color: BColors.s600),
                  ),
                  if (o.deposit > 0 && o.active) ...[
                    const SizedBox(height: 4),
                    Chip2(
                      o.depositOk
                          ? 'Deposit OK'
                          : (o.proofWaiting
                                ? 'Proof to check'
                                : 'Waiting for deposit'),
                      bg: o.depositOk ? BColors.okBg : const Color(0xFFFEF3C7),
                      fg: o.depositOk
                          ? BColors.okText
                          : const Color(0xFF92400E),
                      size: 10,
                      radius: 6,
                    ),
                  ],
                ],
              ),
            ),
            if (open && merchantCanTalk) ...[
              const SizedBox(width: 8),
              GestureDetector(
                onTap: () => startCall(context, o, ChatSide.merchant),
                child: IconTile(
                  FA.phone,
                  size: 38,
                  iconSize: 14,
                  radius: 12,
                  bg: BColors.mint,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// FOH: large orders that need a deposit.
class FohDepositsPage extends StatelessWidget {
  const FohDepositsPage({super.key});
  @override
  Widget build(BuildContext context) => mShell(
    context,
    label: 'Deposits',
    child: ListenableBuilder(
      listenable: Listenable.merge([merchantFeed, chatHub]),
      builder: (context, _) {
        final list = _mine.where((o) => o.deposit > 0).toList()
          ..sort((a, b) => (b.proofWaiting ? 1 : 0) - (a.proofWaiting ? 1 : 0));
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('Large order deposits', style: ts(18, w: w8)),
            Text(
              'Rule: ${_rest.depositRuleText} on orders from ${peso(_rest.depositMin)}',
              style: ts(12, color: BColors.s500),
            ),
            const SizedBox(height: 14),
            if (list.isEmpty)
              Text(
                'No large orders yet. One arrives in the demo after about 45 seconds.',
                style: ts(13, color: BColors.s400),
              ),
            for (final o in list)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: DepositPanel(o),
              ),
            navGap,
          ],
        );
      },
    ),
  );
}

/// Deposit status + proof + confirm / cancel. Used on FOH Deposits and on the order page (POS too).
class DepositPanel extends StatelessWidget {
  final Order o;
  const DepositPanel(this.o, {super.key});

  String _mmss(Duration d) =>
      '${d.inMinutes.toString().padLeft(2, '0')}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: chatHub,
    builder: (context, _) {
      final ok = o.depositOk;
      final proofMsg = chatHub
          .thread(o)
          .where((m) => m.kind == MsgKind.proof)
          .lastOrNull;
      return Box(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                fa(
                  ok ? FA.solidCircleCheck : FA.moneyBillWave,
                  size: 14,
                  color: ok ? BColors.green : BColors.orangeText,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '#${o.code} · ${o.customer}',
                    style: ts(14, w: w8),
                  ),
                ),
                Text(
                  peso(o.deposit),
                  style: ts(14, w: w9, color: BColors.orangeText),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              !o.active
                  ? 'Order ${o.status.label.toLowerCase()}.'
                  : ok
                  ? 'Deposit confirmed. Rider collects ${peso(o.cashDue)} cash.'
                  : (o.proofWaiting
                        ? 'Proof uploaded. Check your account, then confirm.'
                        : 'Waiting for proof · auto-cancel in ${_mmss(chatHub.left(o))}'),
              style: ts(12, color: BColors.s600),
            ),
            if (proofMsg != null &&
                (proofMsg.image?.isNotEmpty == true ||
                    proofMsg.imageAsset != null)) ...[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: proofMsg.image?.isNotEmpty == true
                    ? Image.memory(
                        proofMsg.image!,
                        height: 160,
                        fit: BoxFit.cover,
                      )
                    : Image.asset(
                        proofMsg.imageAsset!,
                        height: 160,
                        fit: BoxFit.contain,
                      ),
              ),
            ],
            if (o.active && !ok) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  if (o.proofWaiting)
                    Expanded(
                      child: GreenButton(
                        'Confirm deposit',
                        icon: FA.solidCircleCheck,
                        height: 42,
                        color: BColors.green,
                        onTap: () => chatHub.confirmDeposit(o),
                      ),
                    )
                  else
                    Expanded(
                      child: GreenButton(
                        'Open chat',
                        icon: FA.solidCommentDots,
                        height: 42,
                        color: BColors.s700,
                        onTap: () => openChat(
                          context,
                          o,
                          ChatSide.merchant,
                          readOnly: !merchantCanTalk,
                        ),
                      ),
                    ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: GreenButton(
                      'Cancel order',
                      height: 42,
                      color: const Color(0xFFDC2626),
                      onTap: () => chatHub.cancel(
                        o,
                        '${o.restaurant.name} cancelled: no proof of deposit.',
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      );
    },
  );
}
