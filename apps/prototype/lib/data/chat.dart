import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import 'mock.dart';
import 'store.dart';

// One chat thread per order, with a hand-off. SAMPLE data and a fake "other
// side" that answers, so the prototype can be tried alone.
//
// Food / Pasalubong: merchant <-> customer from order placed until the rider
// picks up (hand-off). Then rider <-> customer. The merchant keeps a read-only
// view of its part. The rider sees only its own part. The customer sees all.
// Express (no merchant): rider <-> customer from "rider assigned".
// Delivered or cancelled: closed for everyone. Read and report only.

enum ChatSide { customer, rider, merchant, system }

/// Which part of the thread a message belongs to.
enum ChatStage { merchant, rider }

enum MsgKind { text, call, depositRequest, proof, reminder, notice }

class ChatMsg {
  final ChatSide side;
  final String text;
  final DateTime at;
  final ChatStage stage;
  final MsgKind kind;

  /// Call log line: how long the call lasted (0 = missed / cancelled).
  final int? callSecs;

  /// Deposit amount (deposit request) or reference number (proof).
  final double? amount;
  final String? ref;
  ChatMsg(this.side, this.text, this.at, {this.callSecs, this.stage = ChatStage.rider, this.kind = MsgKind.text, this.amount, this.ref});
}

enum ChatGate { notYet, open, readOnly, closed }

class ChatThread {
  final String code;
  final msgs = <ChatMsg>[];
  DateTime? closedAt;
  bool handedOff = false;
  bool typing = false;

  /// How many messages each side has seen, for the unread count on the Chat button.
  final seen = {ChatSide.customer: 0, ChatSide.rider: 0, ChatSide.merchant: 0};
  ChatThread(this.code);
}

enum ReportReason { suspicious, harassment, offAppPayment, unsafeDriving, itemProblem, noShow, depositRefund, other }

extension ReportReasonX on ReportReason {
  String get label => const {
    ReportReason.suspicious: 'Suspicious behaviour',
    ReportReason.harassment: 'Rude or harassing messages',
    ReportReason.offAppPayment: 'Asked to pay outside the app',
    ReportReason.unsafeDriving: 'Unsafe driving',
    ReportReason.itemProblem: 'Wrong, missing or damaged item',
    ReportReason.noShow: 'Did not show up / not reachable',
    ReportReason.depositRefund: 'Deposit refund',
    ReportReason.other: 'Other complaint',
  }[this]!;
}

enum ReportStatus { open, reviewed, dismissed }

/// A report from the chat, or a ticket for the Byahe365 CSR (deposit refund).
class ChatReport {
  final String id, orderCode, byName, aboutName;
  final ChatSide by;
  final ReportReason reason;
  final String details;

  /// Copy of the conversation at the moment of reporting, so it can't be edited later.
  final List<ChatMsg> transcript;
  final DateTime at;
  final double? amount;
  ReportStatus status = ReportStatus.open;
  String? note;
  bool get isTicket => reason == ReportReason.depositRefund;
  ChatReport(this.id, this.orderCode, this.by, this.byName, this.aboutName, this.reason, this.details, this.transcript, this.at, {this.amount});
}

String customerName(Order o) => o.customer == 'You' ? 'Juan D.' : o.customer;
String riderName(Order o) => o.rider ?? 'Rider';
String sideName(Order o, ChatSide s) => switch (s) {
  ChatSide.customer => customerName(o),
  ChatSide.rider => riderName(o),
  ChatSide.merchant => o.restaurant.name,
  ChatSide.system => 'Byahe365',
};

bool _finished(Order o) => o.status == OrderStatus.delivered || o.status == OrderStatus.cancelled;
bool _handOffDone(Order o) => o.status == OrderStatus.pickedUp || o.status == OrderStatus.delivered;

class ChatHub extends ChangeNotifier {
  final _threads = <String, ChatThread>{};
  final reports = <ChatReport>[];
  int _nextReport = 1004, _nextTicket = 2001;
  Timer? _clock;

  /// Orders waiting for a deposit. The clock sends reminders and cancels at 30 minutes.
  final _depositWatch = <Order>{};

  ChatHub() {
    _clock = Timer.periodic(const Duration(seconds: 1), (_) => _tickDeposits());
  }

  /// Who the [me] side talks to right now.
  ChatSide counterpart(Order o, ChatSide me) {
    if (me != ChatSide.customer) return ChatSide.customer;
    if (o.isParcel) return ChatSide.rider;
    return thread(o).handedOff || _handOffDone(o) ? ChatSide.rider : ChatSide.merchant;
  }

