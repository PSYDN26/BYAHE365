import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../data/chat.dart';
import '../data/mock.dart';
import 'ui.dart';

String _hm(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  return '$h:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'AM' : 'PM'}';
}

String _dur(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';

/// Chat + Call buttons for an order card. While the order is ongoing they open
/// the chat and the in-app call; after it ends they turn into "View chat · Report".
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
      final open = chatHub.isOpen(order);
      final t = chatHub.thread(order);
      final unread = t.unread(me);
      if (!open) {
        return Row(
          children: [
            Expanded(
              child: _btn(FA.solidComments, 'View chat', BColors.s700, BColors.s100, () => Navigator.of(context).push(instant(ChatPage(order, me)))),
            ),
            const SizedBox(width: 8),
            Expanded(child: _btn(FA.solidFlag, 'Report', const Color(0xFFB42318), const Color(0xFFFEF3F2), () => showReportSheet(context, order, me))),
          ],
        );
      }
      return Row(
        children: [
          Expanded(
            child: _btn(
              FA.solidComments,
              unread > 0 ? 'Chat ($unread)' : 'Chat',
              BColors.green,
              BColors.mint,
              () => Navigator.of(context).push(instant(ChatPage(order, me))),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(child: _btn(FA.phone, 'Call', Colors.white, BColors.green, () => startCall(context, order, me, withRecipient: withRecipient))),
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
            Text(label, style: ts(14, w: w8, color: fg)),
          ],
        ),
      ),
    ),
  );
}

/// Opens the call, asking who to call when the rider has an Express recipient too.
Future<void> startCall(BuildContext context, Order o, ChatSide me, {bool withRecipient = false, bool fromChat = false}) async {
  if (!chatHub.isOpen(o)) {
    snack(context, 'Calls are closed. This order has ended.');
    return;
  }
  var target = me == ChatSide.customer ? riderName(o) : customerName(o);
  var role = me == ChatSide.customer ? 'Your rider' : (o.isParcel ? 'Sender' : 'Customer');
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

  /// Override the time gate and skip the rider chat log, e.g. a shop calling the customer about a missing item.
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
        // The gate also ends a call: if the order finishes, hang up.
        if (!(widget.gate?.call() ?? chatHub.isOpen(widget.order))) {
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
              Text(widget.name, style: ts(26, w: w8, color: Colors.white)),
              const SizedBox(height: 4),
              Text('${widget.role} · #${widget.order.code}', style: ts(13, color: const Color(0xB3FFFFFF))),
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

/// The order's conversation. Same page for customer and rider; [me] decides which side is "mine".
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
    // Re-check the time gate every second: the order can finish while the chat is open.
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
    final other = me == ChatSide.customer ? riderName(o) : customerName(o);
    final quick = me == ChatSide.customer
        ? const ['Nasa gate po ako', 'Pakitawag na lang po pagdating', 'Salamat po!']
        : const ['Papunta na po ako', 'Nandito na po ako sa labas', 'Hindi ko po makita ang address'];
    return Scaffold(
      backgroundColor: BColors.s50,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: chatHub,
          builder: (context, _) {
            final t = chatHub.thread(o);
            final open = chatHub.isOpen(o);
            t.seen[me] = t.msgs.length;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
            });
            return Column(
              children: [
                PageHead(
                  other,
                  sub: '${me == ChatSide.customer ? 'Your rider' : (o.isParcel ? 'Sender' : 'Customer')} · #${o.code}',
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: open ? 'Call' : 'Calls closed',
                        onPressed: open ? () => startCall(context, o, me, withRecipient: me == ChatSide.rider, fromChat: true) : null,
                        icon: fa(FA.phone, size: 16, color: open ? BColors.green : BColors.s300),
                      ),
                      IconButton(
                        tooltip: 'Report',
                        onPressed: () => showReportSheet(context, o, me),
                        icon: fa(FA.solidFlag, size: 15, color: const Color(0xFFB42318)),
                      ),
                    ],
                  ),
                ),
                _gateBar(open, t),
                Expanded(
                  child: ListView(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
                    children: [
                      for (final m in t.msgs) _bubble(m, me),
                      if (t.typing) _typing(other),
                    ],
                  ),
                ),
                if (open) ...[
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
                              hintText: 'Message $other',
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
                ] else
                  Container(
                    color: Colors.white,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                    child: GreenButton(
                      'Report a problem with this order',
                      icon: FA.solidFlag,
                      color: const Color(0xFFB42318),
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

  Widget _gateBar(bool open, ChatThread t) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    color: open ? const Color(0xFFF0FDF4) : const Color(0xFFF2F4F7),
    child: Row(
      children: [
        fa(open ? FA.lockOpen : FA.lock, size: 12, color: open ? const Color(0xFF16A34A) : BColors.s500),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            open
                ? 'Open while the order is ongoing. Closes automatically on delivery.'
                : 'Closed${t.closedAt == null ? '' : ' at ${_hm(t.closedAt!)}'} when the order ended. You can still read it and report.',
            style: ts(12, w: w6, color: open ? const Color(0xFF166534) : BColors.s600),
          ),
        ),
      ],
    ),
  );

  Widget _typing(String who) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Text('$who is typing…', style: ts(12, color: BColors.s400, style: FontStyle.italic)),
  );
}

