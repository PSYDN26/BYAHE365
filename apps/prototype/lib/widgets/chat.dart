import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../data/mock.dart';
import 'photo_upload.dart';
import 'ui.dart';

/// Who is using the chat screen. merchant = the store's FOH phone (or POS, read-only).
enum ChatSide { customer, rider, merchant }

extension ChatSideX on ChatSide {
  String get label => switch (this) {
    ChatSide.customer => 'Customer',
    ChatSide.rider => 'Rider',
    ChatSide.merchant => 'Store',
  };
}

/// Part of the order thread (D28 hand-off): store ↔ customer first, then rider ↔ customer.
enum ChatPhase { store, rider }

enum MsgKind { text, depositAsk, reminder, proof, handoff }

class ChatMsg {
  final ChatSide? from; // null = system note
  final String text;
  final ChatPhase phase;
  final MsgKind kind;
  final Uint8List? image;
  final String? imageAsset;
  final DateTime at;
  bool reported = false;
  ChatMsg(
    this.from,
    this.text, {
    this.phase = ChatPhase.store,
    this.kind = MsgKind.text,
    this.image,
    this.imageAsset,
  }) : at = DateTime.now();
}

class ChatReport {
  final String orderCode, reason, details;
  final ChatSide by;
  final String? message;
  final DateTime at = DateTime.now();
  String status = 'Open';
  ChatReport(this.orderCode, this.by, this.reason, this.details, this.message);
}

/// Customer ticket for Byahe365 CSR (D29), e.g. deposit not returned after the store cancelled.
class SupportTicket {
  final String id, orderCode, store, topic, details;
  final double amount;
  final DateTime at = DateTime.now();
  String status = 'Open';
  SupportTicket(
    this.id,
    this.orderCode,
    this.store,
    this.topic,
    this.details,
    this.amount,
  );
}

const depositRemindEvery = Duration(minutes: 5);
const depositCancelAfter = Duration(minutes: 30);

/// One thread per order. Real app: Supabase Realtime table `order_messages` with a `phase` column.
/// Row rules: the rider can read only phase = rider; the store can read only phase = store;
/// the customer reads all. Inserts are refused outside the time gate.
class ChatHub extends ChangeNotifier {
  final _threads = <String, List<ChatMsg>>{};
  final reports = <ChatReport>[];
  final tickets = <SupportTicket>[];
  Timer? _ticker;

  List<ChatMsg> thread(Order o) {
    final list = _threads.putIfAbsent(o.code, () {
      final rider = o.rider ?? 'Your rider';
      if (o.isParcel) {
        return [
          ChatMsg(
            null,
            'Chat and call with your rider are open while this booking is active.',
            phase: ChatPhase.rider,
          ),
        ];
      }
      return [
        ChatMsg(
          null,
          'Chat with ${o.restaurant.name} is open until a rider picks up the order. Numbers stay hidden.',
        ),
        if (o.status == OrderStatus.delivered) ...[
          ChatMsg(
            ChatSide.merchant,
            'Hi po! We received your order. 15 minutes po.',
          ),
          ChatMsg(ChatSide.customer, 'Salamat po!'),
          ChatMsg(
            null,
            'Hand-off: $rider has your order now. The chat continues with the rider.',
            phase: ChatPhase.rider,
            kind: MsgKind.handoff,
          ),
          ChatMsg(
            ChatSide.rider,
            'Hi po, $rider here. I am on my way.',
            phase: ChatPhase.rider,
          ),
          ChatMsg(
            ChatSide.customer,
            'Thank you! Please call when you are at the gate.',
            phase: ChatPhase.rider,
          ),
          ChatMsg(
            ChatSide.rider,
            'Okay po, I am outside now.',
            phase: ChatPhase.rider,
          ),
        ],
      ];
    });
    if (!o.isParcel &&
        o.status == OrderStatus.pickedUp &&
        !list.any((m) => m.kind == MsgKind.handoff)) {
      list.add(
        ChatMsg(
          null,
          'Hand-off: ${o.rider ?? 'The rider'} has your order now. The chat continues with the rider. The store can still read the earlier part.',
          phase: ChatPhase.rider,
          kind: MsgKind.handoff,
        ),
      );
    }
    return list;
  }