  /// The time gate, per side.
  ChatGate gate(Order o, ChatSide me) {
    if (_finished(o)) return ChatGate.closed;
    switch (me) {
      case ChatSide.customer:
        if (o.isParcel) return o.rider == null ? ChatGate.notYet : ChatGate.open;
        return ChatGate.open;
      case ChatSide.merchant:
        if (o.isParcel) return ChatGate.closed;
        return _handOffDone(o) ? ChatGate.readOnly : ChatGate.open;
      case ChatSide.rider:
        if (o.isParcel) return o.rider == null ? ChatGate.notYet : ChatGate.open;
        return _handOffDone(o) ? ChatGate.open : ChatGate.notYet;
      case ChatSide.system:
        return ChatGate.closed;
    }
  }

  bool canWrite(Order o, ChatSide me) => gate(o, me) == ChatGate.open;

  ChatThread thread(Order o) {
    final t = _threads.putIfAbsent(o.code, () => _start(o));
    _sync(o, t);
    return t;
  }

  /// Messages [me] may see. The rider never sees the merchant part.
  List<ChatMsg> visible(Order o, ChatSide me) {
    final all = thread(o).msgs;
    return switch (me) {
      ChatSide.rider => all.where((m) => m.stage == ChatStage.rider).toList(),
      ChatSide.merchant => all.where((m) => m.stage == ChatStage.merchant).toList(),
      _ => all,
    };
  }

  int unread(Order o, ChatSide me) {
    final v = visible(o, me);
    return v.skip(thread(o).seen[me] ?? 0).where((m) => m.side != me && m.side != ChatSide.system).length;
  }

  void markSeen(Order o, ChatSide me) => thread(o).seen[me] = visible(o, me).length;

  ChatStage _stageNow(Order o, ChatThread t) => o.isParcel || t.handedOff ? ChatStage.rider : ChatStage.merchant;

  ChatThread _start(Order o) {
    final t = ChatThread(o.code);
    final stage = o.isParcel ? ChatStage.rider : ChatStage.merchant;
    t.msgs.add(
      ChatMsg(
        ChatSide.system,
        o.isParcel
            ? 'Chat and calls with your rider are open while this booking is ongoing. Phone numbers stay hidden.'
            : 'Chat with ${o.restaurant.name} about this order. When the rider picks it up, the chat moves to the rider. Phone numbers stay hidden.',
        o.placed,
        stage: stage,
      ),
    );
    return t;
  }

  /// Hand-off and close, the first time we see the order reach those steps.
  void _sync(Order o, ChatThread t) {
    if (!o.isParcel && !t.handedOff && _handOffDone(o)) {
      t.handedOff = true;
      t.msgs
        ..add(ChatMsg(ChatSide.system, 'Order handed to the rider. ${o.restaurant.name} can no longer send messages here.', DateTime.now(), stage: ChatStage.merchant))
        ..add(ChatMsg(ChatSide.system, '${riderName(o)} picked up the order. Chat and calls with your rider are open until delivery.', DateTime.now()));
    }
    if (t.closedAt != null || !_finished(o)) return;
    t.closedAt = DateTime.now();
    t.msgs.add(
      ChatMsg(
        ChatSide.system,
        o.status == OrderStatus.delivered ? 'Order delivered. Chat and calls are now closed.' : 'Order cancelled. Chat and calls are now closed.',
        t.closedAt!,
        stage: _stageNow(o, t),
      ),
    );
  }

  void _add(Order o, ChatMsg m) {
    thread(o).msgs.add(m);
    notifyListeners();
  }

  void send(Order o, ChatSide me, String text) {
    final t = thread(o);
    if (!canWrite(o, me) || text.trim().isEmpty) return;
    t.msgs.add(ChatMsg(me, text.trim(), DateTime.now(), stage: _stageNow(o, t)));
    notifyListeners();
    _fakeReply(o, t, counterpart(o, me));
  }

  void logCall(Order o, ChatSide me, int secs, {String? to}) {
    final t = thread(o);
    final who = to ?? sideName(o, counterpart(o, me));
    final m = ChatMsg(me, secs == 0 ? 'Call to $who · not answered' : 'Voice call with $who', DateTime.now(), callSecs: secs, stage: _stageNow(o, t), kind: MsgKind.call);
    // A call cut off by the gate belongs before the "closed" line.
    if (t.closedAt != null && t.msgs.isNotEmpty && t.msgs.last.side == ChatSide.system) {
      t.msgs.insert(t.msgs.length - 1, m);
    } else {
      t.msgs.add(m);
    }
    notifyListeners();
  }

