import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../data/chat.dart';
import '../data/mock.dart';
import '../data/store.dart';
import 'ui.dart';

String _hm(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  return '$h:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'AM' : 'PM'}';
}

String _dur(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
String mmss(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

const _red = Color(0xFFB42318);

/// Can this side send messages and call? A merchant in POS mode reads only: FOH talks.
bool _talks(ChatSide me) => me != ChatSide.merchant || merchantMode.value.talks;

String _roleOf(Order o, ChatSide side) => switch (side) {
  ChatSide.customer => o.isParcel ? 'Sender' : 'Customer',
  ChatSide.rider => 'Your rider',
  ChatSide.merchant => o.restaurant.kind.seller == 'restaurant' ? 'Restaurant' : 'Shop',
  ChatSide.system => '',
};

/// Chat + Call buttons for an order card. The buttons follow the time gate and the hand-off.
class ChatCallBar extends StatelessWidget {
  final Order order;
  final ChatSide me;

  /// Express: the rider can also call the recipient (not an app user), through the same hidden-number call.
  final bool withRecipient;
  const ChatCallBar(this.order, this.me, {super.key, this.withRecipient = false});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: chatHub,
    builder: (context, _) {
      final g = chatHub.gate(order, me);
      final unread = chatHub.unread(order, me);
      void openChat() => Navigator.of(context).push(instant(ChatPage(order, me)));
      if (g == ChatGate.notYet) {
        return Container(
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: BColors.s100, borderRadius: BorderRadius.circular(12)),
          child: Text(
            me == ChatSide.rider ? 'Chat and calls open when you pick up the order' : 'Chat opens when a rider is assigned',
            style: ts(12, w: w7, color: BColors.s500),
          ),
        );
      }
      if (g == ChatGate.closed || g == ChatGate.readOnly) {
        return Row(
          children: [
            Expanded(child: _btn(FA.solidComments, 'View chat', BColors.s700, BColors.s100, openChat)),
            const SizedBox(width: 8),
            Expanded(child: _btn(FA.solidFlag, 'Report', _red, const Color(0xFFFEF3F2), () => showReportSheet(context, order, me))),
          ],
        );
      }
      return Row(
        children: [
          Expanded(
            child: _btn(
              FA.solidComments,
              'Chat${unread > 0 ? ' ($unread)' : ''}',
              BColors.green,
              BColors.mint,
              openChat,
            ),
          ),
          if (_talks(me)) ...[
            const SizedBox(width: 8),
            Expanded(
              child: _btn(FA.phone, 'Call', Colors.white, BColors.green, () => startCall(context, order, me, withRecipient: withRecipient)),
            ),
          ],
        ],
      );
    },
  );

  Widget _btn(FaIconData icon, String label, Color fg, Color bg, VoidCallback onTap) => GestureDetector(
    onTap: onTap,
    child: MouseRegion(
      cursor: SystemMouseCursors.click,
      child: Container(
        height: 44,
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            fa(icon, size: 14, color: fg),
            const SizedBox(width: 8),
            Flexible(child: Text(label, overflow: TextOverflow.ellipsis, style: ts(14, w: w8, color: fg))),
          ],
        ),
      ),
    ),
  );
}

/// Opens the call, asking who to call when the rider has an Express recipient too.
Future<void> startCall(BuildContext context, Order o, ChatSide me, {bool withRecipient = false, bool fromChat = false}) async {
  if (!chatHub.canWrite(o, me)) {
    snack(context, 'Calls are closed for this order.');
    return;
  }
  if (!_talks(me)) {
    snack(context, 'Calls are made on the FOH phone.');
    return;
  }
  final other = chatHub.counterpart(o, me);
  var target = sideName(o, other);
  var role = _roleOf(o, other);
  if (withRecipient && o.isParcel) {
    final pick = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Who do you want to call?', style: ts(16, w: w8)),
              const SizedBox(height: 4),
              Text('Both calls go through Byahe365. Numbers stay hidden.', style: ts(12, color: BColors.s500)),
              const SizedBox(height: 12),
              for (final (i, n, r) in [(0, customerName(o), 'Sender'), (1, o.parcel!.recipient, 'Recipient')])
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Initials(n.substring(0, 1), size: 36),
                  title: Text(n, style: ts(14, w: w8)),
                  subtitle: Text(r, style: ts(12, color: BColors.s500)),
                  trailing: fa(FA.phone, size: 14, color: BColors.green),
                  onTap: () => Navigator.of(c).pop(i),
                ),
            ],
          ),
        ),
      ),
    );
    if (pick == null) return;
    if (pick == 1) {
      target = o.parcel!.recipient;
      role = 'Recipient';
    }
  }
  if (!context.mounted) return;
  final next = await Navigator.of(context).push<String>(instant(CallPage(o, me, target, role)));
  if (next == 'chat' && !fromChat && context.mounted) await Navigator.of(context).push(instant(ChatPage(o, me)));
}