  /// What each side may see (D28): the rider never sees the store part.
  List<ChatMsg> visible(Order o, ChatSide me) => switch (me) {
    ChatSide.customer => thread(o),
    ChatSide.merchant => thread(
      o,
    ).where((m) => m.phase == ChatPhase.store).toList(),
    ChatSide.rider => thread(
      o,
    ).where((m) => m.phase == ChatPhase.rider).toList(),
  };

  ChatPhase phaseNow(Order o) =>
      o.handedOff ? ChatPhase.rider : ChatPhase.store;

  void send(Order o, ChatSide from, String text, {Uint8List? image}) {
    thread(o).add(ChatMsg(from, text, phase: phaseNow(o), image: image));
    notifyListeners();
    // Prototype: the other side answers after 2 s.
    Timer(const Duration(seconds: 2), () {
      if (!o.active) return;
      final other = from != ChatSide.customer
          ? ChatSide.customer
          : (o.handedOff ? ChatSide.rider : ChatSide.merchant);
      thread(o)
          .add(ChatMsg(other, 'Okay po, noted. Salamat!', phase: phaseNow(o)));
      notifyListeners();
    });
  }

  // ---- Large order deposit (D27)
  String depositText(Order o) {
    final r = o.restaurant;
    return 'Your order is a large volume order in the Cash-on-Delivery category, as set by ${r.name}. '
        'To proceed, deposit ${r.depositPct ? '${r.depositValue.toStringAsFixed(0)}% (${peso(o.deposit)})' : peso(o.deposit)} '
        'through the Merchant Official Payment Deposit Account below. Then tap "Add proof of deposit". '
        'The deposit is deducted from your cash payment. No proof in 30 minutes = the order is cancelled.';
  }

  void askDeposit(Order o) {
    if (o.deposit <= 0 || o.depositAsked != null) return;
    o.depositAsked = DateTime.now();
    thread(
      o,
    ).add(ChatMsg(ChatSide.merchant, depositText(o), kind: MsgKind.depositAsk));
    _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    notifyListeners();
  }

  final _watched = <Order>{};
  void watch(Order o) {
    _watched.add(o);
    askDeposit(o);
  }

  Duration left(Order o) {
    final asked = o.depositAsked;
    if (asked == null) return depositCancelAfter;
    final l = depositCancelAfter - DateTime.now().difference(asked);
    return l.isNegative ? Duration.zero : l;
  }

  /// Prototype only: move the clock 5 minutes forward for one order.
  void skip5(Order o) {
    o.depositAsked = o.depositAsked?.subtract(depositRemindEvery);
    _tick();
  }

  void _tick() {
    var changed = false;
    for (final o in _watched) {
      if (!o.needsDeposit ||
          o.depositProof != null ||
          !o.active ||
          o.depositAsked == null)
        continue;
      final gone = DateTime.now().difference(o.depositAsked!);
      if (gone >= depositCancelAfter) {
        cancel(
          o,
          'No proof of deposit after 30 minutes. The order was cancelled automatically.',
        );
        changed = true;
        continue;
      }
      final want = gone.inSeconds ~/ depositRemindEvery.inSeconds;
      final have = thread(o).where((m) => m.kind == MsgKind.reminder).length;
      if (want > have) {
        final mins = (depositCancelAfter - gone).inMinutes + 1;
        thread(o).add(
          ChatMsg(
            null,
            'Reminder: please send your deposit of ${peso(o.deposit)} and tap "Add proof of deposit". The order is cancelled in about $mins min.',
            kind: MsgKind.reminder,
          ),
        );
        changed = true;
      }
    }
    // The countdown on screen changes every second.
    if (changed || _watched.any((o) => o.needsDeposit && o.active))
      notifyListeners();
  }

