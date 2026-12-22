import 'dart:typed_data';

import 'package:byahe_core/byahe_core.dart';
import 'package:feature_orders/src/data/order_providers.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:feature_profile/feature_profile.dart';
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
  const HomeContent({
    required this.banners,
    required this.featured,
    this.reasons = const {},
  });

  final List<HomeBanner> banners;
  final List<Store> featured;

  /// Automatic mode (D21): up to 2 short reasons per store id,
  /// e.g. "You ordered 3x", "Near you".
  final Map<String, List<String>> reasons;
}

/// Featured food settings (D21). Weights are 0 to 100.
@immutable
class HomeSettings {
  const HomeSettings({
    this.automatic = false,
    this.count = 5,
    this.wOrders = 35,
    this.wRecommend = 20,
    this.wDistance = 25,
    this.wReviews = 20,
  });

  factory HomeSettings.fromRow(Map<String, dynamic> r) => HomeSettings(
    automatic: r['featured_mode'] == 'auto',
    count: (r['featured_count'] as num).toInt(),
    wOrders: (r['w_orders'] as num).toInt(),
    wRecommend: (r['w_recommend'] as num).toInt(),
    wDistance: (r['w_distance'] as num).toInt(),
    wReviews: (r['w_reviews'] as num).toInt(),
  );

  final bool automatic;
  final int count;
  final int wOrders;
  final int wRecommend;
  final int wDistance;
  final int wReviews;

  bool get valid =>
      count >= 3 &&
      count <= 5 &&
      wOrders + wRecommend + wDistance + wReviews > 0;

  HomeSettings copyWith({
    bool? automatic,
    int? count,
    int? wOrders,
    int? wRecommend,
    int? wDistance,
    int? wReviews,
  }) => HomeSettings(
    automatic: automatic ?? this.automatic,
    count: count ?? this.count,
    wOrders: wOrders ?? this.wOrders,
    wRecommend: wRecommend ?? this.wRecommend,
    wDistance: wDistance ?? this.wDistance,
    wReviews: wReviews ?? this.wReviews,
  );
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
      'logo_path, cover_path, accepting_orders, prep_minutes, delivery_limit_m, '
      'deposit_threshold_centavos, deposit_kind, deposit_value, '
      'rating_avg, rating_count';

  /// [lat]/[lng] = the customer's delivery point, for the distance factor.
  Future<HomeContent> load({double? lat, double? lng}) => _guard(() async {
    final banners = await _client
        .schema('core')
        .from('home_banners')
        .select()
        .order('sort', ascending: true);
    // D21: the server picks (manual list or automatic score). An empty answer
    // or an error falls back to the older client-side list below.
    try {
      final rows = await _client
          .schema('food')
          .rpc<List<dynamic>>(
            'home_suggestions',
            params: {'p_kind': 'restaurant', 'p_lat': lat, 'p_lng': lng},
          );
      final picked = rows.whereType<Map<String, dynamic>>().toList();
      if (picked.isNotEmpty) {
        final ids = [for (final r in picked) r['store_id'] as String];
        final stores = [
          for (final r
              in await _client
                  .schema('food')
                  .from('stores')
                  .select(_storeCols)
                  .eq('status', 'live')
                  .inFilter('id', ids))
            Store.fromRow(r, url: _url),
        ]..sort((a, b) => ids.indexOf(a.id).compareTo(ids.indexOf(b.id)));
        return HomeContent(
          banners: [for (final b in banners) _banner(b)],
          featured: stores,
          reasons: {
            for (final r in picked)
              r['store_id'] as String: [
                for (final x in (r['reasons'] as List?) ?? const []) '$x',
              ],
          },
        );
      }
    } on PostgrestException catch (_) {
      // Fall back below.
    }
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

  Future<HomeSettings> settings() => _guard(() async {
    final row = await _client
        .schema('core')
        .from('home_settings')
        .select()
        .maybeSingle();
    return row == null ? const HomeSettings() : HomeSettings.fromRow(row);
  });

  Future<void> saveSettings(HomeSettings s) => _guard(
    () => _client
        .schema('core')
        .rpc<void>(
          'admin_save_home_settings',
          params: {
            'p_mode': s.automatic ? 'auto' : 'manual',
            'p_count': s.count,
            'p_w_orders': s.wOrders,
            'p_w_recommend': s.wRecommend,
            'p_w_distance': s.wDistance,
            'p_w_reviews': s.wReviews,
          },
        ),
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

/// The customer's delivery point: default saved address (or the first one).
/// Null for guests, when offline, or when no address has a pin.
final deliveryPointProvider = FutureProvider<({double lat, double lng})?>((
  ref,
) async {
  try {
    final list = await ref.watch(myAddressesProvider.future);
    final a = list.where((x) => x.isDefault).firstOrNull ?? list.firstOrNull;
    if (a?.lat != null && a?.lng != null) return (lat: a!.lat!, lng: a.lng!);
  } on Object catch (_) {
    // Guest or offline.
  }
  return null;
});

final homeContentProvider = FutureProvider<HomeContent>((ref) async {
  // Distance factor uses the delivery point, when there is one.
  final at = await ref.watch(deliveryPointProvider.future);
  return ref.watch(homeRepositoryProvider).load(lat: at?.lat, lng: at?.lng);
});

/// Live stores for the customer, without stores that surely cannot deliver
/// to the delivery point (smart service areas). The server still checks the
/// real road distance when the order is placed.
// ignore: specify_nonobvious_property_types, Riverpod 3 has no public family type name.
final nearbyStoresProvider = FutureProvider.family<List<Store>, StoreKind>((
  ref,
  kind,
) async {
  final all = await ref.watch(liveStoresProvider(kind).future);
  final at = await ref.watch(deliveryPointProvider.future);
  if (at == null) return all;
  return [
    for (final s in all)
      if (!s.surelyTooFar(at.lat, at.lng)) s,
  ];
});