/// In-app voice call (simulated). Numbers are never shown: in the real app the
/// call goes through a calling service with a masked or VoIP line.
class CallPage extends StatefulWidget {
  final Order order;
  final ChatSide me;
  final String name, role;

  /// Override the time gate and skip the chat log, e.g. a shop calling the customer about a missing item.
  final bool Function()? gate;
  const CallPage(this.order, this.me, this.name, this.role, {super.key, this.gate});
  @override
  State<CallPage> createState() => _CallPageState();
}

class _CallPageState extends State<CallPage> {
  bool connected = false, mute = false, speaker = false;
  int secs = 0;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        if (!connected && _t!.tick >= 2) connected = true;
        if (connected) secs++;
        // The gate also ends a call: if the order finishes or is handed off, hang up.
        if (!(widget.gate?.call() ?? chatHub.canWrite(widget.order, widget.me))) {
          _end();
          return;
        }
      });
    });
  }

  void _end([String? next]) {
    if (_t == null) return;
    _t?.cancel();
    _t = null;
    if (widget.gate == null) chatHub.logCall(widget.order, widget.me, connected ? secs : 0, to: widget.name);
    Navigator.of(context).pop(next);
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [BColors.greenDark, BColors.sidebarEnd]),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 32),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(color: const Color(0x1AFFFFFF), borderRadius: BorderRadius.circular(999)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    fa(FA.lock, size: 10, color: const Color(0xCCFFFFFF)),
                    const SizedBox(width: 6),
                    Text('Byahe365 call · number hidden', style: ts(11, w: w7, color: const Color(0xCCFFFFFF))),
                  ],
                ),
              ),
              const Spacer(),
              Initials(widget.name.substring(0, 1), size: 104, color: BColors.greenLight),
              const SizedBox(height: 18),
              Text(widget.name, textAlign: TextAlign.center, style: ts(26, w: w8, color: Colors.white)),
              const SizedBox(height: 4),
              Text('${widget.role} · #${widget.order.code}', textAlign: TextAlign.center, style: ts(13, color: const Color(0xB3FFFFFF))),
              const SizedBox(height: 14),
              Text(connected ? _dur(secs) : 'Calling…', style: ts(18, w: w7, color: connected ? Colors.white : BColors.orange)),
              const Spacer(flex: 2),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _round(mute ? FA.microphoneSlash : FA.microphone, mute ? 'Unmute' : 'Mute', mute, () => setState(() => mute = !mute)),
                  _round(FA.volumeHigh, 'Speaker', speaker, () => setState(() => speaker = !speaker)),
                  if (widget.gate == null) _round(FA.solidComments, 'Chat', false, () => _end('chat')),
                ],
              ),
              const SizedBox(height: 28),
              GestureDetector(
                onTap: _end,
                child: Container(
                  width: 72,
                  height: 72,
                  decoration: const BoxDecoration(color: Color(0xFFEF4444), shape: BoxShape.circle),
                  alignment: Alignment.center,
                  child: Transform.rotate(angle: 2.36, child: fa(FA.phone, size: 26, color: Colors.white)),
                ),
              ),
              const SizedBox(height: 8),
              Text('End', style: ts(12, w: w7, color: const Color(0xB3FFFFFF))),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _round(FaIconData icon, String label, bool on, VoidCallback onTap) => GestureDetector(
    onTap: onTap,
    child: Column(
      children: [
        Container(
          width: 60,
          height: 60,
          decoration: BoxDecoration(color: on ? Colors.white : const Color(0x26FFFFFF), shape: BoxShape.circle),
          alignment: Alignment.center,
          child: fa(icon, size: 20, color: on ? BColors.greenDark : Colors.white),
        ),
        const SizedBox(height: 6),
        Text(label, style: ts(12, w: w6, color: const Color(0xCCFFFFFF))),
      ],
    ),
  );
}

