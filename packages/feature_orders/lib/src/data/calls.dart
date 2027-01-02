import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meta/meta.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// In-app voice calls about an order (B365-033). Numbers are never shared.
enum CallStatus {
  ringing,
  active,
  ended,
  declined,
  missed;

  static CallStatus fromWire(String w) =>
      values.firstWhere((s) => s.name == w, orElse: () => ended);

  bool get isLive => this == ringing || this == active;
}

/// Who to call on an order.
enum CallTarget {
  customer('customer', 'Call customer'),
  rider('rider', 'Call rider'),
  store('store', 'Call store');

  const CallTarget(this.wire, this.label);
  final String wire;
  final String label;
}

@immutable
class Call {
  const Call({
    required this.id,
    required this.orderId,
    required this.callerId,
    required this.calleeId,
    required this.status,
    required this.createdAt,
  });

  factory Call.fromRow(Map<String, dynamic> r) => Call(
    id: r['id'] as String,
    orderId: r['order_id'] as String,
    callerId: r['caller_id'] as String,
    calleeId: r['callee_id'] as String,
    status: CallStatus.fromWire(r['status'] as String),
    createdAt: DateTime.parse(r['created_at'] as String),
  );

  final String id;
  final String orderId;
  final String callerId;
  final String calleeId;
  final CallStatus status;
  final DateTime createdAt;
}

@immutable
class CallSignal {
  const CallSignal({
    required this.id,
    required this.fromId,
    required this.kind,
    required this.payload,
  });

  factory CallSignal.fromRow(Map<String, dynamic> r) => CallSignal(
    id: (r['id'] as num).toInt(),
    fromId: r['from_id'] as String,
    kind: r['kind'] as String,
    payload: Map<String, dynamic>.from(r['payload'] as Map),
  );

  final int id;
  final String fromId;

  /// offer, answer or ice.
  final String kind;
  final Map<String, dynamic> payload;
}

/// ICE servers for one call; `relay` is false when only free STUN is set.
typedef CallIce = ({List<Map<String, dynamic>> servers, bool relay});

abstract interface class CallRepository {
  Future<String> start(String orderId, CallTarget to);
  Future<void> answer(String callId);
  Future<CallStatus> end(String callId);
  Future<void> signal(String callId, String kind, Map<String, dynamic> data);
  Future<List<CallSignal>> signals(String callId, {int afterId = 0});
  Future<Call?> call(String callId);

  /// A call ringing for [userId] right now, if any.
  Future<Call?> ringingFor(String userId);
  Future<CallIce> ice(String callId);
}

class SupabaseCallRepository implements CallRepository {
  SupabaseCallRepository(this._client);
  final SupabaseClient _client;

  SupabaseQuerySchema get _food => _client.schema('food');

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on PostgrestException catch (e) {
      throw switch (e.message) {
        'line_busy' => const RejectedFailure(
          'There is already a call on this order.',
        ),
        'no_one_to_call' => const RejectedFailure(
          'There is no one else to call on this order yet.',
        ),
        'order_not_active' => const RejectedFailure(
          'Calls are only for active orders.',
        ),
        'too_many_calls' => const RejectedFailure(
          'Too many calls on this order. Please use the chat.',
        ),
        'call_over' => const RejectedFailure('This call is over.'),
        'not_allowed' => const RejectedFailure(
          'You cannot call on this order.',
        ),
        _ => const UnexpectedFailure('The call did not go through.'),
      };
    } on AuthException {
      throw const AuthFailure();
    } on FunctionException {
      throw const NetworkFailure();
    } on Exception {
      throw const NetworkFailure();
    }
  }

  @override
  Future<String> start(String orderId, CallTarget to) => _guard(
    () async => await _food.rpc<String>(
      'start_call',
      params: {'p_order': orderId, 'p_to': to.wire},
    ),
  );

  @override
  Future<void> answer(String callId) =>
      _guard(() => _food.rpc<void>('answer_call', params: {'p_call': callId}));

  @override
  Future<CallStatus> end(String callId) => _guard(() async {
    final s = await _food.rpc<String>('end_call', params: {'p_call': callId});
    return CallStatus.fromWire(s);
  });

  @override
  Future<void> signal(String callId, String kind, Map<String, dynamic> data) =>
      _guard(
        () => _food.rpc<void>(
          'send_call_signal',
          params: {'p_call': callId, 'p_kind': kind, 'p_payload': data},
        ),
      );

  @override
  Future<List<CallSignal>> signals(String callId, {int afterId = 0}) =>
      _guard(() async {
        final rows = await _food
            .from('call_signals')
            .select('id, from_id, kind, payload')
            .eq('call_id', callId)
            .gt('id', afterId)
            .order('id', ascending: true)
            .limit(100);
        return [for (final r in rows) CallSignal.fromRow(r)];
      });

  @override
  Future<Call?> call(String callId) => _guard(() async {
    final r = await _food
        .from('calls')
        .select('id, order_id, caller_id, callee_id, status, created_at')
        .eq('id', callId)
        .maybeSingle();
    return r == null ? null : Call.fromRow(r);
  });

  @override
  Future<Call?> ringingFor(String userId) => _guard(() async {
    final since = DateTime.now().toUtc().subtract(const Duration(seconds: 45));
    final r = await _food
        .from('calls')
        .select('id, order_id, caller_id, callee_id, status, created_at')
        .eq('callee_id', userId)
        .eq('status', 'ringing')
        .gte('created_at', since.toIso8601String())
        .order('created_at', ascending: false)
        .limit(1)
        .maybeSingle();
    return r == null ? null : Call.fromRow(r);
  });

  @override
  Future<CallIce> ice(String callId) => _guard(() async {
    final r = await _client.functions.invoke(
      'call-ice',
      body: {'call_id': callId},
    );
    final data = Map<String, dynamic>.from(r.data as Map);
    return (
      servers: [
        for (final s in (data['ice_servers'] as List? ?? const []))
          Map<String, dynamic>.from(s as Map),
      ],
      relay: data['relay'] == true,
    );
  });
}

final callRepositoryProvider = Provider<CallRepository>(
  (ref) => SupabaseCallRepository(ref.watch(supabaseClientProvider)),
);
