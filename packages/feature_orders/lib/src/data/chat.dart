import 'dart:typed_data';

import 'package:byahe_core/byahe_core.dart';
import 'package:feature_orders/src/data/live.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meta/meta.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum ChatSender { customer, merchant, rider, admin, system }

enum ChatKind { text, depositProof, system }

@immutable
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.sender,
    required this.kind,
    required this.at,
    this.senderId,
    this.body,
    this.photoPath,
  });

  factory ChatMessage.fromRow(Map<String, dynamic> r) => ChatMessage(
    id: r['id'] as int,
    senderId: r['sender_id'] as String?,
    sender: ChatSender.values.byName(r['sender'] as String),
    kind: switch (r['kind']) {
      'deposit_proof' => ChatKind.depositProof,
      'system' => ChatKind.system,
      _ => ChatKind.text,
    },
    body: r['body'] as String?,
    photoPath: r['photo_path'] as String?,
    at: DateTime.parse(r['created_at'] as String),
  );

  final int id;
  final String? senderId;
  final ChatSender sender;
  final ChatKind kind;
  final String? body;
  final String? photoPath;
  final DateTime at;
}

abstract interface class ChatRepository {
  Stream<List<ChatMessage>> watch(String orderId);

  /// [asStore]: the store side writes (the owner can also be the customer).
  Future<void> send(String orderId, String text, {bool asStore = false});
  Future<void> sendDepositProof(
    String orderId,
    Uint8List bytes, {
    required String contentType,
  });
  Future<String> photoUrl(String path);
  Future<void> report(String orderId, String reason, {int? messageId});
  Future<void> block(String userId);
  Future<Set<String>> blocked();
}

class SupabaseChatRepository implements ChatRepository {
  SupabaseChatRepository(this._client);
  final SupabaseClient _client;

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on PostgrestException catch (e) {
      throw switch (e.message) {
        'chat_closed' => const RejectedFailure(
          'This chat is closed. You can still report a problem.',
        ),
        'slow_down' => const RejectedFailure(
          'Too many messages. Please wait a minute.',
        ),
        'no_deposit_needed' => const RejectedFailure(
          'This order does not need a deposit now.',
        ),
        _ => const NetworkFailure(),
      };
    } on StorageException catch (_) {
      throw const RejectedFailure('Photo upload failed. Use a smaller photo.');
    } on Exception catch (_) {
      throw const NetworkFailure();
    }
  }

  @override
  Stream<List<ChatMessage>> watch(String orderId) => liveOrPoll(
    _client
        .schema('food')
        .from('order_messages')
        .stream(primaryKey: ['id'])
        .eq('order_id', orderId),
    () async => [
      for (final r
          in await _client
              .schema('food')
              .from('order_messages')
              .select()
              .eq('order_id', orderId)
              .order('id', ascending: true)
              .limit(500))
        ChatMessage.fromRow(r),
    ],
    every: const Duration(seconds: 5),
  );

  @override
  Future<void> send(
    String orderId,
    String text, {
    bool asStore = false,
  }) => _guard(
    () => _client
        .schema('food')
        .rpc<int>(
          'send_message',
          params: {
            'p_order_id': orderId,
            'p_body': text.trim(),
            if (asStore) 'p_as': 'merchant',
          },
        ),
  );

  @override
  Future<void> sendDepositProof(
    String orderId,
    Uint8List bytes, {
    required String contentType,
  }) => _guard(() async {
    final ext = contentType == 'image/webp' ? 'webp' : 'jpg';
    final path = '$orderId/${IdempotencyKey.generate().value}.$ext';
    await _client.storage
        .from('chat')
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: contentType),
        );
    await _client
        .schema('food')
        .rpc<int>(
          'send_message',
          params: {
            'p_order_id': orderId,
            'p_body': 'Proof of deposit',
            'p_photo_path': path,
            'p_kind': 'deposit_proof',
          },
        );
  });

  @override
  Future<String> photoUrl(String path) =>
      _guard(() => _client.storage.from('chat').createSignedUrl(path, 600));

  @override
  Future<void> report(String orderId, String reason, {int? messageId}) =>
      _guard(
        () => _client
            .schema('food')
            .rpc<int>(
              'report_order_chat',
              params: {
                'p_order_id': orderId,
                'p_reason': reason,
                'p_message_id': messageId,
              },
            ),
      );

  @override
  Future<void> block(String userId) => _guard(() async {
    final me = _client.auth.currentUser?.id;
    if (me == null) throw const AuthFailure();
    await _client.schema('core').from('user_blocks').upsert({
      'blocker_id': me,
      'blocked_id': userId,
    });
  });

  @override
  Future<Set<String>> blocked() => _guard(() async {
    final rows = await _client
        .schema('core')
        .from('user_blocks')
        .select('blocked_id');
    return {for (final r in rows) r['blocked_id'] as String};
  });
}

final chatRepositoryProvider = Provider<ChatRepository>(
  (ref) => SupabaseChatRepository(ref.watch(supabaseClientProvider)),
);

// ignore: specify_nonobvious_property_types, Riverpod 3 has no public family type name.
final chatProvider = StreamProvider.family<List<ChatMessage>, String>(
  (ref, orderId) => ref.watch(chatRepositoryProvider).watch(orderId),
);

final blockedUsersProvider = FutureProvider<Set<String>>(
  (ref) => ref.watch(chatRepositoryProvider).blocked(),
);