/// The order's conversation. Same page for customer, merchant and rider; [me] decides what is shown.
class ChatPage extends StatefulWidget {
  final Order order;
  final ChatSide me;
  const ChatPage(this.order, this.me, {super.key});
  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  Timer? _gate;

  @override
  void initState() {
    super.initState();
    // Re-check the time gate every second: the order can move on while the chat is open.
    _gate = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _gate?.cancel();
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _send([String? quick]) {
    chatHub.send(widget.order, widget.me, quick ?? _text.text);
    _text.clear();
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    final me = widget.me;
    return Scaffold(
      backgroundColor: BColors.s50,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: chatHub,
          builder: (context, _) {
            final g = chatHub.gate(o, me);
            final open = g == ChatGate.open;
            final talks = _talks(me);
            final other = chatHub.counterpart(o, me);
            final msgs = chatHub.visible(o, me);
            chatHub.markSeen(o, me);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
            });
            final quick = switch (me) {
              ChatSide.customer => other == ChatSide.merchant
                  ? const ['Pwede pong extra rice?', 'Gaano pa po katagal?', 'Salamat po!']
                  : const ['Nasa gate po ako', 'Pakitawag na lang po pagdating', 'Salamat po!'],
              ChatSide.merchant => const ['Noted po!', 'Ready na po in 10 minutes', 'Salamat po sa order!'],
              _ => const ['Papunta na po ako', 'Nandito na po ako sa labas', 'Hindi ko po makita ang address'],
            };
            final askProof = me == ChatSide.customer && o.depositState == DepositState.waiting && !_finished(o);
            final ticket = me == ChatSide.customer && o.status == OrderStatus.cancelled && o.depositState == DepositState.confirmed;
            return Column(
              children: [
                PageHead(
                  sideName(o, other),
                  sub: '${_roleOf(o, other)} · #${o.code}',
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (talks)
                        IconButton(
                          tooltip: open ? 'Call' : 'Calls closed',
                          onPressed: open ? () => startCall(context, o, me, withRecipient: me == ChatSide.rider, fromChat: true) : null,
                          icon: fa(FA.phone, size: 16, color: open ? BColors.green : BColors.s300),
                        ),
                      IconButton(
                        tooltip: 'Report',
                        onPressed: () => showReportSheet(context, o, me),
                        icon: fa(FA.solidFlag, size: 15, color: _red),
                      ),
                    ],
                  ),
                ),
                _gateBar(o, g, me, talks),
                Expanded(
                  child: ListView(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
                    children: [
                      for (var i = 0; i < msgs.length; i++)
                        ChatBubble(o, msgs[i], me, showName: me == ChatSide.customer && msgs[i].side != me && (i == 0 || msgs[i - 1].side != msgs[i].side)),
                      if (chatHub.thread(o).typing && open) _typing(sideName(o, other)),
                    ],
                  ),
                ),
                if (askProof)
                  Container(
                    color: const Color(0xFFFFF7ED),
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Deposit ${peso(o.deposit)} · order cancels in ${mmss(chatHub.depositTimeLeft(o))} (demo time)',
                          style: ts(12, w: w7, color: const Color(0xFF9A3412)),
                        ),
                        const SizedBox(height: 8),
                        GreenButton('Add proof of deposit', icon: FA.receipt, color: BColors.orangeDeep, height: 44, onTap: () => showProofSheet(context, o)),
                      ],
                    ),
                  ),
                if (ticket)
                  Container(
                    color: Colors.white,
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                    child: chatHub.ticketFor(o) == null
                        ? GreenButton('File a ticket for my ${peso(o.deposit)} deposit', icon: FA.ticket, color: _red, height: 46, onTap: () => showTicketSheet(context, o))
                        : Text('Ticket ${chatHub.ticketFor(o)!.id} is with Byahe365 customer support.', textAlign: TextAlign.center, style: ts(13, w: w7, color: BColors.s600)),
                  ),
                if (open && talks) ...[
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
                              label: Text(q, style: ts(12, w: w6, color: BColors.greenDark)),
                              backgroundColor: BColors.mint,
                              side: BorderSide.none,
                              onPressed: () => _send(q),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Container(
                    color: Colors.white,
                    padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _text,
                            onSubmitted: (_) => _send(),
                            style: ts(14),
                            decoration: InputDecoration(
                              hintText: 'Message ${sideName(o, other)}',
                              hintStyle: ts(14, color: BColors.s400),
                              isDense: true,
                              filled: true,
                              fillColor: BColors.s50,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
                              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
                              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: const BorderSide(color: BColors.green)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton.filled(
                          style: IconButton.styleFrom(backgroundColor: BColors.green),
                          onPressed: _send,
                          icon: fa(FA.solidPaperPlane, size: 15, color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                ] else if (!open && !ticket && g == ChatGate.closed)
                  Container(
                    color: Colors.white,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                    child: GreenButton('Report a problem with this order', icon: FA.solidFlag, color: _red, onTap: () => showReportSheet(context, o, me)),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _gateBar(Order o, ChatGate g, ChatSide me, bool talks) {
    final t = chatHub.thread(o);
    final (bg, fg, icon, text) = switch (g) {
      ChatGate.open when !talks => (
        const Color(0xFFEFF6FF),
        BColors.blue,
        FA.eye,
        'POS mode: read only. FOH sends messages and makes calls. You can still confirm deposits.',
      ),
      ChatGate.open => (
        const Color(0xFFF0FDF4),
        const Color(0xFF166534),
        FA.lockOpen,
        me == ChatSide.merchant
            ? 'Open until the rider picks up the order. Then the chat moves to the rider.'
            : 'Open while the order is ongoing. Closes automatically on delivery.',
      ),
      ChatGate.readOnly => (
        const Color(0xFFF2F4F7),
        BColors.s600,
        FA.lock,
        'Handed off to the rider. Your part of the chat is read only.',
      ),
      ChatGate.notYet => (
        const Color(0xFFF2F4F7),
        BColors.s600,
        FA.solidClock,
        'Opens when you pick up the order.',
      ),
      ChatGate.closed => (
        const Color(0xFFF2F4F7),
        BColors.s600,
        FA.lock,
        'Closed${t.closedAt == null ? '' : ' at ${_hm(t.closedAt!)}'} when the order ended. You can still read it and report.',
      ),
    };
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: bg,
      child: Row(
        children: [
          fa(icon, size: 12, color: fg),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: ts(12, w: w6, color: fg))),
        ],
      ),
    );
  }

  Widget _typing(String who) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Text('$who is typing…', style: ts(12, color: BColors.s400, style: FontStyle.italic)),
  );
}

