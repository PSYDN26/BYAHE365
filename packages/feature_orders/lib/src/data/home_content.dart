import 'dart:typed_data';

import 'package:byahe_core/byahe_core.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meta/meta.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

@immutable
class HomeBanner {
  const HomeBanner({
    required this.id,
    required this.title,
    required this.photoPath,
    required this.photoUrl,
    required this.isActive,
    this.subtitle,
    this.storeId,
    this.service,
    this.sort = 0,
  });

  final String id;
  final String title;
  final String? subtitle;
  final String photoPath;
  final String photoUrl;
  final String? storeId;
  final ServiceKind? service;
  final bool isActive;
  final int sort;
}

/// What the customer home shows (D20). Featured stores fall back to the
/// best-rated live stores when the admin picked none.
@immutable
class HomeContent {
  const HomeContent({required this.banners, required this.featured});

  final List<HomeBanner> banners;
  final List<Store> featured;
}

class HomeRepository {
  HomeRepository(this._client);
  final SupabaseClient _client;

  String _url(String p) => _client.storage.from('media').getPublicUrl(p);

  HomeBanner _banner(Map<String, dynamic> r) => HomeBanner(
    id: r['id'] as String,
    title: r['title'] as String,
    subtitle: r['subtitle'] as String?,
    photoPath: r['photo_path'] as String,
    photoUrl: _url(r['photo_path'] as String),
    storeId: r['link_store_id'] as String?,
    service: switch (r['link_service']) {
      final String s => ServiceKind.values.byName(s),
      _ => null,
    },
    isActive: r['is_active'] as bool? ?? true,
    sort: r['sort'] as int? ?? 0,
  );

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on PostgrestException catch (e) {
      throw e.code == '42501'
          ? const RejectedFailure('Your role cannot do this.')
          : const NetworkFailure();
    } on StorageException catch (_) {
      throw const RejectedFailure('Photo upload failed. Use a smaller photo.');
    } on Exception catch (_) {
      throw const NetworkFailure();
    }
  }

  static const _storeCols =
      'id, kind, status, name, description, phone, street, lat, lng, '
      'logo_path, cover_path, accepting_orders, prep_minutes, '
      'deposit_threshold_centavos, deposit_kind, deposit_value, '
      'rating_avg, rating_count';

  Future<HomeContent> load() => _guard(() async {
    final banners = await _client
        .schema('core')
        .from('home_banners')
        .select()
        .order('sort', ascending: true);
    final picks = await _client
        .schema('core')
        .from('home_featured')
        .select('store_id, sort')
        .order('sort', ascending: true);
    final ids = [for (final p in picks) p['store_id'] as String];
    var q = _client
        .schema('food')
        .from('stores')
        .select(_storeCols)
        .eq('status', 'live');
    q = ids.isEmpty ? q : q.inFilter('id', ids);
    final rows = await q
        .order('rating_avg', ascending: false, nullsFirst: false)
        .limit(10);
    final stores = [for (final r in rows) Store.fromRow(r, url: _url)];
    if (ids.isNotEmpty) {
      stores.sort((a, b) => ids.indexOf(a.id).compareTo(ids.indexOf(b.id)));
    }
    return HomeContent(
      banners: [for (final b in banners) _banner(b)],
      featured: stores,
    );
  });

  // Admin (manager and up): every banner, including inactive ones.
  Future<List<HomeBanner>> allBanners() => _guard(() async {
    final rows = await _client
        .schema('core')
        .from('home_banners')
        .select()
        .order('sort', ascending: true);
    return [for (final r in rows) _banner(r)];
  });

  Future<void> addBanner({
    required String title,
    required Uint8List photo,
    required String contentType,
    String? subtitle,
    String? storeId,
    ServiceKind? service,
    int sort = 0,
  }) => _guard(() async {
    final ext = contentType == 'image/webp' ? 'webp' : 'jpg';
    final path = 'home/${IdempotencyKey.generate().value}.$ext';
    await _client.storage
        .from('media')
        .uploadBinary(
          path,
          photo,
          fileOptions: FileOptions(contentType: contentType),
        );
    await _client.schema('core').from('home_banners').insert({
      'title': title.trim(),
      'subtitle': subtitle?.trim(),
      'photo_path': path,
      'link_store_id': storeId,
      'link_service': service?.name,
      'sort': sort,
    });
  });

  Future<void> setBannerActive(String id, {required bool active}) => _guard(
    () => _client
        .schema('core')
        .from('home_banners')
        .update({'is_active': active})
        .eq('id', id),
  );

  Future<void> deleteBanner(String id) => _guard(
    () => _client.schema('core').from('home_banners').delete().eq('id', id),
  );

  Future<List<String>> featuredIds() => _guard(() async {
    final rows = await _client
        .schema('core')
        .from('home_featured')
        .select('store_id')
        .order('sort', ascending: true);
    return [for (final r in rows) r['store_id'] as String];
  });

  Future<void> saveFeatured(List<String> storeIds) => _guard(() async {
    final t = _client.schema('core').from('home_featured');
    await t.delete().neq('store_id', '00000000-0000-0000-0000-000000000000');
    if (storeIds.isEmpty) return;
    await t.insert([
      for (var i = 0; i < storeIds.length; i++)
        {'store_id': storeIds[i], 'sort': i},
    ]);
  });
}

final homeRepositoryProvider = Provider<HomeRepository>(
  (ref) => HomeRepository(ref.watch(supabaseClientProvider)),
);

final homeContentProvider = FutureProvider<HomeContent>(
  (ref) => ref.watch(homeRepositoryProvider).load(),
);
