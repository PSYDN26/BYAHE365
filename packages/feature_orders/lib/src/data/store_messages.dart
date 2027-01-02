import 'package:byahe_core/byahe_core.dart';
import 'package:feature_orders/src/data/chat.dart';
import 'package:feature_orders/src/data/live.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meta/meta.dart';

/// A chat of the store whose last message is not from the store yet.
@immutable
class WaitingMessage {
  const WaitingMessage({
    required this.orderId,
    required this.code,
    required this.message,
  });

  final String orderId;
  final String code;
  final ChatMessage message;
}

/// The newest message of each order, when it still waits for an answer of the
/// store. [rows] are newest first, with the order code in `orders`.
List<WaitingMessage> waitingMessages(List<Map<String, dynamic>> rows) {
  final seen = <String>{};
  return [
    for (final r in rows)
      if (r['sender'] != 'system' && seen.add(r['order_id'] as String))
        if (r['sender'] == 'customer' || r['sender'] == 'rider')
          WaitingMessage(
            orderId: r['order_id'] as String,
            code: (r['orders'] as Map)['code'] as String,
            message: ChatMessage.fromRow(r),
          ),
  ];
}

/// Messages of the last 30 minutes that wait for the store, newest first.
// ignore: specify_nonobvious_property_types, Riverpod 3 has no public family type name.
final storeMessagesProvider = StreamProvider.autoDispose
    .family<List<WaitingMessage>, String>((ref, storeId) {
      final food = ref.watch(supabaseClientProvider).schema('food');
      return liveOrPoll(
        food.from('order_messages').stream(primaryKey: ['id']).limit(1),
        () async => waitingMessages(
          await food
              .from('order_messages')
              .select('*, orders!inner(code, store_id)')
              .eq('orders.store_id', storeId)
              .gte(
                'created_at',
                DateTime.now()
                    .toUtc()
                    .subtract(const Duration(minutes: 30))
                    .toIso8601String(),
              )
              .order('id', ascending: false)
              .limit(100),
        ),
      );
    });