bool _finished(Order o) => o.status == OrderStatus.delivered || o.status == OrderStatus.cancelled;

/// One message. Deposit requests show the merchant's QR; proofs show Confirm buttons to the merchant.
class ChatBubble extends StatelessWidget {
  final Order o;
  final ChatMsg m;
  final ChatSide me;
  final bool showName;
  const ChatBubble(this.o, this.m, this.me, {super.key, this.showName = false});

  @override
  Widget build(BuildContext context) {
    if (m.side == ChatSide.system) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(color: m.kind == MsgKind.notice ? BColors.mint : BColors.s100, borderRadius: BorderRadius.circular(10)),
            child: Text(m.text, textAlign: TextAlign.center, style: ts(11, w: w6, color: m.kind == MsgKind.notice ? BColors.greenDark : BColors.s600)),
          ),
        ),
      );
    }
    final mine = m.side == me;
    final call = m.kind == MsgKind.call;
    final card = m.kind == MsgKind.depositRequest || m.kind == MsgKind.proof;
    final reminder = m.kind == MsgKind.reminder;
    final fill = call || card ? Colors.white : (reminder ? const Color(0xFFFFF7ED) : (mine ? BColors.green : Colors.white));
    final body = switch (m.kind) {
      MsgKind.depositRequest => _depositCard(context),
      MsgKind.proof => _proofCard(context),
      MsgKind.call => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          fa(m.callSecs == 0 ? FA.phoneSlash : FA.phone, size: 12, color: m.callSecs == 0 ? const Color(0xFFDC2626) : BColors.green),
          const SizedBox(width: 8),
          Flexible(child: Text(m.callSecs == 0 ? m.text : '${m.text} · ${_dur(m.callSecs!)}', style: ts(13, w: w7))),
        ],
      ),
      _ => Text(m.text, style: ts(14, color: reminder ? const Color(0xFF9A3412) : (mine ? Colors.white : BColors.s900))),
    };
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Column(
        crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          if (showName)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 4, bottom: 2),
              child: Text(sideName(o, m.side), style: ts(11, w: w7, color: m.side == ChatSide.merchant ? BColors.orangeText : BColors.green)),
            ),
          Container(
            constraints: BoxConstraints(maxWidth: card ? 290 : 280),
            margin: const EdgeInsets.symmetric(vertical: 3),
            padding: const EdgeInsets.fromLTRB(12, 9, 12, 7),
            decoration: BoxDecoration(
              color: fill,
              border: call || card || !mine || reminder ? Border.all(color: reminder ? const Color(0xFFFED7AA) : BColors.s200) : null,
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(16),
                topRight: const Radius.circular(16),
                bottomLeft: Radius.circular(mine ? 16 : 4),
                bottomRight: Radius.circular(mine ? 4 : 16),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                body,
                const SizedBox(height: 3),
                Text(_hm(m.at), style: ts(10, color: mine && fill == BColors.green ? const Color(0xB3FFFFFF) : BColors.s400)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _depositCard(BuildContext context) {
    final s = settingsOf(o.restaurant);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            fa(FA.triangleExclamation, size: 13, color: BColors.orangeText),
            const SizedBox(width: 6),
            Expanded(child: Text('Large order deposit', style: ts(13, w: w9, color: BColors.orangeText))),
            Text(peso(m.amount ?? 0), style: ts(15, w: w9)),
          ],
        ),
        const SizedBox(height: 8),
        Text(m.text, style: ts(12.5, color: BColors.s700, h: 1.45)),
        const SizedBox(height: 10),
        Center(child: DepositQr(o.restaurant, size: 150)),
        const SizedBox(height: 6),
        Text('${s.channel.label} · ${s.accountName.isEmpty ? o.restaurant.name : s.accountName}', textAlign: TextAlign.center, style: ts(12, w: w8)),
        Text('Merchant Official Payment Deposit Account', textAlign: TextAlign.center, style: ts(10, color: BColors.s500)),
        if (me == ChatSide.customer && o.depositState == DepositState.waiting) ...[
          const SizedBox(height: 10),
          GreenButton('Add proof of deposit', icon: FA.receipt, color: BColors.orangeDeep, height: 40, onTap: () => showProofSheet(context, o)),
        ],
      ],
    );
  }

  Widget _proofCard(BuildContext context) {
    final pending = o.depositState == DepositState.proofSent && identical(_lastProof(o), m);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            fa(FA.receipt, size: 13, color: BColors.green),
            const SizedBox(width: 6),
            Expanded(child: Text('Proof of deposit', style: ts(13, w: w9))),
            Text(peso(m.amount ?? 0), style: ts(14, w: w9, color: BColors.green)),
          ],
        ),
        const SizedBox(height: 8),
        const ReceiptThumb(),
        if ((m.ref ?? '').isNotEmpty) ...[
          const SizedBox(height: 6),
          Text('Ref. no. ${m.ref}', style: ts(12, w: w7, color: BColors.s700)),
        ],
        if (pending && me == ChatSide.merchant) ...[
          const SizedBox(height: 10),
          DepositVerifyButtons(o),
        ] else if (pending) ...[
          const SizedBox(height: 6),
          Text('Waiting for the shop to confirm…', style: ts(11, w: w7, color: BColors.orangeText)),
        ],
      ],
    );
  }
}