Widget _bubble(ChatMsg m, ChatSide me) {
  if (m.side == ChatSide.system) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(color: BColors.s100, borderRadius: BorderRadius.circular(10)),
          child: Text(m.text, textAlign: TextAlign.center, style: ts(11, w: w6, color: BColors.s600)),
        ),
      ),
    );
  }
  final mine = m.side == me;
  final call = m.callSecs != null;
  return Align(
    alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
    child: Container(
      constraints: const BoxConstraints(maxWidth: 280),
      margin: const EdgeInsets.symmetric(vertical: 3),
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 7),
      decoration: BoxDecoration(
        color: call ? Colors.white : (mine ? BColors.green : Colors.white),
        border: call || !mine ? Border.all(color: BColors.s200) : null,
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
          if (call)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                fa(m.callSecs == 0 ? FA.phoneSlash : FA.phone, size: 12, color: m.callSecs == 0 ? const Color(0xFFDC2626) : BColors.green),
                const SizedBox(width: 8),
                Flexible(child: Text(m.callSecs == 0 ? m.text : '${m.text} · ${_dur(m.callSecs!)}', style: ts(13, w: w7))),
              ],
            )
          else
            Text(m.text, style: ts(14, color: mine ? Colors.white : BColors.s900)),
          const SizedBox(height: 3),
          Text(_hm(m.at), style: ts(10, color: mine && !call ? const Color(0xB3FFFFFF) : BColors.s400)),
        ],
      ),
    ),
  );
}

/// Report a suspicious person or a complaint. Works during and after the order;
/// the conversation is attached automatically so the safety team can review it.
Future<void> showReportSheet(BuildContext context, Order o, ChatSide me) async {
  final about = me == ChatSide.customer ? riderName(o) : customerName(o);
  final reasons = me == ChatSide.customer
      ? ReportReason.values
      : ReportReason.values.where((r) => r != ReportReason.unsafeDriving && r != ReportReason.itemProblem).toList();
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
                  fa(FA.solidFlag, size: 16, color: const Color(0xFFB42318)),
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
                        fa(pick == r ? FA.solidCircleDot : FA.circle, size: 15, color: pick == r ? const Color(0xFFB42318) : BColors.s300),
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
                        'The conversation for this order (${chatHub.thread(o).msgs.where((m) => m.side != ChatSide.system).length} messages and calls) is attached so our safety team can review it. $about is not notified about this report.',
                        style: ts(12, color: BColors.s600, h: 1.45),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              GreenButton(
                'Send report',
                color: pick == null ? BColors.s300 : const Color(0xFFB42318),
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