  // ---- Large-order deposit ----

  /// Sent automatically when a large cash order is placed.
  void requestDeposit(Order o, {DateTime? at}) {
    if (o.deposit <= 0) return;
    final s = settingsOf(o.restaurant);
    o.depositState = DepositState.waiting;
    o.depositAskedAt = at ?? DateTime.now();
    final pct = s.depositType == DepositType.percent ? '${s.depositValue.toStringAsFixed(0)}% ' : '';
    _add(
      o,
      ChatMsg(
        ChatSide.merchant,
        'Your order is a large volume order in the Cash-on-Delivery category. To proceed, please deposit $pct(${peso(o.deposit)}) through '
        '${o.restaurant.name}\'s official payment deposit account below, then tap "Add proof of deposit". '
        'The deposit is deducted from the cash you pay at delivery.',
        o.depositAskedAt!,
        stage: ChatStage.merchant,
        kind: MsgKind.depositRequest,
        amount: o.deposit,
      ),
    );
    _depositWatch.add(o);
  }

  void uploadProof(Order o, String ref) {
    if (!o.waitingDeposit) return;
    o.depositState = DepositState.proofSent;
    _add(o, ChatMsg(ChatSide.customer, 'Proof of deposit', DateTime.now(), stage: ChatStage.merchant, kind: MsgKind.proof, amount: o.deposit, ref: ref.trim()));
  }

  /// FOH or POS checked the merchant's account and found the deposit.
  void confirmDeposit(Order o) {
    if (o.depositState != DepositState.proofSent) return;
    o.depositState = DepositState.confirmed;
    _depositWatch.remove(o);
    _add(
      o,
      ChatMsg(
        ChatSide.system,
        'Deposit of ${peso(o.deposit)} confirmed by ${o.restaurant.name}. Cash to pay at delivery: ${peso(o.cashAtDrop)}.',
        DateTime.now(),
        stage: ChatStage.merchant,
        kind: MsgKind.notice,
      ),
    );
  }

  /// The proof does not match a payment. The customer can upload again.
  void rejectProof(Order o) {
    if (o.depositState != DepositState.proofSent) return;
    o.depositState = DepositState.waiting;
    _add(
      o,
      ChatMsg(
        ChatSide.merchant,
        'We could not find this deposit in our account. Please check the amount and account, then upload the proof again.',
        DateTime.now(),
        stage: ChatStage.merchant,
        kind: MsgKind.reminder,
      ),
    );
  }

  /// FOH / POS cancels: no deposit (for example, last call before closing), or any reason after the deposit.
  void merchantCancel(Order o, String reason) {
    final paid = o.depositState == DepositState.confirmed;
    o.status = OrderStatus.cancelled;
    if (o.waitingDeposit) o.depositState = DepositState.expired;
    _depositWatch.remove(o);
    _add(
      o,
      ChatMsg(
        ChatSide.system,
        paid
            ? '${o.restaurant.name} cancelled this order ($reason). You paid a deposit of ${peso(o.deposit)}: tap "File a ticket" and Byahe365 customer support will resolve your refund.'
            : '${o.restaurant.name} cancelled this order ($reason).',
        DateTime.now(),
        stage: ChatStage.merchant,
        kind: MsgKind.notice,
      ),
    );
    thread(o);
    notifyListeners();
  }

  /// Minutes since the deposit request, in demo time.
  int depositMinutes(Order o) =>
      o.depositAskedAt == null ? 0 : DateTime.now().difference(o.depositAskedAt!).inMilliseconds ~/ demoMinute.inMilliseconds;

  Duration depositTimeLeft(Order o) {
    if (o.depositAskedAt == null) return Duration.zero;
    final end = o.depositAskedAt!.add(demoMinute * depositCancelAfter);
    final left = end.difference(DateTime.now());
    return left.isNegative ? Duration.zero : left;
  }

  final _reminded = <String, int>{};