ChatMsg? _lastProof(Order o) => chatHub.thread(o).msgs.lastWhere((m) => m.kind == MsgKind.proof, orElse: () => ChatMsg(ChatSide.system, '', DateTime(0)));

/// Confirm / Not received, for FOH or POS.
class DepositVerifyButtons extends StatelessWidget {
  final Order o;
  const DepositVerifyButtons(this.o, {super.key});
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: OutlinedButton(
          style: OutlinedButton.styleFrom(
            foregroundColor: _red,
            side: const BorderSide(color: Color(0xFFFDA29B)),
            padding: const EdgeInsets.symmetric(vertical: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          onPressed: () => chatHub.rejectProof(o),
          child: Text('Not received', style: ts(12, w: w8, color: _red)),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: BColors.green,
            padding: const EdgeInsets.symmetric(vertical: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          onPressed: () {
            chatHub.confirmDeposit(o);
            snack(context, 'Deposit ${peso(o.deposit)} confirmed. Cash at delivery: ${peso(o.cashAtDrop)}.');
          },
          child: Text('Confirm deposit', style: ts(12, w: w8, color: Colors.white)),
        ),
      ),
    ],
  );
}

/// Sample QR drawing. The real app shows the QR image the merchant uploaded.
class DepositQr extends StatelessWidget {
  final Restaurant r;
  final double size;
  const DepositQr(this.r, {super.key, this.size = 140});
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    padding: const EdgeInsets.all(8),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: BColors.s200)),
    child: CustomPaint(painter: _QrPainter(r.id.hashCode)),
  );
}

