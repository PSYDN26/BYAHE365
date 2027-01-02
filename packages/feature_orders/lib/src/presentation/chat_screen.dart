import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/src/data/chat.dart';
import 'package:feature_orders/src/data/order_providers.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:feature_orders/src/presentation/merchant/store_popups.dart';
import 'package:feature_orders/src/presentation/widgets.dart';
import 'package:feature_profile/feature_profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Opens the chat: a small window over the store pages when there is room
/// (B365-096), else the full page.
void openOrderChat(BuildContext context, WidgetRef ref, String orderId) {
  if (ref.read(storePopupsProvider.notifier).openChat(orderId)) return;
  unawaited(context.push('/orders/$orderId/chat'));
}

/// Order chat (D23). Open only while the order is active; then read-only.
/// Long-press a message to report it or block the sender.
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({required this.orderId, this.onClose, super.key});

  final String orderId;

  /// Set when the chat is a small window (StorePopupHost), not a page.
  final VoidCallback? onClose;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final t = _text.text.trim();
    if (t.isEmpty) return;
    try {
      await ref
          .read(chatRepositoryProvider)
          .send(
            widget.orderId,
            t,
            asStore:
                ref.read(authSessionProvider).value?.role == AppRole.merchant,
          );
      _text.clear();
      ref.invalidate(chatProvider(widget.orderId));
    } on AppFailure catch (e) {
      if (mounted) showFailure(context, e);
    }
  }

  Future<void> _sendProof() async {
    final p = await pickOrTell(context, () => pickWebp(PhotoUse.proof));
    if (p == null) return;
    try {
      await ref
          .read(chatRepositoryProvider)
          .sendDepositProof(widget.orderId, p.bytes, contentType: p.mimeType);
      ref.invalidate(chatProvider(widget.orderId));
    } on AppFailure catch (e) {
      if (mounted) showFailure(context, e);
    }
  }

  Future<void> _report({ChatMessage? m}) async {
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Report a problem'),
        content: TextField(
          controller: reason,
          maxLength: 500,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'What happened?'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Send report'),
          ),
        ],
      ),
    );
    final text = reason.text.trim();
    reason.dispose();
    if (!(ok ?? false) || text.length < 3 || !mounted) return;
    try {
      await ref
          .read(chatRepositoryProvider)
          .report(widget.orderId, text, messageId: m?.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Thank you. Our team will check it.')),
        );
      }
    } on AppFailure catch (e) {
      if (mounted) showFailure(context, e);
    }
  }

  Future<void> _actions(ChatMessage m) async {
    final me = ref.read(authSessionProvider).value?.userId;
    if (m.kind == ChatKind.system) return;
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.flag_rounded),
              title: const Text('Report this message'),
              onTap: () => Navigator.pop(context, 'report'),
            ),
            if (m.senderId != null && m.senderId != me)
              ListTile(
                leading: const Icon(Icons.block_rounded),
                title: const Text('Block this person'),
                subtitle: const Text('Hide their messages from you.'),
                onTap: () => Navigator.pop(context, 'block'),
              ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (choice == 'report') await _report(m: m);
    if (choice == 'block' && m.senderId != null) {
      try {
        await ref.read(chatRepositoryProvider).block(m.senderId!);
        ref.invalidate(blockedUsersProvider);
        if (mounted) await _report(m: m);
      } on AppFailure catch (e) {
        if (mounted) showFailure(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final order = ref.watch(orderProvider(widget.orderId)).value;
    final chat = ref.watch(chatProvider(widget.orderId));
    final blocked = ref.watch(blockedUsersProvider).value ?? const {};
    final me = ref.watch(authSessionProvider).value;
    final side = _sideOf(order, me);
    final open = order != null && _canWrite(order, side);
    final canProof =
        order?.status == OrderStatus.awaitingDeposit && side == _Side.customer;
    return Scaffold(
      backgroundColor: context.colors.s50,
      body: SafeArea(
        child: Column(
          children: [
            _Head(
              order: order,
              side: side,
              onReport: () => unawaited(_report()),
              onClose: widget.onClose,
            ),
            if (order != null) _Gate(order: order, side: side, open: open),
            Expanded(
              child: chat.when(
                loading: () => const LoadingView(),
                error: (e, _) => ErrorView(
                  message: failureText(e, 'Could not load the chat.'),
                  onRetry: () async =>
                      ref.invalidate(chatProvider(widget.orderId)),
                ),
                data: (list) {
                  final shown = list
                      .where((m) => !blocked.contains(m.senderId))
                      .toList()
                      .reversed
                      .toList();
                  if (shown.isEmpty) {
                    return const EmptyView(
                      icon: Icons.chat_bubble_outline_rounded,
                      title: 'No messages yet',
                      message: 'Say hello. Phone numbers stay hidden.',
                    );
                  }
                  return ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.all(14),
                    itemCount: shown.length,
                    itemBuilder: (context, i) => _Bubble(
                      message: shown[i],
                      mine:
                          shown[i].senderId == me?.userId &&
                          shown[i].sender == side.sender,
                      showSender: side == _Side.customer,
                      onLongPress: () => unawaited(_actions(shown[i])),
                    ),
                  );
                },
              ),
            ),
            if (open) ...[
              _QuickReplies(
                replies: _quick(side, order),
                onTap: (q) {
                  _text.text = q;
                  unawaited(_send());
                },
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(12, 8, 8, 10),
                color: context.colors.surface,
                child: Row(
                  children: [
                    if (canProof)
                      IconButton(
                        key: const Key('chat-deposit-proof'),
                        tooltip: 'Add proof of deposit',
                        icon: const FaIcon(FA.receipt, size: 18),
                        color: context.colors.orangeText,
                        onPressed: () => unawaited(_sendProof()),
                      ),
                    Expanded(
                      child: TextField(
                        key: const Key('chat-input'),
                        controller: _text,
                        maxLength: 1000,
                        minLines: 1,
                        maxLines: 4,
                        onSubmitted: (_) => unawaited(_send()),
                        decoration: InputDecoration(
                          hintText: 'Type a message...',
                          counterText: '',
                          isDense: true,
                          filled: true,
                          fillColor: context.colors.s50,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(22),
                            borderSide: BorderSide.none,
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(22),
                            borderSide: BorderSide.none,
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(22),
                            borderSide: BorderSide(color: context.colors.green),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    _SendButton(onPressed: _send),
                  ],
                ),
              ),
            ] else
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                color: context.colors.surface,
                child: ActionButton(
                  key: const Key('chat-report'),
                  label: 'Report a problem or suspicious activity',
                  icon: Icons.flag_rounded,
                  variant: ActionButtonVariant.danger,
                  onPressed: _report,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

enum _Side {
  customer(ChatSender.customer),
  store(ChatSender.merchant),
  rider(ChatSender.rider);

  const _Side(this.sender);
  final ChatSender sender;
}

/// The store page always shows the store side, also when the owner ordered
/// from their own store.
_Side _sideOf(Order? o, AuthSession? me) {
  if (me?.role == AppRole.merchant) return _Side.store;
  if (o == null || me == null || o.customerId == me.userId) {
    return _Side.customer;
  }
  if (o.riderId == me.userId) return _Side.rider;
  return _Side.store;
}

/// Mirrors food.send_message: the customer while the order is active, the
/// store until pick-up, the rider after taking the job.
bool _canWrite(Order o, _Side side) {
  if (!o.status.isActive) return false;
  return switch (side) {
    _Side.customer => true,
    _Side.store => o.status != OrderStatus.pickedUp,
    _Side.rider => true,
  };
}

bool _handedOff(Order o) =>
    !o.isPickup &&
    (o.status == OrderStatus.pickedUp || o.status == OrderStatus.delivered);

List<String> _quick(_Side side, Order? o) => switch (side) {
  _Side.customer when o != null && _handedOff(o) => const [
    'I am at the gate',
    'Please call when you are near',
    'Leave it with the guard',
  ],
  _Side.customer => const ['How long po?', 'Less rice please', 'Thank you!'],
  _Side.rider => const ['I am at the pickup', 'On my way', 'I am outside'],
  _Side.store => const [
    'Received po, preparing now',
    'Ready in 15 minutes',
    'Deposit received, salamat!',
  ],
};

class _Head extends StatelessWidget {
  const _Head({
    required this.order,
    required this.side,
    required this.onReport,
    this.onClose,
  });

  final Order? order;
  final _Side side;
  final VoidCallback onReport;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final o = order;
    final name = switch (side) {
      _Side.customer when o != null && _handedOff(o) => 'Your rider',
      _Side.customer when o?.service == ServiceKind.express => 'Your rider',
      _Side.customer => 'The store',
      _Side.store || _Side.rider => 'Customer',
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: context.colors.surface,
        border: Border(bottom: BorderSide(color: context.colors.s100)),
      ),
      child: Row(
        children: [
          if (onClose case final close?)
            IconButton(
              key: const Key('chat-close'),
              tooltip: 'Close the chat',
              icon: const Icon(Icons.close_rounded),
              onPressed: close,
            )
          else
            BackSquare(
              onTap: () => context.canPop()
                  ? context.pop()
                  : context.go(o == null ? '/' : '/orders/${o.id}'),
            ),
          const SizedBox(width: 10),
          Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: context.colors.fill,
              shape: BoxShape.circle,
            ),
            child: FaIcon(
              switch (name) {
                'The store' => FA.store,
                'Your rider' => FA.motorcycle,
                _ => FA.solidUser,
              },
              size: 15,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  overflow: TextOverflow.ellipsis,
                  style: context.bText(15, weight: FontWeight.w800),
                ),
                Text(
                  o == null
                      ? 'Order chat'
                      : 'Order #${o.code} · ${o.statusText()}',
                  overflow: TextOverflow.ellipsis,
                  style: context.bText(11, color: context.colors.s500),
                ),
              ],
            ),
          ),
          const HeaderStatus(),
          if (HeaderStatus.isSet(context)) const SizedBox(width: 8),
          Semantics(
            button: true,
            label: 'Report a problem',
            child: Material(
              color: context.colors.s50,
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                key: const Key('chat-flag'),
                borderRadius: BorderRadius.circular(12),
                onTap: onReport,
                child: Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: context.colors.s200),
                  ),
                  child: FaIcon(
                    FA.solidFlag,
                    size: 15,
                    color: context.colors.danger,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Gate extends StatelessWidget {
  const _Gate({required this.order, required this.side, required this.open});

  final Order order;
  final _Side side;
  final bool open;

  @override
  Widget build(BuildContext context) {
    final o = order;
    final String text;
    if (open) {
      text = switch (side) {
        _Side.store when o.isPickup =>
          'Open until the customer collects the order.',
        _Side.store => 'Open until the rider picks up the order. After that you can only read it.',
        _Side.rider =>
          'Open until the order is delivered. Numbers stay hidden.',
        _Side.customer =>
          _handedOff(o)
              ? 'Now with your rider until delivery. Numbers stay hidden.'
              : 'Open while your order is active. Numbers stay hidden.',
      };
    } else if (o.status.isActive) {
      text = 'Handed off to the rider. You can read this part only.';
    } else {
      text =
          'Closed. The order is ${o.statusText().toLowerCase()}. You can still read it and report a problem.';
    }
    final fg = open ? context.colors.greenDark : context.colors.warmText;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      color: open ? context.colors.mint : context.colors.warmSoft,
      child: Row(
        children: [
          FaIcon(
            open ? FA.solidClock : FA.lock,
            size: 11,
            color: open ? context.colors.green : context.colors.orangeText,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: context.bText(11, weight: FontWeight.w600, color: fg),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickReplies extends StatelessWidget {
  const _QuickReplies({required this.replies, required this.onTap});

  final List<String> replies;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 44,
    child: ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      children: [
        for (final q in replies)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ActionChip(
              label: Text(
                q,
                style: context.bText(
                  12,
                  weight: FontWeight.w700,
                  color: context.colors.greenDark,
                ),
              ),
              backgroundColor: context.colors.surface,
              side: BorderSide(color: context.colors.s200),
              onPressed: () => onTap(q),
            ),
          ),
      ],
    ),
  );
}

class _SendButton extends StatefulWidget {
  const _SendButton({required this.onPressed});

  final Future<void> Function() onPressed;

  @override
  State<_SendButton> createState() => _SendButtonState();
}

class _SendButtonState extends State<_SendButton> {
  bool _busy = false;

  Future<void> _tap() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.onPressed();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Send',
    child: Material(
      color: context.colors.fill,
      shape: const CircleBorder(),
      child: InkWell(
        key: const Key('chat-send'),
        customBorder: const CircleBorder(),
        onTap: _busy ? null : () => unawaited(_tap()),
        child: SizedBox.square(
          dimension: 44,
          child: Center(
            child: _busy
                ? const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const FaIcon(
                    FA.solidPaperPlane,
                    size: 15,
                    color: Colors.white,
                  ),
          ),
        ),
      ),
    ),
  );
}

class _Bubble extends ConsumerWidget {
  const _Bubble({
    required this.message,
    required this.mine,
    required this.showSender,
    required this.onLongPress,
  });

  final ChatMessage message;
  final bool mine;
  final bool showSender;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = message;
    if (m.kind == ChatKind.system) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: context.colors.mint,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            m.body ?? '',
            textAlign: TextAlign.center,
            style: context.bText(
              11,
              weight: FontWeight.w700,
              color: context.colors.greenDark,
            ),
          ),
        ),
      );
    }
    final who = switch (m.sender) {
      ChatSender.merchant => 'Store',
      ChatSender.rider => 'Rider',
      ChatSender.customer => 'Customer',
      _ => 'Byahe365',
    };
    final time = TimeOfDay.fromDateTime(m.at.toLocal()).format(context);
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: onLongPress,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 280),
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.fromLTRB(12, 9, 12, 7),
          decoration: BoxDecoration(
            color: mine ? context.colors.fill : context.colors.surface,
            border: mine ? null : Border.all(color: context.colors.s200),
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(16),
              topRight: const Radius.circular(16),
              bottomLeft: Radius.circular(mine ? 16 : 4),
              bottomRight: Radius.circular(mine ? 4 : 16),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!mine && showSender)
                Text(
                  who,
                  style: context.bText(
                    10,
                    weight: FontWeight.w800,
                    color: context.colors.s500,
                  ),
                ),
              if (m.photoPath != null)
                _ChatPhoto(m.photoPath!, key: ValueKey(m.photoPath)),
              if (m.body != null)
                Text(
                  m.body!,
                  style: context.bText(
                    14,
                    color: mine ? Colors.white : context.colors.s900,
                    height: 1.35,
                  ),
                ),
              const SizedBox(height: 3),
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  time,
                  style: context.bText(
                    10,
                    color: mine ? const Color(0xB3FFFFFF) : context.colors.s400,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A photo in the chat. Tap opens it on the full screen with zoom.
class _ChatPhoto extends ConsumerStatefulWidget {
  const _ChatPhoto(this.path, {super.key});

  final String path;

  @override
  ConsumerState<_ChatPhoto> createState() => _ChatPhotoState();
}

class _ChatPhotoState extends ConsumerState<_ChatPhoto> {
  // Kept, so a chat refresh does not make a new link and reload the photo.
  late Future<String> _url = _load();

  Future<String> _load() =>
      ref.read(chatRepositoryProvider).photoUrl(widget.path);

  void _retry() {
    final next = _load();
    setState(() {
      _url = next;
    });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<String>(
    future: _url,
    builder: (context, snap) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: snap.connectionState != ConnectionState.done
          ? const SizedBox(
              height: 60,
              child: Center(child: CircularProgressIndicator()),
            )
          : snap.hasError
          ? _failed()
          : Semantics(
              button: true,
              label: 'Open photo',
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  key: const Key('chat-photo'),
                  onTap: () => unawaited(
                    showPhotoViewer(
                      context,
                      title: 'Chat photo',
                      loadUrl: _load,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.network(
                      snap.data!,
                      height: 180,
                      fit: BoxFit.cover,
                      loadingBuilder: (_, child, progress) => progress == null
                          ? child
                          : const SizedBox(
                              width: 180,
                              height: 180,
                              child: Center(child: CircularProgressIndicator()),
                            ),
                      errorBuilder: (_, _, _) => _failed(),
                    ),
                  ),
                ),
              ),
            ),
    ),
  );

  Widget _failed() => TextButton.icon(
    key: const Key('chat-photo-retry'),
    onPressed: _retry,
    style: TextButton.styleFrom(
      backgroundColor: context.colors.s50,
      foregroundColor: context.colors.s900,
    ),
    icon: const Icon(Icons.refresh_rounded, size: 18),
    label: const Text('Photo did not load. Try again'),
  );
}
