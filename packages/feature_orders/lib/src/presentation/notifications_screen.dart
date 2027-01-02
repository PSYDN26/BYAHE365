import 'dart:async';

import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/src/data/notifications.dart';
import 'package:feature_orders/src/data/order_providers.dart';
import 'package:feature_orders/src/presentation/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

abstract final class NotificationPaths {
  static const list = '/notifications';
}

String _ago(DateTime at, DateTime now) {
  final d = now.difference(at);
  if (d.inMinutes < 1) return 'Just now';
  if (d.inHours < 1) return '${d.inMinutes} min ago';
  if (d.inDays < 1) return '${d.inHours} h ago';
  return '${d.inDays} d ago';
}

/// Past alerts for the signed-in person (B365-029). Unread ones are marked;
/// opening the list marks them read after it is shown.
class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Notifications'),
      actions: const [
        HeaderStatus(),
        SizedBox(width: BSpace.md),
      ],
    ),
    body: const NotificationsList(),
  );
}

class NotificationsList extends ConsumerStatefulWidget {
  const NotificationsList({this.onOpen, super.key});

  /// Where a tapped alert goes. Default: the order, chat or support ticket.
  final void Function(BuildContext context, AppNotification n)? onOpen;

  @override
  ConsumerState<NotificationsList> createState() => _NotificationsListState();
}

class _NotificationsListState extends ConsumerState<NotificationsList> {
  int? _marked;

  void _open(AppNotification n) {
    if (widget.onOpen case final open?) return open(context, n);
    // A rider cannot open an order before taking it: show the job list.
    if (n.isNewJob) {
      ref.read(wantedJobProvider.notifier).open(n.orderId);
      return context.go('/home');
    }
    final order = n.orderId;
    final ticket = n.ticketId;
    if (ticket != null) {
      unawaited(context.push('/support/$ticket'));
    } else if (order != null) {
      unawaited(context.push('/orders/$order${n.isChat ? '/chat' : ''}'));
    }
  }

  Future<void> _markShown(List<AppNotification> list) async {
    final top = list.where((n) => n.unread).firstOrNull?.id;
    if (top == null || top == _marked) return;
    _marked = top;
    try {
      await ref.read(notificationRepositoryProvider).markRead(upTo: top);
      ref.invalidate(unreadNotificationsProvider);
    } on Object {
      _marked = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(notificationsProvider);
    final now = DateTime.now();
    return list.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(
        message: failureText(e, 'Could not load notifications.'),
        onRetry: () async => ref.invalidate(notificationsProvider),
      ),
      data: (items) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => unawaited(_markShown(items)),
        );
        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(notificationsProvider),
          child: items.isEmpty
              ? ListView(
                  children: const [
                    EmptyView(
                      icon: Icons.notifications_none_rounded,
                      title: 'No notifications',
                      message:
                          'Order updates and messages show here for 30 '
                          'days.',
                    ),
                  ],
                )
              : ListView.separated(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, i) {
                    final n = items[i];
                    return ListTile(
                      key: Key('notification-${n.id}'),
                      leading: Icon(
                        n.unread
                            ? Icons.circle
                            : Icons.notifications_none_rounded,
                        size: n.unread ? 12 : 20,
                        color: n.unread
                            ? context.colors.orange
                            : context.colors.s500,
                        semanticLabel: n.unread ? 'Unread' : null,
                      ),
                      title: Text(
                        n.title,
                        style: context.bText(
                          14,
                          weight: n.unread ? FontWeight.w800 : FontWeight.w500,
                        ),
                      ),
                      subtitle: Text('${n.body}\n${_ago(n.at, now)}'),
                      isThreeLine: true,
                      onTap: () => _open(n),
                    );
                  },
                ),
        );
      },
    );
  }
}
