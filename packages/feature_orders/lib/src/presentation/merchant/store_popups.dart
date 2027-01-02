import 'dart:async';

import 'package:byahe_notify/byahe_notify.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/src/data/chat.dart';
import 'package:feature_orders/src/data/store_messages.dart';
import 'package:feature_orders/src/presentation/calls_screen.dart';
import 'package:feature_orders/src/presentation/chat_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// The call and the chat that are open over the store pages (B365-096).
@immutable
class StorePopupState {
  const StorePopupState({this.call, this.chatOrderId});

  final ({String id, bool incoming, bool answer})? call;
  final String? chatOrderId;
}

/// Opens calls and chats as small windows, so the store keeps working on its
/// orders. Each method answers false when there is no room or no store page:
/// then open the full page.
class StorePopups extends Notifier<StorePopupState> {
  /// Set by [StorePopupHost] while it can show a window.
  bool Function()? canShow;

  @override
  StorePopupState build() => const StorePopupState();

  bool openCall(String id, {bool incoming = false, bool answer = false}) {
    if (!(canShow?.call() ?? false) || state.call != null) return false;
    state = StorePopupState(
      call: (id: id, incoming: incoming, answer: answer),
      chatOrderId: state.chatOrderId,
    );
    return true;
  }

  bool openChat(String orderId) {
    if (!(canShow?.call() ?? false)) return false;
    state = StorePopupState(call: state.call, chatOrderId: orderId);
    return true;
  }

  void closeCall() => state = StorePopupState(chatOrderId: state.chatOrderId);

  void closeChat() => state = StorePopupState(call: state.call);
}

final storePopupsProvider = NotifierProvider<StorePopups, StorePopupState>(
  StorePopups.new,
);

/// Put around the store pages. Shows new messages, the open chat and the open
/// call in the bottom right corner. Everything else on the page keeps working.
class StorePopupHost extends ConsumerStatefulWidget {
  const StorePopupHost({
    required this.storeId,
    required this.child,
    this.play = playAlert,
    super.key,
  });

  final String storeId;
  final Widget child;

  /// Sound for a new message.
  final Future<void> Function() play;

  /// Narrower screens open the full pages.
  static const minWidth = 900.0;

  /// Here the page makes room, so a window covers nothing.
  static const dockWidth = 1500.0;

  @override
  ConsumerState<StorePopupHost> createState() => _StorePopupHostState();
}

class _StorePopupHostState extends ConsumerState<StorePopupHost> {
  late final StorePopups _popups;
  bool _wide = false;

  /// Messages the store closed, or already saw in the chat.
  final _hidden = <int>{};
  int _newest = 0;

  bool _canShow() =>
      mounted && _wide && (ModalRoute.of(context)?.isCurrent ?? true);

  @override
  void initState() {
    super.initState();
    _popups = ref.read(storePopupsProvider.notifier)..canShow = _canShow;
  }

  @override
  void dispose() {
    // The next store page may have set its own already.
    if (_popups.canShow == _canShow) _popups.canShow = null;
    super.dispose();
  }

  void _onMessages(List<WaitingMessage> list) {
    final top = list.fold(0, (n, m) => m.message.id > n ? m.message.id : n);
    if (top <= _newest) return;
    _newest = top;
    final open = ref.read(storePopupsProvider).chatOrderId;
    if (list.any((m) => m.message.id == top && m.orderId != open)) {
      unawaited(widget.play());
    }
  }

  @override
  Widget build(BuildContext context) {
    _wide = MediaQuery.sizeOf(context).width >= StorePopupHost.minWidth;
    final messages = storeMessagesProvider(widget.storeId);
    ref.listen(messages, (_, next) {
      if (next.value case final list?) _onMessages(list);
    });
    final open = ref.watch(storePopupsProvider);
    final blocked = ref.watch(blockedUsersProvider).value ?? const {};
    final waiting = (ref.watch(messages).value ?? const <WaitingMessage>[])
        .where((m) => !blocked.contains(m.message.senderId))
        .toList();
    // What the store sees in the open chat needs no window later.
    for (final m in waiting) {
      if (m.orderId == open.chatOrderId) _hidden.add(m.message.id);
    }
    final shown = waiting.where((m) => !_hidden.contains(m.message.id));
    return LayoutBuilder(
      builder: (context, size) => Stack(
        children: [
          Positioned.fill(
            right:
                (open.call != null || open.chatOrderId != null) &&
                    size.maxWidth >= StorePopupHost.dockWidth
                ? 384
                : 0,
            child: widget.child,
          ),
          Positioned(
            right: 16,
            bottom: 16,
            width: size.maxWidth < 392 ? size.maxWidth - 32 : 360,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: size.maxHeight - 32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final m in shown.take(3))
                    _MessageCard(
                      key: ValueKey('store-message-${m.message.id}'),
                      waiting: m,
                      onOpen: () {
                        setState(() => _hidden.add(m.message.id));
                        openOrderChat(context, ref, m.orderId);
                      },
                      onClose: () => setState(() => _hidden.add(m.message.id)),
                    ),
                  if (open.call case final c?)
                    Flexible(
                      child: _Window(
                        key: const Key('call-popup'),
                        height: 380,
                        child: CallScreen(
                          key: ValueKey(c.id),
                          callId: c.id,
                          incoming: c.incoming,
                          answer: c.answer,
                          onClose: _popups.closeCall,
                        ),
                      ),
                    ),
                  if (open.chatOrderId case final id?)
                    Flexible(
                      child: _Window(
                        key: const Key('chat-popup'),
                        height: 480,
                        child: ChatScreen(
                          key: ValueKey(id),
                          orderId: id,
                          onClose: _popups.closeChat,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Window extends StatelessWidget {
  const _Window({required this.height, required this.child, super.key});

  final double height;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Material(
      elevation: 12,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(height: height, child: child),
    ),
  );
}

class _MessageCard extends StatelessWidget {
  const _MessageCard({
    required this.waiting,
    required this.onOpen,
    required this.onClose,
    super.key,
  });

  final WaitingMessage waiting;
  final VoidCallback onOpen;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final m = waiting.message;
    final who = m.sender == ChatSender.rider ? 'Rider' : 'Customer';
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Material(
        elevation: 8,
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
            child: Row(
              children: [
                const FaIcon(FA.solidComments, size: 16, color: BColors.green),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$who · #${waiting.code}',
                        style: bText(13, weight: FontWeight.w800),
                      ),
                      Text(
                        m.kind == ChatKind.depositProof
                            ? 'Sent proof of deposit'
                            : m.body ?? 'Sent a photo',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: bText(13, color: BColors.s700),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: onClose,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
