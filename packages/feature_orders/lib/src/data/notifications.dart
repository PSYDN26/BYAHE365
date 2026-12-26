import 'package:byahe_core/byahe_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meta/meta.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// One past alert (B365-029): the same rows the push sender uses.
@immutable
class AppNotification {
  const AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.at,
    this.data = const {},
    this.readAt,
  });

  factory AppNotification.fromRow(Map<String, dynamic> r) => AppNotification(
    id: (r['id'] as num).toInt(),
    title: r['title'] as String,
    body: r['body'] as String,
    data: {
      for (final e in ((r['data'] as Map?) ?? const {}).entries)
        '${e.key}': '${e.value}',
    },
    at: DateTime.parse(r['created_at'] as String),
    readAt: r['read_at'] == null
        ? null
        : DateTime.parse(r['read_at'] as String),
  );

  final int id;
  final String title;
  final String body;
  final Map<String, String> data;
  final DateTime at;
  final DateTime? readAt;

  bool get unread => readAt == null;
  String? get orderId => data['order_id'];
  String? get ticketId => data['ticket_id'];
  bool get isChat => data['type'] == 'chat';
}

abstract interface class NotificationRepository {
  /// Newest first, last 30 days.
  Future<List<AppNotification>> list();
  Future<int> unread();

  /// Marks all, or those up to [upTo] (an id), as read.
  Future<void> markRead({int? upTo});
}

class SupabaseNotificationRepository implements NotificationRepository {
  SupabaseNotificationRepository(this._client);
  final SupabaseClient _client;

  SupabaseQuerySchema get _core => _client.schema('core');

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on PostgrestException {
      throw const UnexpectedFailure('Could not load notifications.');
    } on AuthException {
      throw const AuthFailure();
    } on Exception {
      throw const NetworkFailure();
    }
  }

  @override
  Future<List<AppNotification>> list() => _guard(() async {
    final since = DateTime.now().toUtc().subtract(const Duration(days: 30));
    final rows = await _core
        .from('notification_outbox')
        .select('id, title, body, data, created_at, read_at')
        .gte('created_at', since.toIso8601String())
        .order('id', ascending: false)
        .limit(100);
    return [for (final r in rows) AppNotification.fromRow(r)];
  });

  @override
  Future<int> unread() =>
      _guard(() async => await _core.rpc<int>('unread_notifications'));

  @override
  Future<void> markRead({int? upTo}) => _guard(
    () => _core.rpc<void>('mark_notifications_read', params: {'p_up_to': upTo}),
  );
}

final notificationRepositoryProvider = Provider<NotificationRepository>(
  (ref) => SupabaseNotificationRepository(ref.watch(supabaseClientProvider)),
);

final notificationsProvider = FutureProvider<List<AppNotification>>(
  (ref) => ref.watch(notificationRepositoryProvider).list(),
);

/// Unread count for badges. Refreshes every minute while watched.
final unreadNotificationsProvider = StreamProvider<int>((ref) async* {
  final repo = ref.watch(notificationRepositoryProvider);
  while (true) {
    try {
      yield await repo.unread();
    } on AppFailure {
      yield 0;
    }
    await Future<void>.delayed(const Duration(minutes: 1));
  }
});