  void addProof(Order o, {Uint8List? bytes, String? asset}) {
    o.depositProof = bytes ?? Uint8List(0);
    thread(o).add(
      ChatMsg(
        ChatSide.customer,
        'Proof of deposit (${peso(o.deposit)})',
        kind: MsgKind.proof,
        image: bytes,
        imageAsset: asset,
      ),
    );
    notifyListeners();
    // Customer demo: nobody runs the store side, so the store confirms after 5 s.
    if (o.customer == 'You')
      Timer(const Duration(seconds: 5), () => confirmDeposit(o));
  }

  void confirmDeposit(Order o) {
    if (o.depositOk || !o.active) return;
    o.depositOk = true;
    thread(o).add(
      ChatMsg(
        null,
        'Deposit of ${peso(o.deposit)} confirmed by ${o.restaurant.name}. Cash due on delivery: ${peso(o.cashDue)}.',
      ),
    );
    notifyListeners();
  }

  void cancel(Order o, String why) {
    o.status = OrderStatus.cancelled;
    thread(o).add(ChatMsg(null, 'Order cancelled. $why'));
    notifyListeners();
  }

  // ---- Reports and tickets
  void report(ChatReport r, {ChatMsg? msg}) {
    reports.insert(0, r);
    msg?.reported = true;
    notifyListeners();
  }

  SupportTicket fileTicket(Order o, String topic, String details) {
    final t = SupportTicket(
      'TCK-${3100 + tickets.length + 1}',
      o.code,
      o.restaurant.name,
      topic,
      details,
      o.depositOk ? o.deposit : 0,
    );
    tickets.insert(0, t);
    notifyListeners();
    return t;
  }

  void changed() => notifyListeners();
}

final chatHub = ChatHub();

/// TIME GATE (D23 + D28). Store part: from order placed until the rider picks it up.
/// Rider part: from pick-up until delivered or cancelled. Customer: whole active order.
bool chatOpenFor(Order o, ChatSide me) {
  if (!o.active) return false;
  return switch (me) {
    ChatSide.customer => !o.isParcel || o.rider != null,
    ChatSide.merchant => !o.handedOff,
    ChatSide.rider => o.handedOff && o.rider != null,
  };
}

/// Kept for older call sites: the customer's view.
bool chatOpen(Order o) => chatOpenFor(o, ChatSide.customer);

String otherName(Order o, ChatSide me) => switch (me) {
  ChatSide.customer => o.handedOff ? (o.rider ?? 'Rider') : o.restaurant.name,
  _ => o.customer == 'You' ? 'Juan D.' : o.customer,
};

/// Two buttons used on tracking and delivery pages.
class ChatCallButtons extends StatelessWidget {
  final Order order;
  final ChatSide me;
  const ChatCallButtons(this.order, this.me, {super.key});
  @override
  Widget build(BuildContext context) {
    final open = chatOpenFor(order, me);
    final who = me == ChatSide.customer && !order.handedOff ? ' store' : '';
    Widget btn(
      FaIconData icon,
      String label,
      VoidCallback onTap, {
      bool filled = false,
    }) => Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 42,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: filled ? BColors.green : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: BColors.green, width: 1.5),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              fa(icon, size: 13, color: filled ? Colors.white : BColors.green),
              const SizedBox(width: 8),
              Text(
                label,
                style: ts(
                  13,
                  w: w8,
                  color: filled ? Colors.white : BColors.green,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return Row(
      children: [
        btn(
          FA.solidCommentDots,
          open ? 'Chat$who' : 'View chat',
          () => openChat(context, order, me),
          filled: true,
        ),
        const SizedBox(width: 10),
        btn(
          FA.phone,
          'Call$who',
          () => open
              ? startCall(context, order, me)
              : snack(context, 'Calls are closed for this order.'),
        ),
      ],
    );
  }
}

void openChat(
  BuildContext context,
  Order o,
  ChatSide me, {
  bool readOnly = false,
}) => Navigator.of(
  context,
).push(MaterialPageRoute(builder: (_) => ChatPage(o, me, readOnly: readOnly)));

class ChatPage extends StatefulWidget {
  final Order order;
  final ChatSide me;
  final bool readOnly; // POS mode: read and confirm deposits, no typing or calls (FOH does that)
  const ChatPage(this.order, this.me, {super.key, this.readOnly = false});
  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final input = TextEditingController();
  final scroll = ScrollController();