class _QrPainter extends CustomPainter {
  final int seed;
  _QrPainter(this.seed);
  @override
  void paint(Canvas canvas, Size s) {
    const n = 25;
    final c = s.width / n;
    final p = Paint()..color = BColors.ink;
    var x = seed & 0x7fffffff;
    bool finder(int i, int j) {
      bool box(int a, int b) => i >= a && i < a + 7 && j >= b && j < b + 7;
      return box(0, 0) || box(n - 7, 0) || box(0, n - 7);
    }

    for (var i = 0; i < n; i++) {
      for (var j = 0; j < n; j++) {
        if (finder(i, j)) continue;
        x = (x * 1103515245 + 12345) & 0x7fffffff;
        if (x % 100 < 47) canvas.drawRect(Rect.fromLTWH(i * c, j * c, c, c), p);
      }
    }
    for (final (a, b) in [(0, 0), (n - 7, 0), (0, n - 7)]) {
      canvas.drawRect(Rect.fromLTWH(a * c, b * c, 7 * c, 7 * c), p);
      canvas.drawRect(Rect.fromLTWH((a + 1) * c, (b + 1) * c, 5 * c, 5 * c), Paint()..color = Colors.white);
      canvas.drawRect(Rect.fromLTWH((a + 2) * c, (b + 2) * c, 3 * c, 3 * c), p);
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.seed != seed;
}

/// Sample screenshot of a payment receipt.
class ReceiptThumb extends StatelessWidget {
  const ReceiptThumb({super.key});
  @override
  Widget build(BuildContext context) => Container(
    height: 92,
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      gradient: const LinearGradient(colors: [Color(0xFF0B5CD6), Color(0xFF2F80ED)]),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Sent via e-wallet', style: ts(10, w: w7, color: const Color(0xCCFFFFFF))),
        const Spacer(),
        Row(
          children: [
            fa(FA.solidCircleCheck, size: 14, color: Colors.white),
            const SizedBox(width: 6),
            Text('Payment successful', style: ts(13, w: w8, color: Colors.white)),
          ],
        ),
        Text('Screenshot (sample)', style: ts(10, color: const Color(0xB3FFFFFF))),
      ],
    ),
  );
}

/// Customer: upload a screenshot of the deposit and the reference number.
Future<void> showProofSheet(BuildContext context, Order o) async {
  final ref = TextEditingController();
  var picked = false;
  final sent = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (c) => StatefulBuilder(
      builder: (c, set) => Padding(
        padding: EdgeInsets.fromLTRB(20, 18, 20, 16 + MediaQuery.viewInsetsOf(c).bottom),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Add proof of deposit', style: ts(17, w: w8)),
              const SizedBox(height: 4),
              Text('Deposit ${peso(o.deposit)} to ${o.restaurant.name}. The shop checks its account, then confirms.', style: ts(13, color: BColors.s500)),
              const SizedBox(height: 14),
              GestureDetector(
                onTap: () => set(() => picked = true),
                child: picked
                    ? const ReceiptThumb()
                    : Container(
                        height: 92,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: BColors.s50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: BColors.s300),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            fa(FA.solidImage, size: 20, color: BColors.s400),
                            const SizedBox(height: 6),
                            Text('Tap to upload screenshot', style: ts(13, w: w7, color: BColors.s600)),
                          ],
                        ),
                      ),
              ),
              const SizedBox(height: 12),
              Field(label: 'Reference number', hint: 'From your GCash / Maya / bank receipt', controller: ref),
              const SizedBox(height: 14),
              GreenButton(
                'Send proof',
                color: picked ? BColors.green : BColors.s300,
                onTap: picked ? () => Navigator.of(c).pop(true) : null,
              ),
            ],
          ),
        ),
      ),
    ),
  );
  if (sent == true) {
    chatHub.uploadProof(o, ref.text);
    if (context.mounted) snack(context, 'Proof sent. The shop will confirm your deposit.');
  }
}