  void _tickDeposits() {
    var changed = false;
    for (final o in _depositWatch.toList()) {
      if (_finished(o) || o.depositState == DepositState.confirmed) {
        _depositWatch.remove(o);
        continue;
      }
      final m = depositMinutes(o);
      if (m >= depositCancelAfter && o.depositState == DepositState.waiting) {
        o.status = OrderStatus.cancelled;
        o.depositState = DepositState.expired;
        _depositWatch.remove(o);
        thread(o).msgs.add(
          ChatMsg(
            ChatSide.system,
            'No proof of deposit after $depositCancelAfter minutes. The order was cancelled automatically.',
            DateTime.now(),
            stage: ChatStage.merchant,
            kind: MsgKind.notice,
          ),
        );
        thread(o);
        changed = true;
        continue;
      }
      // Remind every 5 minutes until proof is uploaded.
      final due = m ~/ depositReminderEvery;
      if (o.depositState == DepositState.waiting && due > (_reminded[o.code] ?? 0)) {
        _reminded[o.code] = due;
        thread(o).msgs.add(
          ChatMsg(
            ChatSide.merchant,
            'Reminder: please send your deposit of ${peso(o.deposit)} and tap "Add proof of deposit". '
            'The order cancels automatically in ${depositCancelAfter - m} minutes.',
            DateTime.now(),
            stage: ChatStage.merchant,
            kind: MsgKind.reminder,
          ),
        );
        changed = true;
      }
    }
    if (changed) notifyListeners();
  }

  // ---- Reports and CSR tickets ----

  ChatReport report(Order o, ChatSide by, ReportReason reason, String details) {
    final t = thread(o);
    final about = counterpart(o, by);
    final r = ChatReport(
      'RPT-${_nextReport++}',
      o.code,
      by,
      sideName(o, by),
      sideName(o, about),
      reason,
      details.trim(),
      visible(o, by),
      DateTime.now(),
    );
    reports.insert(0, r);
    t.msgs.add(ChatMsg(ChatSide.system, 'You reported this conversation (${r.id}). Our safety team will review it.', r.at, stage: by == ChatSide.merchant ? ChatStage.merchant : _stageNow(o, t)));
    notifyListeners();
    return r;
  }

  /// Customer asks Byahe365 CSR to resolve a deposit refund (merchant cancelled after the deposit).
  ChatReport fileTicket(Order o, String details) {
    final r = ChatReport(
      'TCK-${_nextTicket++}',
      o.code,
      ChatSide.customer,
      customerName(o),
      o.restaurant.name,
      ReportReason.depositRefund,
      details.trim(),
      visible(o, ChatSide.customer),
      DateTime.now(),
      amount: o.deposit,
    );
    reports.insert(0, r);
    thread(o).msgs.add(ChatMsg(ChatSide.system, 'Ticket ${r.id} filed. Byahe365 customer support will contact you about your ${peso(o.deposit)} deposit.', r.at));
    notifyListeners();
    return r;
  }

  ChatReport? ticketFor(Order o) => reports.where((r) => r.isTicket && r.orderCode == o.code).firstOrNull;

  void setStatus(ChatReport r, ReportStatus s) {
    r.status = s;
    notifyListeners();
  }

  // ---- Sample "other side" so the demo answers back ----
  static const _riderReplies = [
    'Copy po! Papunta na ako.',
    'Noted po, 5 minutes po.',
    'Andito na po ako sa labas, blue na motor.',
    'Sige po, salamat!',
  ];
  static const _customerReplies = [
    'Sige po, salamat!',
    'Nasa gate po ako, green na bahay.',
    'Ok po, ingat!',
    'Pakisabi na lang po sa guard.',
  ];
  static const _merchantReplies = [
    'Noted po! Salamat sa order.',
    'Opo, kasama na po iyan.',
    'Ready na po in 10 minutes.',
    'Salamat po!',
  ];
  final _replyIndex = <String, int>{};

  void _fakeReply(Order o, ChatThread t, ChatSide other) {
    t.typing = true;
    notifyListeners();
    Timer(const Duration(milliseconds: 1600), () {
      t.typing = false;
      if (canWrite(o, other)) {
        final list = switch (other) {
          ChatSide.rider => _riderReplies,
          ChatSide.merchant => _merchantReplies,
          _ => _customerReplies,
        };
        final i = _replyIndex[o.code] ?? 0;
        _replyIndex[o.code] = i + 1;
        t.msgs.add(ChatMsg(other, list[i % list.length], DateTime.now(), stage: _stageNow(o, t)));
      }
      notifyListeners();
    });
  }