  List<String> get quick => switch (widget.me) {
    ChatSide.customer =>
      widget.order.handedOff
          ? const [
              'I am at the gate',
              'Please call when you are near',
              'Leave it with the guard',
            ]
          : const ['How long po?', 'Less rice please', 'Thank you!'],
    ChatSide.rider => const ['I am at the pickup', 'On my way', 'I am outside'],
    ChatSide.merchant => const [
      'Received po, preparing now',
      'Ready in 15 minutes',
      'Deposit received, salamat!',
    ],
  };

  void _send(String t) {
    if (t.trim().isEmpty) return;
    chatHub.send(widget.order, widget.me, t.trim());
    input.clear();
    _down();
  }

  void _down() => Future.delayed(const Duration(milliseconds: 80), () {
    if (scroll.hasClients) scroll.jumpTo(scroll.position.maxScrollExtent);
  });

  Future<void> _proof() async {
    final p = await pickWebp(PhotoUse.proof);
    if (p == null) return;
    chatHub.addProof(widget.order, bytes: p.bytes);
    _down();
    if (mounted)
      snack(context, 'Proof sent (${p.sizeText}). The store will confirm it.');
  }

  String _mmss(Duration d) =>
      '${d.inMinutes.toString().padLeft(2, '0')}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    final me = widget.me;
    final name = otherName(o, me);
    return Scaffold(
      backgroundColor: BColors.s50,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: chatHub,
          builder: (context, _) {
            final open = chatOpenFor(o, me);
            final canWrite = open && !widget.readOnly;
            final msgs = chatHub.visible(o, me);
            final role = me == ChatSide.customer
                ? (o.handedOff ? 'Rider' : 'Store')
                : 'Customer';
            return Column(
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(bottom: BorderSide(color: BColors.s100)),
                  ),
                  child: Row(
                    children: [
                      const BackBtn(),
                      const SizedBox(width: 10),
                      Initials(
                        name.split(' ').map((e) => e[0]).take(2).join(),
                        size: 38,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: ts(15, w: w8),
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              '$role · #${o.code}',
                              style: ts(11, color: BColors.s500),
                            ),
                          ],
                        ),
                      ),
                      if (!widget.readOnly) ...[
                        _hdrBtn(
                          FA.phone,
                          open ? BColors.green : BColors.s300,
                          () => startCall(context, o, me),
                        ),
                        const SizedBox(width: 6),
                      ],
                      _hdrBtn(
                        FA.solidFlag,
                        BColors.red,
                        () => showReportSheet(context, o, me),
                      ),
                    ],
                  ),
                ),
                _gate(o, open),
                if (o.needsDeposit && o.active) _depositBar(o),
                Expanded(
                  child: ListView(
                    controller: scroll,
                    padding: const EdgeInsets.all(14),
                    children: [for (final m in msgs) _bubble(m)],
                  ),
                ),
                if (canWrite) ...[
                  SizedBox(
                    height: 40,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      children: [
                        for (final q in quick)
                          Padding(
                            padding: const EdgeInsets.only(right: 8, bottom: 6),
                            child: ActionChip(
                              label: Text(
                                q,
                                style: ts(12, w: w7, color: BColors.greenDark),
                              ),
                              backgroundColor: Colors.white,
                              side: const BorderSide(color: BColors.s200),
                              onPressed: () => _send(q),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.fromLTRB(12, 8, 8, 10),
                    color: Colors.white,
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: input,
                            onSubmitted: _send,
                            style: ts(14),
                            decoration: InputDecoration(
                              hintText: 'Type a message...',
                              hintStyle: ts(14, color: BColors.s400),
                              isDense: true,
                              filled: true,
                              fillColor: BColors.s50,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(22),
                                borderSide: BorderSide.none,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        GestureDetector(
                          onTap: () => _send(input.text),
                          child: Container(
                            width: 44,
                            height: 44,
                            alignment: Alignment.center,
                            decoration: const BoxDecoration(
                              color: BColors.green,
                              shape: BoxShape.circle,
                            ),
                            child: fa(
                              FA.solidPaperPlane,
                              size: 15,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else if (widget.readOnly && open)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    color: Colors.white,
                    child: Text(
                      'POS mode: read only. Messages and calls are on the FOH phone.',
                      textAlign: TextAlign.center,
                      style: ts(12, color: BColors.s500),
                    ),
                  )
                else
                  Container(
                    padding: const EdgeInsets.all(14),
                    color: Colors.white,
                    child: GreenButton(
                      'Report a problem or suspicious activity',
                      icon: FA.solidFlag,
                      height: 48,
                      color: BColors.orangeText,
                      onTap: () => showReportSheet(context, o, me),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _gate(Order o, bool open) {
    final me = widget.me;
    final String text;
    if (open) {
      text = switch (me) {
        ChatSide.merchant => 'Open until the rider picks up the order. After hand-off you can only read it.',
        ChatSide.rider =>
          'Open until the order is delivered. Numbers stay hidden.',
        ChatSide.customer =>
          o.handedOff
              ? 'Now with your rider until delivery. Numbers stay hidden.'
              : 'Now with the store until a rider picks up your order.',
      };
    } else if (o.active && me == ChatSide.merchant) {
      text = 'Handed off to the rider. You can read this part only.';
    } else {
      text =
          'Closed. The order is ${o.status == OrderStatus.cancelled ? 'cancelled' : 'delivered'}. You can still read it and report a problem.';
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      color: open ? BColors.mint : const Color(0xFFFFF7ED),
      child: Row(
        children: [
          fa(
            open ? FA.solidClock : FA.lock,
            size: 11,
            color: open ? BColors.green : BColors.orangeText,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: ts(
                11,
                w: w6,
                color: open ? BColors.greenDark : const Color(0xFF9A3412),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _depositBar(Order o) {
    final waiting = o.depositProof != null;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
      color: const Color(0xFFFFEDD5),
      child: Row(
        children: [
          fa(FA.moneyBillWave, size: 12, color: BColors.orangeText),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              waiting
                  ? 'Deposit ${peso(o.deposit)}: proof sent, waiting for the store to confirm.'
                  : 'Deposit ${peso(o.deposit)} needed · auto-cancel in ${_mmss(chatHub.left(o))}',
              style: ts(11, w: w7, color: const Color(0xFF9A3412)),
            ),
          ),
          if (!waiting)
            GestureDetector(
              onTap: () => chatHub.skip5(o),
              child: Text(
                'Demo +5 min',
                style: ts(10, w: w8, color: BColors.s500),
              ),
            ),
        ],
      ),
    );
  }

  Widget _hdrBtn(FaIconData icon, Color c, VoidCallback onTap) =>
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: BColors.s50,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: BColors.s200),
          ),
          child: fa(icon, size: 15, color: c),
        ),
      );

  Widget _depositCard(ChatMsg m) {
    final o = widget.order;
    final r = o.restaurant;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFED7AA), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              fa(FA.moneyBillWave, size: 14, color: BColors.orangeText),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Large order deposit · ${peso(o.deposit)}',
                  style: ts(14, w: w9, color: const Color(0xFF9A3412)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(m.text, style: ts(13, color: BColors.s700, h: 1.45)),
          const SizedBox(height: 12),
          Center(
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: BColors.s200),
              ),
              child: r.depositQr != null
                  ? Image.memory(
                      r.depositQr!,
                      width: 170,
                      height: 170,
                      fit: BoxFit.contain,
                    )
                  : Image.asset(
                      r.depositQrAsset ?? 'assets/brand/sample_qr.png',
                      width: 170,
                      height: 190,
                      fit: BoxFit.contain,
                    ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Merchant Official Payment Deposit Account',
            textAlign: TextAlign.center,
            style: ts(11, w: w8, color: BColors.s700),
          ),
          Text(
            r.qrAccount,
            textAlign: TextAlign.center,
            style: ts(12, w: w7, color: BColors.greenDark),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              fa(FA.shieldHalved, size: 10, color: BColors.green),
              const SizedBox(width: 4),
              Text(
                'QR checked by Byahe365',
                style: ts(10, color: BColors.s500),
              ),
            ],
          ),
          if (widget.me == ChatSide.customer && o.needsDeposit && o.active) ...[
            const SizedBox(height: 12),
            GreenButton(
              o.depositProof == null
                  ? 'Add proof of deposit'
                  : 'Send another proof',
              icon: FA.solidImage,
              height: 46,
              color: BColors.orange,
              onTap: _proof,
            ),
          ],
        ],
      ),
    );
  }

  Widget _bubble(ChatMsg m) {
    if (m.kind == MsgKind.depositAsk) return _depositCard(m);
    if (m.from == null) {
      final strong = m.kind == MsgKind.handoff || m.kind == MsgKind.reminder;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
        child: strong
            ? Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: m.kind == MsgKind.handoff
                      ? BColors.mint
                      : const Color(0xFFFFF7ED),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  m.text,
                  textAlign: TextAlign.center,
                  style: ts(
                    11,
                    w: w7,
                    color: m.kind == MsgKind.handoff
                        ? BColors.greenDark
                        : const Color(0xFF9A3412),
                    h: 1.4,
                  ),
                ),
              )
            : Text(
                m.text,
                textAlign: TextAlign.center,
                style: ts(11, color: BColors.s500, h: 1.4),
              ),
      );
    }
    final mine = m.from == widget.me;
    final time =
        '${m.at.hour.toString().padLeft(2, '0')}:${m.at.minute.toString().padLeft(2, '0')}';
    final o = widget.order;
    final showConfirm =
        m.kind == MsgKind.proof &&
        widget.me == ChatSide.merchant &&
        o.needsDeposit &&
        o.active;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: mine
            ? null
            : () => showReportSheet(context, o, widget.me, msg: m),
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          constraints: const BoxConstraints(maxWidth: 280),
          padding: const EdgeInsets.fromLTRB(12, 9, 12, 7),
          decoration: BoxDecoration(
            color: mine ? BColors.green : Colors.white,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(16),
              topRight: const Radius.circular(16),
              bottomLeft: Radius.circular(mine ? 16 : 4),
              bottomRight: Radius.circular(mine ? 4 : 16),
            ),
            border: mine ? null : Border.all(color: BColors.s200),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (!mine && widget.me == ChatSide.customer)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    m.from == ChatSide.rider ? 'Rider' : o.restaurant.name,
                    style: ts(10, w: w8, color: BColors.s500),
                  ),
                ),
              if (m.image != null && m.image!.isNotEmpty) ...[
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.memory(m.image!, width: 220, fit: BoxFit.cover),
                ),
                const SizedBox(height: 6),
              ] else if (m.imageAsset != null) ...[
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.asset(
                    m.imageAsset!,
                    width: 220,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(height: 6),
              ],
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  m.text,
                  style: ts(
                    14,
                    color: mine ? Colors.white : BColors.s900,
                    h: 1.35,
                  ),
                ),
              ),
              if (showConfirm) ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: 220,
                  child: GreenButton(
                    'Confirm deposit',
                    icon: FA.solidCircleCheck,
                    height: 40,
                    color: BColors.green,
                    onTap: () => chatHub.confirmDeposit(o),
                  ),
                ),
              ],
              const SizedBox(height: 3),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (m.reported) ...[
                    fa(
                      FA.solidFlag,
                      size: 9,
                      color: mine ? Colors.white : BColors.red,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Reported · ',
                      style: ts(
                        10,
                        color: mine ? const Color(0xB3FFFFFF) : BColors.red,
                      ),
                    ),
                  ],
                  Text(
                    time,
                    style: ts(
                      10,
                      color: mine ? const Color(0xB3FFFFFF) : BColors.s400,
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
}

const reportReasons = [
  'Suspicious or scam',
  'Asked to pay outside the app',
  'Rude or abusive',
  'Safety concern',
  'Problem with the order',
  'Other',
];

/// Report from the conversation. Works while the chat is open AND after it closes.
Future<void> showReportSheet(
  BuildContext context,
  Order o,
  ChatSide by, {
  ChatMsg? msg,
}) async {
  var reason = 0;
  final details = TextEditingController();
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (c) => StatefulBuilder(
      builder: (c, set) => Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          20,
          16,
          20 + MediaQuery.of(c).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                fa(FA.solidFlag, size: 15, color: BColors.red),
                const SizedBox(width: 8),
                Text(
                  msg == null
                      ? 'Report this conversation'
                      : 'Report this message',
                  style: ts(17, w: w9),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Order #${o.code}. Our team reads the full chat and replies within 24 hours.',
              style: ts(12, color: BColors.s500),
            ),
            if (msg != null) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: BColors.s50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: BColors.s200),
                ),
                child: Text(
                  '"${msg.text}"',
                  style: ts(13, color: BColors.s700),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var i = 0; i < reportReasons.length; i++)
                  GestureDetector(
                    onTap: () => set(() => reason = i),
                    child: Chip2(
                      reportReasons[i],
                      bg: reason == i ? BColors.green : BColors.s100,
                      fg: reason == i ? Colors.white : BColors.s700,
                      size: 12,
                      radius: 10,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Field(
              hint: 'What happened? (optional)',
              lines: 3,
              controller: details,
            ),
            const SizedBox(height: 14),
            GreenButton(
              'Send report',
              icon: FA.solidPaperPlane,
              height: 48,
              onTap: () => Navigator.pop(c, true),
            ),
          ],
        ),
      ),
    ),
  );
  if (ok != true) return;
  chatHub.report(
    ChatReport(
      o.code,
      by,
      reportReasons[reason],
      details.text.trim(),
      msg?.text,
    ),
    msg: msg,
  );
  if (context.mounted)
    snack(
      context,
      'Report sent. Our team will review the chat within 24 hours.',
    );
}

