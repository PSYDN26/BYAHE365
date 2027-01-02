import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:feature_orders/src/data/live.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:feature_orders/src/domain/repositories.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _orderCols =
    'id, code, service, status, customer_id, store_id, rider_id, '
    'items_total_centavos, delivery_fee_centavos, rider_pay_centavos, '
    'deposit_centavos, cash_due_centavos, if_missing, pickup_text, '
    'dropoff_text, dropoff_landmark, note, parcel_size, parcel_description, '
    'payer, recipient_name, recipient_phone, sender_name, sender_phone, '
    'placed_at, version, '
    'discount_centavos, store_paid_by, change_turn, change_until, '
    'prep_minutes, ready_due_at, eta_at, fulfilment, '
    'booking_fee_centavos, convenience_fee_centavos, auto_accepted';

const _activeWire = [
  'awaiting_deposit',
  'placed',
  'accepted',
  'preparing',
  'ready',
  'picked_up',
];

class SupabaseOrderRepository implements OrderRepository {
  SupabaseOrderRepository(this._client);
  final SupabaseClient _client;

  SupabaseQuerySchema get _food => _client.schema('food');

  /// Calls a write function with the Idempotency-Key header. A network error
  /// can be retried with the SAME key: the server returns the first answer.
  Future<Map<String, dynamic>> _write(
    String fn,
    IdempotencyKey key,
    Map<String, Object?> body,
  ) async {
    try {
      final res = await _client.functions.invoke(
        fn,
        body: body,
        headers: key.toHeader(),
      );
      return Map<String, dynamic>.from(res.data as Map);
    } on FunctionException catch (e) {
      if (e.status == 401) throw const AuthFailure();
      final d = e.details;
      // food.* functions answer {code, message}; the wrapper answers {error:{…}}.
      final err = d is Map && d['error'] is Map ? d['error'] as Map : d;
      final message = err is Map ? err['message'] : null;
      final code = err is Map ? err['code'] : null;
      // A reason (e.g. which quote check failed) is shown as a short ref,
      // so a screenshot tells us what went wrong.
      final reason = err is Map ? err['reason'] : null;
      if (message is String && e.status < 500) {
        throw RejectedFailure(
          reason is String ? '$message (ref: $reason)' : message,
          code: code is String ? code : null,
        );
      }
      throw const NetworkFailure(
        'The server is busy. Please try again in a moment.',
      );
    } on Exception catch (_) {
      throw const NetworkFailure();
    }
  }

  @override
  Future<PlacedOrder> placeStoreOrder({
    required IdempotencyKey key,
    required String storeId,
    required List<({String menuItemId, int qty})> items,
    required IfMissing ifMissing,
    String? quoteId,
    String? addressId,
    bool pickup = false,
    String? note,
    String? voucherId,
    bool customerPaysStore = false,
  }) async {
    final r = await _write('order-place', key, {
      'store_id': storeId,
      if (pickup) 'fulfilment': 'pickup',
      'quote_id': ?quoteId,
      'address_id': ?addressId,
      'items': [
        for (final i in items) {'menu_item_id': i.menuItemId, 'qty': i.qty},
      ],
      'if_missing': ifMissing == IfMissing.callMe ? 'call_me' : 'remove',
      if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      'voucher_id': ?voucherId,
      'pay_store': customerPaysStore ? 'customer' : 'rider',
    });
    return PlacedOrder.fromJson(r);
  }

  @override
  Future<PickupFees> pickupFees() async {
    try {
      final r = await _client
          .schema('core')
          .from('dispatch_settings')
          .select(
            'pickup_booking_fee_centavos, pickup_convenience_fee_centavos',
          )
          .single();
      return (
        booking: Money(r['pickup_booking_fee_centavos'] as int),
        convenience: Money(r['pickup_convenience_fee_centavos'] as int),
      );
    } on Exception catch (_) {
      throw const NetworkFailure();
    }
  }

  @override
  Future<PlacedOrder> placeExpressOrder({
    required IdempotencyKey key,
    required String quoteId,
    required ExpressDetails details,
  }) async {
    final r = await _write('order-place', key, {
      'quote_id': quoteId,
      ...details.toJson(),
    });
    return PlacedOrder.fromJson(r);
  }

  @override
  Future<OrderStatus> move({
    required IdempotencyKey key,
    required String orderId,
    required OrderStatus from,
    required OrderStatus to,
    String? note,
    int? prepMinutes,
  }) async {
    final r = await _write('order-move', key, {
      'order_id': orderId,
      'from': from.wire,
      'to': to.wire,
      'note': ?note,
      'prep_minutes': ?prepMinutes,
    });
    return OrderStatus.fromWire(r['status'] as String);
  }

  @override
  Future<Money> markItemsUnavailable({
    required IdempotencyKey key,
    required String orderId,
    required List<String> orderItemIds,
  }) async {
    final r = await _write('order-items-unavailable', key, {
      'order_id': orderId,
      'order_item_ids': orderItemIds,
    });
    return Money(r['items_total_centavos'] as int);
  }