/// Customer: ask Byahe365 CSR to resolve a deposit refund after the shop cancelled.
Future<void> showTicketSheet(BuildContext context, Order o) async {
  final details = TextEditingController();
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (c) => Padding(
      padding: EdgeInsets.fromLTRB(20, 18, 20, 16 + MediaQuery.viewInsetsOf(c).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              fa(FA.ticket, size: 16, color: _red),
              const SizedBox(width: 10),
              Expanded(child: Text('File a ticket', style: ts(17, w: w8))),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${o.restaurant.name} cancelled order #${o.code} after your ${peso(o.deposit)} deposit. Byahe365 customer support (CSR) will resolve your refund.',
            style: ts(13, color: BColors.s500, h: 1.4),
          ),
          const SizedBox(height: 12),
          Field(label: 'Details (optional)', hint: 'Anything CSR should know', lines: 3, controller: details),
          const SizedBox(height: 10),
          Text('Your proof of deposit and the chat are attached.', style: ts(12, color: BColors.s600)),
          const SizedBox(height: 14),
          GreenButton('Send ticket', color: _red, onTap: () => Navigator.of(c).pop(true)),
        ],
      ),
    ),
  );
  if (ok == true) {
    final r = chatHub.fileTicket(o, details.text);
    if (context.mounted) snack(context, 'Ticket ${r.id} sent. CSR usually replies within 24 hours.');
  }
}

/// Report a suspicious person or a complaint. Works during and after the order;
/// the conversation is attached automatically so the safety team can review it.
Future<void> showReportSheet(BuildContext context, Order o, ChatSide me) async {
  final about = sideName(o, chatHub.counterpart(o, me));
  final reasons = switch (me) {
    ChatSide.customer => ReportReason.values.where((r) => r != ReportReason.depositRefund).toList(),
    _ => ReportReason.values.where((r) => r != ReportReason.unsafeDriving && r != ReportReason.itemProblem && r != ReportReason.depositRefund).toList(),
  };
  ReportReason? pick;
  final details = TextEditingController();
  final sent = await showModalBottomSheet<ChatReport>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (c) => StatefulBuilder(
      builder: (c, set) => Padding(
        padding: EdgeInsets.fromLTRB(20, 18, 20, 16 + MediaQuery.viewInsetsOf(c).bottom),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  fa(FA.solidFlag, size: 16, color: _red),
                  const SizedBox(width: 10),
                  Expanded(child: Text('Report $about', style: ts(17, w: w8))),
                ],
              ),
              const SizedBox(height: 4),
              Text('Order #${o.code}. Tell us what happened.', style: ts(13, color: BColors.s500)),
              const SizedBox(height: 14),
              for (final r in reasons)
                GestureDetector(
                  onTap: () => set(() => pick = r),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: pick == r ? const Color(0xFFFEF3F2) : Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: pick == r ? const Color(0xFFFDA29B) : BColors.s200),
                    ),
                    child: Row(
                      children: [
                        Expanded(child: Text(r.label, style: ts(14, w: w6))),
                        fa(pick == r ? FA.solidCircleDot : FA.circle, size: 15, color: pick == r ? _red : BColors.s300),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 6),
              Field(label: 'Details (optional)', hint: 'What happened, when, anything we should know', lines: 3, controller: details),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: BColors.s50, borderRadius: BorderRadius.circular(12)),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    fa(FA.paperclip, size: 13, color: BColors.s500),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'The conversation for this order (${chatHub.visible(o, me).where((m) => m.side != ChatSide.system).length} messages and calls) is attached so our safety team can review it. $about is not notified about this report.',
                        style: ts(12, color: BColors.s600, h: 1.45),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              GreenButton(
                'Send report',
                color: pick == null ? BColors.s300 : _red,
                onTap: pick == null ? null : () => Navigator.of(c).pop(chatHub.report(o, me, pick!, details.text)),
              ),
              const SizedBox(height: 6),
              Text('In danger right now? Call 911.', textAlign: TextAlign.center, style: ts(12, w: w7, color: BColors.s500)),
            ],
          ),
        ),
      ),
    ),
  );
  if (sent != null && context.mounted) snack(context, 'Report ${sent.id} sent. Our safety team reviews reports within 24 hours.');
}
