import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'mock.dart';

// Customer <-> rider chat and calls, one thread per order. SAMPLE data and a
// fake "other side" that answers, so the prototype can be tried alone.
//
// Time gate: chat and calls are open only while the order is ongoing, from
// "Rider assigned" until it is delivered or cancelled. After that the thread
// is read-only and the only action left is Report.

enum ChatSide { customer, rider, system }

class ChatMsg {
  final ChatSide side;
  final String text;
  final DateTime at;

  /// Set for a call log line: how long the call lasted (0 = missed / cancelled).
  final int? callSecs;
  ChatMsg(this.side, this.text, this.at, {this.callSecs});
}

class ChatThread {
  final String code;
  final msgs = <ChatMsg>[];
  DateTime? closedAt;
  bool typing = false;

  /// How many messages each side has seen, for the unread count on the Chat button.
  final seen = {ChatSide.customer: 0, ChatSide.rider: 0};
  int unread(ChatSide me) => msgs.skip(seen[me]!).where((m) => m.side != me && m.side != ChatSide.system).length;
  ChatThread(this.code);
}

enum ReportReason { suspicious, harassment, offAppPayment, unsafeDriving, itemProblem, noShow, other }

extension ReportReasonX on ReportReason {
  String get label => const {
    ReportReason.suspicious: 'Suspicious behaviour',
    ReportReason.harassment: 'Rude or harassing messages',
    ReportReason.offAppPayment: 'Asked to pay outside the app',
    ReportReason.unsafeDriving: 'Unsafe driving',
    ReportReason.itemProblem: 'Wrong, missing or damaged item',
    ReportReason.noShow: 'Did not show up / not reachable',
    ReportReason.other: 'Other complaint',
  }[this]!;
}

enum ReportStatus { open, reviewed, dismissed }

class ChatReport {
  final String id, orderCode, byName, aboutName;
  final ChatSide by;
  final ReportReason reason;
  final String details;

  /// Copy of the conversation at the moment of reporting, so it can't be edited later.
  final List<ChatMsg> transcript;
  final DateTime at;
  ReportStatus status = ReportStatus.open;
  String? note;
  ChatReport(this.id, this.orderCode, this.by, this.byName, this.aboutName, this.reason, this.details, this.transcript, this.at);
}

String customerName(Order o) => o.customer == 'You' ? 'Juan D.' : o.customer;
String riderName(Order o) => o.rider ?? 'Rider';

class ChatHub extends ChangeNotifier {
  final _threads = <String, ChatThread>{};
  final reports = <ChatReport>[];
  int _nextReport = 1004;

  /// The time gate. Open only while a rider is on the order and it isn't finished.
  bool isOpen(Order o) => o.rider != null && (o.status == OrderStatus.assigned || o.status == OrderStatus.pickedUp);

  ChatThread thread(Order o) {
    final t = _threads.putIfAbsent(o.code, () => _start(o));
    _syncGate(o, t);
    return t;
  }

  ChatThread _start(Order o) {
    final t = ChatThread(o.code);
    t.msgs.add(ChatMsg(ChatSide.system, 'Chat and calls are open while this order is ongoing. Phone numbers stay hidden.', DateTime.now()));
    return t;
  }

  /// Close the thread the first time we see the order finished.
  void _syncGate(Order o, ChatThread t) {
    if (t.closedAt != null || isOpen(o) || o.rider == null) return;
    if (o.status != OrderStatus.delivered && o.status != OrderStatus.cancelled) return;
    t.closedAt = DateTime.now();
    t.msgs.add(
      ChatMsg(
        ChatSide.system,
        o.status == OrderStatus.delivered ? 'Order delivered. Chat and calls are now closed.' : 'Order cancelled. Chat and calls are now closed.',
        t.closedAt!,
      ),
    );
  }

  void send(Order o, ChatSide me, String text) {
    final t = thread(o);
    if (!isOpen(o) || text.trim().isEmpty) return;
    t.msgs.add(ChatMsg(me, text.trim(), DateTime.now()));
    notifyListeners();
    _fakeReply(o, t, me == ChatSide.customer ? ChatSide.rider : ChatSide.customer);
  }