  /// Calls a food.* function that answers {http_status, body}.
  Future<Map<String, dynamic>> _rule(
    String fn,
    Map<String, Object?> params,
  ) async {
    try {
      final r = await _food.rpc<Map<String, dynamic>>(fn, params: params);
      final body = Map<String, dynamic>.from(r['body'] as Map);
      if ((r['http_status'] as int) >= 400) {
        throw RejectedFailure(
          body['message'] as String,
          code: body['code'] as String?,
        );
      }
      return body;
    } on RejectedFailure {
      rethrow;
    } on PostgrestException catch (e) {
      if (e.code == '42501') throw const AuthFailure();
      throw const NetworkFailure(
        'The server is busy. Please try again in a moment.',
      );
    } on Exception catch (_) {
      throw const NetworkFailure();
    }
  }

  List<Map<String, Object?>> _lines(
    List<({String menuItemId, int qty})> items,
  ) => [
    for (final i in items) {'menu_item_id': i.menuItemId, 'qty': i.qty},
  ];

  @override
  Future<ItemChangePrice> previewItemChange(
    String orderId,
    List<({String menuItemId, int qty})> items,
  ) async => ItemChangePrice.fromJson(
    await _rule('preview_item_change', {
      'p_order': orderId,
      'p_items': _lines(items),
    }),
  );

  @override
  Future<void> sendItemChange({
    required IdempotencyKey key,
    required String orderId,
    List<({String menuItemId, int qty})> items = const [],
    Money? expected,
  }) => _rule('customer_change_items', {
    'p_order': orderId,
    'p_key': key.value,
    'p_items': _lines(items),
    'p_expected': expected?.centavos,
  });

  @override
  Future<void> confirmNewItems({
    required IdempotencyKey key,
    required String orderId,
    List<String> missingItemIds = const [],
    int? prepMinutes,
  }) => _rule('store_confirm_items', {
    'p_order': orderId,
    'p_key': key.value,
    'p_missing': missingItemIds,
    'p_prep_minutes': ?prepMinutes,
  });

  @override
  Future<void> grab({
    required IdempotencyKey key,
    required String orderId,
  }) => _write('rider-grab', key, {'order_id': orderId});

  @override
  Future<({String accountName, String url})?> depositQrForOrder(
    String orderId,
  ) async {
    try {
      final rows = await _food.rpc<List<dynamic>>(
        'deposit_qr_for_order',
        params: {'p_order_id': orderId},
      );
      if (rows.isEmpty) return null;
      final r = Map<String, dynamic>.from(rows.first as Map);
      final url = await _client.storage
          .from('deposit-qr')
          .createSignedUrl(r['photo_path'] as String, 600);
      return (accountName: r['account_name'] as String, url: url);
    } on PostgrestException catch (_) {
      throw const NetworkFailure();
    } on StorageException catch (_) {
      throw const NetworkFailure();
    }
  }

  @override
  Future<OrderTracking> tracking(String orderId) async {
    try {
      final rows = await _food.rpc<List<dynamic>>(
        'order_tracking',
        params: {'p_order_id': orderId},
      );
      if (rows.isEmpty) throw const NetworkFailure();
      return OrderTracking.fromRow(
        Map<String, dynamic>.from(rows.first as Map),
      );
    } on PostgrestException catch (e) {
      if (e.code == '42501') {
        throw const RejectedFailure(
          'You cannot see this order.',
          code: orderHiddenCode,
        );
      }
      throw const NetworkFailure();
    }
  }

  @override
  Future<void> riderHeartbeat({
    required double lat,
    required double lng,
  }) async {
    try {
      await _food.rpc<void>(
        'rider_heartbeat',
        params: {'p_lat': lat, 'p_lng': lng},
      );
    } on PostgrestException catch (e) {
      throw switch (e.message) {
        'not_rider' => const RejectedFailure(
          'Only active rider accounts can go online.',
          code: 'not_rider',
        ),
        'bad_location' => const RejectedFailure(
          'Your location looks wrong. Check your GPS and try again.',
          code: 'bad_location',
        ),
        _ => const NetworkFailure(),
      };
    } on Exception catch (_) {
      throw const NetworkFailure();
    }
  }

  @override
  Future<void> riderGoOffline() async {
    try {
      await _food.rpc<void>('rider_go_offline');
    } on Exception catch (_) {
      throw const NetworkFailure();
    }
  }

  @override
  Future<bool> riderIsOnline() async {
    try {
      return await _food.rpc<bool>('rider_is_online');
    } on Exception catch (_) {
      throw const NetworkFailure();
    }
  }

  @override
  Future<ServiceStatus> serviceStatus(
    ServiceKind service, {
    required double lat,
    required double lng,
  }) async {
    try {
      final r = await _client
          .schema('core')
          .rpc<Map<String, dynamic>>(
            'service_status',
            params: {'p_service': service.name, 'p_lat': lat, 'p_lng': lng},
          );
      return ServiceStatus.fromJson(r);
    } on Exception catch (_) {
      throw const NetworkFailure();
    }
  }