/// Masked voice call. Real app: in-app VoIP (for example Agora or Twilio Voice),
/// so neither side sees the other's phone number. Works only inside the time gate.
/// [store]: the merchant calls the customer about a missing item (before a rider is assigned).
void startCall(
  BuildContext context,
  Order o,
  ChatSide me, {
  bool store = false,
}) {
  if (!store && !chatOpenFor(o, me)) {
    snack(
      context,
      o.active && me == ChatSide.merchant
          ? 'The rider has the order now. Calls go between the rider and the customer.'
          : 'Calls are closed for this order.',
    );
    return;
  }
  Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => _CallPage(o, me)));
}

class _CallPage extends StatefulWidget {
  final Order order;
  final ChatSide me;
  const _CallPage(this.order, this.me);
  @override
  State<_CallPage> createState() => _CallPageState();
}

class _CallPageState extends State<_CallPage> {
  int secs = 0;
  bool connected = false, muted = false, speaker = false;
  Timer? t;
  @override
  void initState() {
    super.initState();
    t = Timer.periodic(const Duration(seconds: 1), (_) {
      setState(() {
        if (!connected && secs >= 2) {
          connected = true;
          secs = 0;
        } else {
          secs++;
        }
      });
    });
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final name = otherName(widget.order, widget.me);
    final mm = (secs ~/ 60).toString().padLeft(2, '0'),
        ss = (secs % 60).toString().padLeft(2, '0');
    Widget round(
      FaIconData icon,
      String label,
      bool on,
      VoidCallback onTap, {
      Color? bg,
    }) => Column(
      children: [
        GestureDetector(
          onTap: onTap,
          child: Container(
            width: 62,
            height: 62,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: bg ?? (on ? Colors.white : const Color(0x26FFFFFF)),
              shape: BoxShape.circle,
            ),
            child: fa(
              icon,
              size: 22,
              color: bg != null
                  ? Colors.white
                  : (on ? BColors.greenDark : Colors.white),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(label, style: ts(12, color: const Color(0xCCFFFFFF))),
      ],
    );
    return Scaffold(
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [BColors.green, BColors.greenDark],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              const SizedBox(height: 60),
              Initials(
                name.split(' ').map((e) => e[0]).take(2).join(),
                size: 96,
              ),
              const SizedBox(height: 18),
              Text(
                name,
                style: ts(24, w: w9, color: Colors.white),
              ),
              const SizedBox(height: 6),
              Text(
                connected ? '$mm:$ss' : 'Calling...',
                style: ts(15, color: const Color(0xCCFFFFFF)),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: const Color(0x26FFFFFF),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    fa(FA.shieldHalved, size: 11, color: Colors.white),
                    const SizedBox(width: 6),
                    Text(
                      'Byahe365 call · numbers hidden · #${widget.order.code}',
                      style: ts(11, w: w7, color: Colors.white),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  round(
                    FA.microphoneSlash,
                    'Mute',
                    muted,
                    () => setState(() => muted = !muted),
                  ),
                  round(
                    FA.volumeHigh,
                    'Speaker',
                    speaker,
                    () => setState(() => speaker = !speaker),
                  ),
                  round(FA.solidCommentDots, 'Chat', false, () {
                    Navigator.pop(context);
                    openChat(context, widget.order, widget.me);
                  }),
                ],
              ),
              const SizedBox(height: 36),
              round(
                FA.phoneSlash,
                'End',
                false,
                () => Navigator.pop(context),
                bg: BColors.red,
              ),
              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }
}

const ticketTopics = [
  'Deposit not returned',
  'Store cancelled unfairly',
  'Wrong amount asked',
  'Other',
];

/// Customer ticket to Byahe365 support (CSR). Used after a store cancels a deposited order.
Future<void> showTicketSheet(BuildContext context, Order o) async {
  var topic = 0;
  final details = TextEditingController();
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (c) => StatefulBuilder(
      builder: (c, set) => Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          20,
          16,
          20 + MediaQuery.of(c).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                fa(FA.ticket, size: 15, color: BColors.green),
                const SizedBox(width: 8),
                Text('File a ticket', style: ts(17, w: w9)),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Order #${o.code} · ${o.restaurant.name} · deposit ${peso(o.deposit)}. The chat and your proof are attached for our support team.',
              style: ts(12, color: BColors.s500, h: 1.4),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var i = 0; i < ticketTopics.length; i++)
                  GestureDetector(
                    onTap: () => set(() => topic = i),
                    child: Chip2(
                      ticketTopics[i],
                      bg: topic == i ? BColors.green : BColors.s100,
                      fg: topic == i ? Colors.white : BColors.s700,
                      size: 12,
                      radius: 10,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Field(
              hint: 'What happened? (optional)',
              lines: 3,
              controller: details,
            ),
            const SizedBox(height: 14),
            GreenButton(
              'Send ticket',
              icon: FA.solidPaperPlane,
              height: 48,
              onTap: () => Navigator.pop(c, true),
            ),
          ],
        ),
      ),
    ),
  );
  if (ok != true) return;
  final t = chatHub.fileTicket(o, ticketTopics[topic], details.text.trim());
  if (context.mounted)
    snack(
      context,
      'Ticket ${t.id} sent. Byahe365 support replies within 24 hours.',
    );
}