  /// SAMPLE threads, one report and one ticket, so every screen has something to show.
  void seed(List<Order> live, List<Order> past) {
    final now = DateTime.now();
    for (final o in live.where((o) => !o.isParcel && o.restaurant == restaurants[0] && o.status != OrderStatus.cancelled)) {
      final t = thread(o);
      if (o.deposit > 0) {
        requestDeposit(o, at: DateTime.now().subtract(demoMinute * 3));
        uploadProof(o, '1029 384 756');
      } else if (o.status == OrderStatus.pending) {
        t.msgs.add(ChatMsg(ChatSide.customer, 'Hello po, pwede pong extra rice?', now.subtract(const Duration(minutes: 1)), stage: ChatStage.merchant));
      }
    }
    for (final o in live.where((o) => o.rider != null && canWrite(o, ChatSide.rider))) {
      final t = thread(o);
      t.msgs.add(
        ChatMsg(ChatSide.rider, 'Hello po, si ${riderName(o)} po ito, ang rider ninyo. Nakuha ko na po ang order.', now.subtract(const Duration(minutes: 6))),
      );
    }
    final done = past.where((o) => o.customer == 'You' && o.rider != null).toList();
    if (done.isNotEmpty) {
      final o = done.first;
      final t = ChatThread(o.code)..handedOff = true;
      final end = o.placed.add(const Duration(minutes: 40));
      t.msgs
        ..add(ChatMsg(ChatSide.system, 'Chat with ${o.restaurant.name} about this order. Phone numbers stay hidden.', o.placed, stage: ChatStage.merchant))
        ..add(ChatMsg(ChatSide.customer, 'Pwede pong walang sibuyas?', o.placed.add(const Duration(minutes: 2)), stage: ChatStage.merchant))
        ..add(ChatMsg(ChatSide.merchant, 'Opo, noted po!', o.placed.add(const Duration(minutes: 3)), stage: ChatStage.merchant))
        ..add(ChatMsg(ChatSide.system, '${riderName(o)} picked up the order. Chat and calls with your rider are open until delivery.', o.placed.add(const Duration(minutes: 27))))
        ..add(ChatMsg(ChatSide.rider, 'Good evening po, on the way na po ako.', o.placed.add(const Duration(minutes: 28))))
        ..add(ChatMsg(ChatSide.customer, 'Sige po, sa may gate lang.', o.placed.add(const Duration(minutes: 29))))
        ..add(ChatMsg(ChatSide.rider, 'Voice call with Juan D.', o.placed.add(const Duration(minutes: 37)), callSecs: 42, kind: MsgKind.call))
        ..add(ChatMsg(ChatSide.system, 'Order delivered. Chat and calls are now closed.', end));
      t.closedAt = end;
      _threads[o.code] = t;
    }
    if (done.length > 1) {
      final o = done[1];
      final t = ChatThread(o.code)..handedOff = true;
      final end = o.placed.add(const Duration(minutes: 45));
      t.msgs
        ..add(ChatMsg(ChatSide.system, 'Chat and calls with your rider are open until delivery.', o.placed.add(const Duration(minutes: 22))))
        ..add(ChatMsg(ChatSide.rider, 'Sir pa-GCash na lang po sa number ko, wala akong panukli.', o.placed.add(const Duration(minutes: 35))))
        ..add(ChatMsg(ChatSide.customer, 'Cash po ang usapan sa app.', o.placed.add(const Duration(minutes: 36))))
        ..add(ChatMsg(ChatSide.system, 'Order delivered. Chat and calls are now closed.', end));
      t.closedAt = end;
      _threads[o.code] = t;
      reports.add(
        ChatReport(
          'RPT-1003',
          o.code,
          ChatSide.customer,
          customerName(o),
          riderName(o),
          ReportReason.offAppPayment,
          'Rider asked me to send money to his personal GCash instead of paying cash.',
          List.of(t.msgs),
          end.add(const Duration(minutes: 5)),
        ),
      );
    }
    reports.add(
      ChatReport(
        'TCK-2000',
        'BYH-23955',
        ChatSide.customer,
        'Liza M.',
        restaurants[0].name,
        ReportReason.depositRefund,
        'The shop cancelled my catering order after I paid the ₱600 deposit by GCash. Please help me get it back.',
        [
          ChatMsg(ChatSide.merchant, 'Your order is a large volume order… please deposit 30% (₱600).', now.subtract(const Duration(hours: 5)), stage: ChatStage.merchant, kind: MsgKind.depositRequest, amount: 600),
          ChatMsg(ChatSide.customer, 'Proof of deposit', now.subtract(const Duration(hours: 5)), stage: ChatStage.merchant, kind: MsgKind.proof, amount: 600, ref: '8817 220 193'),
          ChatMsg(ChatSide.system, 'Deposit of ₱600 confirmed by ${restaurants[0].name}.', now.subtract(const Duration(hours: 5)), stage: ChatStage.merchant),
          ChatMsg(ChatSide.system, '${restaurants[0].name} cancelled this order (ran out of stock).', now.subtract(const Duration(hours: 4)), stage: ChatStage.merchant),
        ],
        now.subtract(const Duration(hours: 4)),
        amount: 600,
      ),
    );
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }
}

final chatHub = ChatHub()..seed(liveOrders, pastOrders);