  @override
  Future<bool> sendRiderPing({
    required String orderId,
    required double lat,
    required double lng,
    double? accuracyM,
    double? heading,
  }) async {
    try {
      return await _food.rpc<bool>(
        'rider_ping',
        params: {
          'p_order_id': orderId,
          'p_lat': lat,
          'p_lng': lng,
          'p_accuracy_m': accuracyM,
          'p_heading': heading,
        },
      );
    } on PostgrestException catch (e) {
      throw switch (e.message) {
        'job_not_active' => const RejectedFailure(
          'This job has ended.',
          code: 'job_not_active',
        ),
        'not_your_job' => const RejectedFailure(
          'This job is not yours.',
          code: 'not_your_job',
        ),
        _ => const NetworkFailure(),
      };
    }
  }

  @override
  Future<List<PoolJob>> riderPool() async {
    try {
      final rows = await _food.rpc<List<dynamic>>('rider_pool');
      return [
        for (final r in rows)
          PoolJob.fromRow(Map<String, dynamic>.from(r as Map)),
      ];
    } on PostgrestException catch (_) {
      throw const NetworkFailure();
    }
  }

  Future<List<Order>> _withItems(List<Order> orders) async {
    if (orders.isEmpty) return orders;
    // 100 orders at a time: the ids go in the web address, which has a limit.
    final rows = [
      for (final part in await Future.wait([
        for (var i = 0; i < orders.length; i += 100)
          _food
              .from('order_items')
              .select(
                'id, order_id, menu_item_id, name, unit_price_centavos, qty, '
                'is_available, list_price_centavos, discount_percent, '
                'added_later',
              )
              .inFilter('order_id', [
                for (final o in orders.skip(i).take(100)) o.id,
              ]),
      ]))
        ...part,
    ];
    final byOrder = <String, List<OrderItem>>{};
    for (final r in rows) {
      (byOrder[r['order_id'] as String] ??= []).add(OrderItem.fromRow(r));
    }
    return [for (final o in orders) o.withItems(byOrder[o.id] ?? const [])];
  }

  /// Realtime tells us a row changed; we re-read with items so totals and
  /// crossed-out items stay correct.
  ///
  /// If the realtime link fails (weak signal, server restart), the page keeps
  /// its data and re-reads every 15 seconds instead of showing an error.
  Stream<List<Order>> _live(
    Stream<List<Map<String, dynamic>>> changes,
    Future<List<Map<String, dynamic>>> Function() read,
  ) => liveOrPoll(
    changes,
    () async => _withItems([for (final r in await read()) Order.fromRow(r)]),
  );

  @override
  Stream<List<Order>> watchMine() {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return Stream.error(const AuthFailure());
    return _live(
      _food.from('orders').stream(primaryKey: ['id']),
      () => _food
          .from('orders')
          .select(_orderCols)
          .or('customer_id.eq.$uid,rider_id.eq.$uid')
          .order('placed_at', ascending: false)
          .limit(50),
    );
  }

  @override
  Stream<List<Order>> watchStore(String storeId) => _live(
    _food.from('orders').stream(primaryKey: ['id']).eq('store_id', storeId),
    () => _food
        .from('orders')
        .select(_orderCols)
        .eq('store_id', storeId)
        .inFilter('status', _activeWire)
        .order('placed_at', ascending: true),
  );

  /// A name is a help, not a must: the history still opens without it.
  Future<Map<String, String>> _customerNames(
    String storeId,
    DateTime from,
    DateTime to,
  ) async {
    try {
      final rows = await _food.rpc<List<dynamic>>(
        'store_customer_names',
        params: {
          'p_store': storeId,
          'p_from': from.toUtc().toIso8601String(),
          'p_to': to.toUtc().toIso8601String(),
        },
      );
      return {
        for (final r in rows.cast<Map<String, dynamic>>())
          r['order_id'] as String: r['customer_name'] as String,
      };
    } on Exception catch (_) {
      return const {};
    }
  }

  @override
  Future<List<Order>> storeHistory(
    String storeId, {
    required DateTime from,
    required DateTime to,
  }) async {
    try {
      final names = _customerNames(storeId, from, to);
      final rows = await _food
          .from('orders')
          .select(_orderCols)
          .eq('store_id', storeId)
          .inFilter('status', ['delivered', 'cancelled', 'declined'])
          .gte('placed_at', from.toUtc().toIso8601String())
          .lt('placed_at', to.toUtc().toIso8601String())
          .order('placed_at', ascending: false)
          .limit(500);
      final byId = await names;
      return await _withItems([
        for (final r in rows)
          Order.fromRow({...r, 'customer_name': byId[r['id']]}),
      ]);
    } on PostgrestException catch (_) {
      throw const UnexpectedFailure('Could not load past orders.');
    } on Exception catch (_) {
      throw const NetworkFailure();
    }
  }

  @override
  Stream<Order> watch(String orderId) =>
      _live(
        _food.from('orders').stream(primaryKey: ['id']).eq('id', orderId),
        () => _food.from('orders').select(_orderCols).eq('id', orderId),
      ).map(
        // Row security hides orders of other people: say so, do not wait forever.
        (l) => l.isEmpty
            ? throw const RejectedFailure(
                'You cannot see this order.',
                code: orderHiddenCode,
              )
            : l.first,
      );
}
