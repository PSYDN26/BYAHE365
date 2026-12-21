import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/src/data/chat.dart';
import 'package:feature_orders/src/data/order_providers.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:feature_orders/src/presentation/widgets.dart';
import 'package:feature_profile/feature_profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Order chat (D23). Open only while the order is active; then read-only.
/// Long-press a message to report it or block the sender.
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({required this.orderId, super.key});

  final String orderId;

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
      await ref.read(chatRepositoryProvider).send(widget.orderId, t);
      _text.clear();
    } on AppFailure catch (e) {
      if (mounted) showFailure(context, e);
    }
  }

  Future<void> _sendProof() async {
    final p = await pickWebp(PhotoUse.proof);
    if (p == null) return;
    try {
      await ref
          .read(chatRepositoryProvider)
          .sendDepositProof(widget.orderId, p.bytes, contentType: p.mimeType);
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
    final open = order != null && order.status.isActive;
    final canProof =
        order?.status == OrderStatus.awaitingDeposit &&
        me?.userId == order?.customerId;
    return Scaffold(
      appBar: AppBar(
        title: Text(order == null ? 'Chat' : 'Chat  •  ${order.code}'),
        actions: [
          IconButton(
            tooltip: 'Report a problem',
            icon: const Icon(Icons.flag_outlined),
            onPressed: () => unawaited(_report()),
          ),
        ],
      ),
      body: Column(
        children: [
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
                return ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.all(BSpace.md),
                  itemCount: shown.length,
                  itemBuilder: (context, i) => _Bubble(
                    message: shown[i],
                    mine: shown[i].senderId == me?.userId,
                    onLongPress: () => unawaited(_actions(shown[i])),
                  ),
                );
              },
            ),
          ),
          if (open)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(BSpace.sm),
                child: Row(
                  children: [
                    if (canProof)
                      IconButton(
                        tooltip: 'Add proof of deposit',
                        icon: const Icon(Icons.receipt_long_rounded),
                        color: BColors.orange,
                        onPressed: () => unawaited(_sendProof()),
                      ),
                    Expanded(
                      child: TextField(
                        controller: _text,
                        maxLength: 1000,
                        minLines: 1,
                        maxLines: 4,
                        decoration: const InputDecoration(
                          hintText: 'Message',
                          counterText: '',
                        ),
                      ),
                    ),
                    const SizedBox(width: BSpace.sm),
                    SizedBox(
                      width: 56,
                      child: ActionButton(
                        label: '',
                        icon: Icons.send_rounded,
                        onPressed: _send,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            const SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.all(BSpace.md),
                child: Text(
                  'This chat is read-only now. Use the flag to report a problem.',
                  style: TextStyle(color: BColors.muted),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Bubble extends ConsumerWidget {
  const _Bubble({
    required this.message,
    required this.mine,
    required this.onLongPress,
  });

  final ChatMessage message;
  final bool mine;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = message;
    if (m.kind == ChatKind.system) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text(
          m.body ?? '',
          textAlign: TextAlign.center,
          style: const TextStyle(color: BColors.muted, fontSize: 12),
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
          constraints: const BoxConstraints(maxWidth: 320),
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.all(BSpace.md),
          decoration: BoxDecoration(
            color: mine ? BColors.mint : Colors.white,
            border: Border.all(color: BColors.line),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                mine ? 'You  •  $time' : '$who  •  $time',
                style: const TextStyle(fontSize: 11, color: BColors.muted),
              ),
              if (m.photoPath != null) _ChatPhoto(m.photoPath!),
              if (m.body != null) Text(m.body!),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChatPhoto extends ConsumerWidget {
  const _ChatPhoto(this.path);

  final String path;

  @override
  Widget build(BuildContext context, WidgetRef ref) => FutureBuilder<String>(
    future: ref.read(chatRepositoryProvider).photoUrl(path),
    builder: (context, snap) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: snap.hasData
          ? ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.network(snap.data!, height: 180, fit: BoxFit.cover),
            )
          : const SizedBox(
              height: 60,
              child: Center(child: CircularProgressIndicator()),
            ),
    ),
  );
}