  void logCall(Order o, ChatSide me, int secs, {String? to}) {
    final t = thread(o);
    final who = to ?? (me == ChatSide.customer ? riderName(o) : customerName(o));
    final m = ChatMsg(me, secs == 0 ? 'Call to $who · not answered' : 'Voice call with $who', DateTime.now(), callSecs: secs);
    // A call cut off by the gate belongs before the "closed" line.
    if (t.closedAt != null && t.msgs.isNotEmpty && t.msgs.last.side == ChatSide.system) {
      t.msgs.insert(t.msgs.length - 1, m);
    } else {
      t.msgs.add(m);
    }
    notifyListeners();
  }

  ChatReport report(Order o, ChatSide by, ReportReason reason, String details) {
    final t = thread(o);
    final r = ChatReport(
      'RPT-${_nextReport++}',
      o.code,
      by,
      by == ChatSide.customer ? customerName(o) : riderName(o),
      by == ChatSide.customer ? riderName(o) : customerName(o),
      reason,
      details.trim(),
      List.of(t.msgs),
      DateTime.now(),
    );
    reports.insert(0, r);
    t.msgs.add(ChatMsg(ChatSide.system, 'You reported this conversation (${r.id}). Our safety team will review it.', r.at));
    notifyListeners();
    return r;
  }

  void setStatus(ChatReport r, ReportStatus s) {
    r.status = s;
    notifyListeners();
  }

  // ---- Sample "other side" so the demo answers back ----
  static const _riderReplies = [
    'Copy po! Papunta na ako.',
    'Noted po, nasa pickup na ako. 5 minutes.',
    'Andito na po ako sa labas, blue na motor.',
    'Sige po, salamat!',
  ];
  static const _customerReplies = [
    'Sige po, salamat!',
    'Nasa gate po ako, green na bahay.',
    'Ok po, ingat!',
    'Pakisabi na lang po sa guard.',
  ];
  final _replyIndex = <String, int>{};

  void _fakeReply(Order o, ChatThread t, ChatSide other) {
    t.typing = true;
    notifyListeners();
    Timer(const Duration(milliseconds: 1600), () {
      t.typing = false;
      if (isOpen(o)) {
        final list = other == ChatSide.rider ? _riderReplies : _customerReplies;
        final i = _replyIndex[o.code] ?? 0;
        _replyIndex[o.code] = i + 1;
        t.msgs.add(ChatMsg(other, list[i % list.length], DateTime.now()));
      }
      notifyListeners();
    });
  }

  /// SAMPLE threads and one report, so the admin page and a finished order have something to show.
  void seed(List<Order> live, List<Order> past) {
    final now = DateTime.now();
    for (final o in live.where((o) => o.rider != null && isOpen(o))) {
      final t = thread(o);
      t.msgs.add(ChatMsg(ChatSide.rider, 'Hello po, si ${riderName(o)} po ito, ang rider ninyo. Nakuha ko na po ang order.', now.subtract(const Duration(minutes: 6))));
    }
    final done = past.where((o) => o.customer == 'You' && o.rider != null).toList();
    if (done.isNotEmpty) {
      final o = done.first;
      final t = ChatThread(o.code);
      final end = o.placed.add(const Duration(minutes: 40));
      t.msgs
        ..add(ChatMsg(ChatSide.system, 'Chat and calls are open while this order is ongoing. Phone numbers stay hidden.', o.placed.add(const Duration(minutes: 20))))
        ..add(ChatMsg(ChatSide.rider, 'Good evening po, on the way na po ako.', o.placed.add(const Duration(minutes: 28))))
        ..add(ChatMsg(ChatSide.customer, 'Sige po, sa may gate lang.', o.placed.add(const Duration(minutes: 29))))
        ..add(ChatMsg(ChatSide.rider, 'Voice call with Juan D.', o.placed.add(const Duration(minutes: 37)), callSecs: 42))
        ..add(ChatMsg(ChatSide.system, 'Order delivered. Chat and calls are now closed.', end));
      t.closedAt = end;
      _threads[o.code] = t;
    }
    if (done.length > 1) {
      final o = done[1];
      final t = ChatThread(o.code);
      final end = o.placed.add(const Duration(minutes: 45));
      t.msgs
        ..add(ChatMsg(ChatSide.system, 'Chat and calls are open while this order is ongoing. Phone numbers stay hidden.', o.placed.add(const Duration(minutes: 22))))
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
  }
}

final chatHub = ChatHub()..seed(liveOrders, pastOrders);
