import 'dart:typed_data';

import 'package:byahe_core/byahe_core.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:feature_orders/src/domain/repositories.dart';
import 'package:feature_orders/src/domain/store_move.dart';
import 'package:feature_profile/feature_profile.dart' show pinMismatchMessage;
import 'package:supabase_flutter/supabase_flutter.dart';

const _storeCols =
    'id, kind, status, name, description, phone, street, lat, lng, '
    'logo_path, cover_path, accepting_orders, auto_accept, prep_minutes, '
    'delivery_limit_m, '
    'deposit_threshold_centavos, deposit_kind, deposit_value, '
    'rating_avg, rating_count, '
    'store_category_links(store_categories(name))';

class SupabaseStoreRepository implements StoreRepository {
  SupabaseStoreRepository(this._client);
  final SupabaseClient _client;

  SupabaseQuerySchema get _food => _client.schema('food');
  String _url(String path) => _client.storage.from('media').getPublicUrl(path);

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on PostgrestException catch (e) {
      throw switch (e.code) {
        '42501' => const RejectedFailure('You cannot change this store.'),
        '23514' => const RejectedFailure('Please check the details.'),
        '23505' => const RejectedFailure('You already have a store.'),
        '22023' when e.message.contains('outside_service_area') =>
          const RejectedFailure(
            'Your store pin is outside our service area. Move the pin inside '
            'the area we serve.',
            code: 'outside_service_area',
          ),
        '22023' when e.message == 'pin_address_mismatch' =>
          const RejectedFailure(
            pinMismatchMessage,
            code: 'pin_address_mismatch',
          ),
        '22023' when e.message == 'bad_name' => const RejectedFailure(
          'Write the account name (2 to 80 letters).',
        ),
        '22023' when e.message == 'nothing_changed' => const RejectedFailure(
          'This is the same address. Change the address or the pin first.',
        ),
        '22023' when e.message == 'reason_needed' => const RejectedFailure(
          'Please write the reason.',
        ),
        '22023' when e.message == 'bad_address' => const RejectedFailure(
          'Please check the street and barangay.',
        ),
        '22023' when e.message == 'already_pending' => const RejectedFailure(
          'You already have a move waiting for approval.',
        ),
        '22023' when e.message == 'already_decided' => const RejectedFailure(
          'This request is already closed.',
        ),
        '22023' => const RejectedFailure('Please check the store pin.'),
        'PGRST301' || 'PGRST302' => const AuthFailure(),
        _ => const NetworkFailure(),
      };
    } on AppFailure {
      rethrow;
    } on StorageException catch (_) {
      throw const RejectedFailure('Photo upload failed. Use a smaller photo.');
    } on AuthException catch (_) {
      throw const AuthFailure();
    } on Exception catch (_) {
      throw const NetworkFailure();
    }
  }

  @override
  Future<List<Store>> liveStores(StoreKind kind) => _guard(() async {
    final rows = await _food
        .from('stores')
        .select(_storeCols)
        .eq('status', 'live')
        .eq('kind', kind.name)
        .order('rating_avg', ascending: false, nullsFirst: false)
        .limit(100);
    return [for (final r in rows) Store.fromRow(r, url: _url)];
  });

  @override
  Future<Store> store(String id) => _guard(() async {
    final r = await _food
        .from('stores')
        .select(_storeCols)
        .eq('id', id)
        .single();
    return Store.fromRow(r, url: _url);
  });

  @override
  Future<Menu> menu(String storeId) => _guard(() async {
    final cats = await _food
        .from('menu_categories')
        .select('id, name, sort')
        .eq('store_id', storeId)
        .order('sort', ascending: true);
    final items = await _food
        .from('menu_items')
        .select(
          'id, store_id, category_id, name, description, price_centavos, '
          'photo_path, is_available, sort',
        )
        .eq('store_id', storeId)
        .order('sort', ascending: true)
        .order('name', ascending: true);
    return Menu(
      categories: [for (final c in cats) MenuCategory.fromRow(c)],
      items: [for (final i in items) MenuItem.fromRow(i, url: _url)],
    );
  });

  @override
  Future<Map<String, List<String>>> findDishes(String query) =>
      _guard(() async {
        // % and _ are search signs in ilike, and * means % to PostgREST.
        final q = query.replaceAll(RegExp(r'[%_*\\]'), ' ').trim();
        if (q.length < 2) return const {};
        final rows = await _food
            .from('menu_items')
            .select('store_id, name, stores!inner(status)')
            .eq('is_available', true)
            .eq('stores.status', 'live')
            .ilike('name', '%$q%')
            .order('name', ascending: true)
            .limit(300);
        final found = <String, List<String>>{};
        for (final r in rows) {
          (found[r['store_id'] as String] ??= []).add(r['name'] as String);
        }
        return found;
      });

  @override
  Future<Store?> myStore() => _guard(() async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw const AuthFailure();
    final r = await _food
        .from('stores')
        .select(_storeCols)
        .eq('owner_id', uid)
        .maybeSingle();
    return r == null ? null : Store.fromRow(r, url: _url);
  });

  @override
  Future<String> createMyStore({
    required String name,
    required StoreKind kind,
    required String barangayCode,
    required String street,
    required double lat,
    required double lng,
    String? phone,
  }) => _guard(() async {
    final id = await _food.rpc<String>(
      'create_my_store',
      params: {
        'p_name': name,
        'p_kind': kind.name,
        'p_barangay_code': barangayCode,
        'p_street': street,
        'p_lat': lat,
        'p_lng': lng,
        'p_phone': phone,
      },
    );
    return id;
  });

  @override
  Future<void> updateMyStore(String storeId, Map<String, Object?> changes) =>
      _guard(() => _food.from('stores').update(changes).eq('id', storeId));

  @override
  Future<List<StoreHours>> hours(String storeId) => _guard(() async {
    final rows = await _food
        .from('store_hours')
        .select('weekday, opens, closes')
        .eq('store_id', storeId)
        .order('weekday', ascending: true);
    return [
      for (final r in rows)
        StoreHours(
          weekday: r['weekday'] as int,
          opens: (r['opens'] as String).substring(0, 5),
          closes: (r['closes'] as String).substring(0, 5),
        ),
    ];
  });

  @override
  Future<void> saveHours(String storeId, List<StoreHours> hours) =>
      _guard(() async {
        await _food.from('store_hours').delete().eq('store_id', storeId);
        if (hours.isEmpty) return;
        await _food.from('store_hours').insert([
          for (final h in hours)
            {
              'store_id': storeId,
              'weekday': h.weekday,
              'opens': h.opens,
              'closes': h.closes,
            },
        ]);
      });

  @override
  Future<MenuCategory> addCategory(String storeId, String name, int sort) =>
      _guard(() async {
        final r = await _food
            .from('menu_categories')
            .insert({'store_id': storeId, 'name': name.trim(), 'sort': sort})
            .select('id, name, sort')
            .single();
        return MenuCategory.fromRow(r);
      });

  @override
  Future<void> renameCategory(String id, String name) => _guard(
    () => _food
        .from('menu_categories')
        .update({'name': name.trim()})
        .eq('id', id),
  );

  @override
  Future<void> deleteCategory(String id) =>
      _guard(() => _food.from('menu_categories').delete().eq('id', id));

  @override
  Future<void> saveItem(MenuItemDraft d) => _guard(() async {
    final row = {
      'store_id': d.storeId,
      'category_id': d.categoryId,
      'name': d.name.trim(),
      'description': (d.description?.trim().isEmpty ?? true)
          ? null
          : d.description!.trim(),
      'price_centavos': d.price.centavos,
      'photo_path': d.photoPath,
      'is_available': d.isAvailable,
    };
    if (d.id == null) {
      await _food.from('menu_items').insert(row);
    } else {
      await _food.from('menu_items').update(row).eq('id', d.id!);
    }
  });

  @override
  Future<void> setItemAvailable(String id, {required bool available}) => _guard(
    () => _food
        .from('menu_items')
        .update({'is_available': available})
        .eq('id', id),
  );

  @override
  Future<void> deleteItem(String id) =>
      _guard(() => _food.from('menu_items').delete().eq('id', id));

  @override
  Future<String> uploadPhoto(
    String storeId,
    List<int> bytes, {
    required String contentType,
  }) => _guard(() async {
    final path = '$storeId/${IdempotencyKey.generate().value}.webp';
    await _client.storage
        .from('media')
        .uploadBinary(
          path,
          Uint8List.fromList(bytes),
          fileOptions: FileOptions(contentType: contentType),
        );
    return path;
  });

  @override
  Future<DepositQr?> depositQr(String storeId) => _guard(() async {
    final row = await _food
        .from('deposit_qrs')
        .select()
        .eq('store_id', storeId)
        .maybeSingle();
    return row == null ? null : DepositQr.fromRow(row);
  });

  @override
  Future<void> submitDepositQr(
    String storeId,
    List<int> bytes, {
    required String contentType,
    required String accountName,
  }) => _guard(() async {
    final path = '$storeId/qr-${IdempotencyKey.generate().value}.webp';
    await _client.storage
        .from('deposit-qr')
        .uploadBinary(
          path,
          Uint8List.fromList(bytes),
          fileOptions: FileOptions(contentType: contentType),
        );
    await _food.rpc<void>(
      'submit_deposit_qr',
      params: {
        'p_store_id': storeId,
        'p_photo_path': path,
        'p_account_name': accountName.trim(),
      },
    );
  });

  @override
  Future<String> depositQrUrl(String path) => _guard(
    () => _client.storage.from('deposit-qr').createSignedUrl(path, 600),
  );

  @override
  Future<StoreAddress> storeAddress(String storeId) => _guard(() async {
    final r = await _food.rpc<Map<String, dynamic>?>(
      'my_store_address',
      params: {'p_store_id': storeId},
    );
    if (r == null) throw const RejectedFailure('This is not your store.');
    return StoreAddress.fromJson(r);
  });

  @override
  Future<bool> requestStoreMove(
    String storeId, {
    required String barangayCode,
    required String street,
    required double lat,
    required double lng,
    String? reason,
  }) => _guard(() async {
    final r = await _food.rpc<String>(
      'request_store_move',
      params: {
        'p_store_id': storeId,
        'p_barangay_code': barangayCode,
        'p_street': street,
        'p_lat': lat,
        'p_lng': lng,
        'p_reason': reason,
      },
    );
    return r == 'pending';
  });

  @override
  Future<void> cancelStoreMove(String moveId) => _guard(
    () => _food.rpc<void>('cancel_store_move', params: {'p_move_id': moveId}),
  );
}
