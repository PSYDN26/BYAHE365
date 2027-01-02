import 'package:byahe_core/byahe_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meta/meta.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// What a support ticket is about. Same names as `food.support_tickets.topic`.
enum SupportTopic {
  depositRefund('deposit_refund', 'Deposit refund'),
  missingItems('missing_items', 'Missing or wrong items'),
  late('late', 'Late delivery'),
  rider('rider', 'Rider'),
  store('store', 'Store'),
  payment('payment', 'Payment or change'),
  other('other', 'Something else');

  const SupportTopic(this.wire, this.text);
  final String wire;
  final String text;

  static SupportTopic fromWire(Object? v) =>
      values.firstWhere((t) => t.wire == v, orElse: () => other);
}

enum SupportStatus {
  open('Open', 'Waiting for support to answer.'),
  answered('In progress', 'Support answered. Reply if you need more help.'),
  closed('Resolved', 'This ticket is closed.');

  const SupportStatus(this.text, this.hint);
  final String text;
  final String hint;
}

@immutable
class SupportTicket {
  const SupportTicket({
    required this.id,
    required this.customerId,
    required this.topic,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    this.orderId,
  });

  factory SupportTicket.fromRow(Map<String, dynamic> r) => SupportTicket(
    id: r['id'] as String,
    customerId: r['customer_id'] as String,
    orderId: r['order_id'] as String?,
    topic: SupportTopic.fromWire(r['topic']),
    status: SupportStatus.values.byName(r['status'] as String),
    createdAt: DateTime.parse(r['created_at'] as String),
    updatedAt: DateTime.parse(r['updated_at'] as String),
  );

  final String id;
  final String customerId;
  final String? orderId;
  final SupportTopic topic;
  final SupportStatus status;
  final DateTime createdAt;
  final DateTime updatedAt;
}

@immutable
class SupportMessage {
  const SupportMessage({
    required this.id,
    required this.fromStaff,
    required this.body,
    required this.at,
  });

  factory SupportMessage.fromRow(Map<String, dynamic> r) => SupportMessage(
    id: (r['id'] as num).toInt(),
    fromStaff: r['from_staff'] as bool,
    body: r['body'] as String,
    at: DateTime.parse(r['created_at'] as String),
  );

  final int id;
  final bool fromStaff;
  final String body;
  final DateTime at;
}

abstract interface class SupportRepository {
  /// Customer: files a ticket (or adds to the open one for that order).
  Future<String> open({
    required SupportTopic topic,
    required String message,
    String? orderId,
  });
  Future<void> reply(String ticketId, String body);

  /// Staff only.
  Future<void> close(String ticketId, {String? note});

  /// Row security returns the customer's own tickets, or all for staff.
  /// [closed] false = open and answered; true = closed.
  Future<List<SupportTicket>> list({required bool closed});
  Future<SupportTicket> ticket(String id);
  Future<List<SupportMessage>> messages(String ticketId);
}

class SupabaseSupportRepository implements SupportRepository {
  SupabaseSupportRepository(this._client);
  final SupabaseClient _client;

  SupabaseQuerySchema get _food => _client.schema('food');

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on PostgrestException catch (e) {
      throw switch (e.message) {
        'bad_message' => const RejectedFailure(
          'Write a message (up to 1,000 letters).',
        ),
        'too_many_open' => const RejectedFailure(
          'You have 5 open tickets. Please wait for an answer first.',
        ),
        'ticket_closed' => const RejectedFailure(
          'This ticket is closed. Open a new one if you still need help.',
        ),
        'not_your_order' || 'not_found' => const RejectedFailure(
          'We could not find this ticket.',
        ),
        'not_allowed' => const RejectedFailure(
          'Only support staff can do this.',
        ),
        _ => const UnexpectedFailure('Support is not available right now.'),
      };
    } on AuthException {
      throw const AuthFailure();
    } on Exception {
      throw const NetworkFailure();
    }
  }

  @override
  Future<String> open({
    required SupportTopic topic,
    required String message,
    String? orderId,
  }) => _guard(
    () async => await _food.rpc<String>(
      'open_support_ticket',
      params: {
        'p_order_id': orderId,
        'p_topic': topic.wire,
        'p_message': message,
      },
    ),
  );

  @override
  Future<void> reply(String ticketId, String body) => _guard(
    () => _food.rpc<void>(
      'reply_support_ticket',
      params: {'p_ticket': ticketId, 'p_body': body},
    ),
  );

  @override
  Future<void> close(String ticketId, {String? note}) => _guard(
    () => _food.rpc<void>(
      'close_support_ticket',
      params: {'p_ticket': ticketId, 'p_note': note},
    ),
  );

  @override
  Future<List<SupportTicket>> list({required bool closed}) => _guard(() async {
    final rows = await _food
        .from('support_tickets')
        .select()
        .inFilter('status', closed ? ['closed'] : ['open', 'answered'])
        .order('updated_at', ascending: false)
        .limit(200);
    return [for (final r in rows) SupportTicket.fromRow(r)];
  });

  @override
  Future<SupportTicket> ticket(String id) => _guard(() async {
    final r = await _food
        .from('support_tickets')
        .select()
        .eq('id', id)
        .single();
    return SupportTicket.fromRow(r);
  });

  @override
  Future<List<SupportMessage>> messages(String ticketId) => _guard(() async {
    final rows = await _food
        .from('support_messages')
        .select('id, from_staff, body, created_at')
        .eq('ticket_id', ticketId)
        .order('id', ascending: true);
    return [for (final r in rows) SupportMessage.fromRow(r)];
  });
}

final supportRepositoryProvider = Provider<SupportRepository>(
  (ref) => SupabaseSupportRepository(ref.watch(supabaseClientProvider)),
);

/// Tickets (customer: own; staff: all). Family key: closed or not.
// ignore: specify_nonobvious_property_types, Riverpod 3 has no public family type name.
final supportTicketsProvider = FutureProvider.autoDispose
    .family<List<SupportTicket>, bool>(
      (ref, closed) =>
          ref.watch(supportRepositoryProvider).list(closed: closed),
    );

// ignore: specify_nonobvious_property_types, Riverpod 3 has no public family type name.
final supportTicketProvider = FutureProvider.autoDispose
    .family<SupportTicket, String>(
      (ref, id) => ref.watch(supportRepositoryProvider).ticket(id),
    );

// ignore: specify_nonobvious_property_types, Riverpod 3 has no public family type name.
final supportMessagesProvider = FutureProvider.autoDispose
    .family<List<SupportMessage>, String>(
      (ref, id) => ref.watch(supportRepositoryProvider).messages(id),
    );
