import 'package:byahe_core/byahe_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Merchant promotions (B365-050, D39). The server works out every price;
/// these types only carry what it answered.
enum PromoKind {
  auto('auto', 'Automatic'),
  voucher('voucher', 'Voucher');

  const PromoKind(this.wire, this.label);
  final String wire;
  final String label;

  static PromoKind fromWire(String? v) => v == 'voucher' ? voucher : auto;
}

enum PromoStatus {
  active('active', 'Active'),
  paused('paused', 'Paused'),
  ended('ended', 'Ended');

  const PromoStatus(this.wire, this.label);
  final String wire;
  final String label;

  static PromoStatus fromWire(String? v) =>
      values.firstWhere((s) => s.wire == v, orElse: () => active);
}

DateTime _date(Object? v) => DateTime.parse(v! as String);
List<String> _ids(Object? v) => [
  for (final x in (v as List?) ?? const []) '$x',
];
Money? _money(Object? v) => v is num ? Money(v.toInt()) : null;
int? _int(Object? v) => v is num ? v.toInt() : null;

/// A promotion the customer can see on a store page.
@immutable
class StorePromo {
  const StorePromo({
    required this.id,
    required this.kind,
    required this.title,
    required this.percent,
    required this.endsOn,
    required this.itemIds,
    this.minSpend,
    this.claimed = false,
  });

  factory StorePromo.fromJson(Map<String, dynamic> j) => StorePromo(
    id: j['id'] as String,
    kind: PromoKind.fromWire(j['kind'] as String?),
    title: j['title'] as String,
    percent: (j['percent'] as num).toInt(),
    endsOn: _date(j['ends_on']),
    itemIds: _ids(j['item_ids']),
    minSpend: _money(j['min_spend_centavos']),
    claimed: j['claimed'] == true,
  );

  final String id;
  final PromoKind kind;
  final String title;
  final int percent;
  final DateTime endsOn;
  final List<String> itemIds;
  final Money? minSpend;
  final bool claimed;
}

/// Display only: the biggest live automatic discount on an item. The cart
/// and the order use the server's price.
int autoPercentFor(String itemId, List<StorePromo> promos) {
  var best = 0;
  for (final p in promos) {
    if (p.kind == PromoKind.auto && p.itemIds.contains(itemId)) {
      if (p.percent > best) best = p.percent;
    }
  }
  return best;
}

/// The same rounding as the server: the discount is rounded down.
Money discounted(Money price, int percent) =>
    Money(price.centavos - (price.centavos * percent) ~/ 100);

/// A voucher the customer claimed for a store.
@immutable
class MyVoucher {
  const MyVoucher({
    required this.id,
    required this.title,
    required this.percent,
    required this.endsOn,
    required this.itemIds,
    required this.usable,
    this.minSpend,
    this.usesLeft,
    this.reason,
  });

  factory MyVoucher.fromJson(Map<String, dynamic> j) => MyVoucher(
    id: j['id'] as String,
    title: j['title'] as String,
    percent: (j['percent'] as num).toInt(),
    endsOn: _date(j['ends_on']),
    itemIds: _ids(j['item_ids']),
    usable: j['usable'] == true,
    minSpend: _money(j['min_spend_centavos']),
    usesLeft: _int(j['uses_left']),
    reason: j['reason'] as String?,
  );

  final String id;
  final String title;
  final int percent;
  final DateTime endsOn;
  final List<String> itemIds;
  final bool usable;
  final Money? minSpend;
  final int? usesLeft;
  final String? reason;
}

/// The server's price for a cart (same rules as placing the order).
@immutable
class CartPrice {
  const CartPrice({
    required this.listTotal,
    required this.itemsTotal,
    required this.discount,
    required this.voucherApplied,
    this.unitPrices = const {},
    this.voucherMessage,
  });

  factory CartPrice.fromJson(Map<String, dynamic> j) => CartPrice(
    listTotal: Money((j['list_total_centavos'] as num).toInt()),
    itemsTotal: Money((j['items_total_centavos'] as num).toInt()),
    discount: Money((j['discount_centavos'] as num).toInt()),
    voucherApplied: j['voucher_applied'] == true,
    voucherMessage: j['voucher_message'] as String?,
    unitPrices: {
      for (final l in (j['lines'] as List?) ?? const [])
        (l as Map)['menu_item_id'] as String: (
          price: Money((l['unit_price_centavos'] as num).toInt()),
          percent: (l['percent'] as num).toInt(),
        ),
    },
  );

  final Money listTotal;
  final Money itemsTotal;
  final Money discount;
  final bool voucherApplied;

  /// Why the chosen voucher did not apply, when it did not.
  final String? voucherMessage;
  final Map<String, ({Money price, int percent})> unitPrices;
}

/// A promotion as the merchant manages it.
@immutable
class Promotion {
  const Promotion({
    required this.id,
    required this.kind,
    required this.title,
    required this.percent,
    required this.startsOn,
    required this.endsOn,
    required this.status,
    required this.live,
    required this.itemIds,
    this.code,
    this.usesPerCustomer,
    this.totalUses,
    this.claimLimit,
    this.minSpend,
    this.isPublic = true,
    this.claims = 0,
    this.uses = 0,
    this.storeName,
  });

  factory Promotion.fromJson(Map<String, dynamic> j) => Promotion(
    id: j['id'] as String,
    kind: PromoKind.fromWire(j['kind'] as String?),
    title: j['title'] as String,
    percent: (j['percent'] as num).toInt(),
    startsOn: _date(j['starts_on']),
    endsOn: _date(j['ends_on']),
    status: PromoStatus.fromWire(j['status'] as String?),
    live: j['live'] == true,
    itemIds: _ids(j['item_ids']),
    code: j['code'] as String?,
    usesPerCustomer: _int(j['uses_per_customer']),
    totalUses: _int(j['total_uses']),
    claimLimit: _int(j['claim_limit']),
    minSpend: _money(j['min_spend_centavos']),
    isPublic: j['is_public'] != false,
    claims: _int(j['claims']) ?? 0,
    uses: _int(j['uses']) ?? 0,
    storeName: j['store_name'] as String?,
  );

  final String id;
  final PromoKind kind;
  final String title;
  final int percent;
  final DateTime startsOn;
  final DateTime endsOn;
  final PromoStatus status;

  /// Active and today is between the dates (Manila).
  final bool live;
  final List<String> itemIds;
  final String? code;
  final int? usesPerCustomer;
  final int? totalUses;
  final int? claimLimit;
  final Money? minSpend;
  final bool isPublic;
  final int claims;
  final int uses;
  final String? storeName;

  /// Plain words for the list: Live, Starts 1 Jan, Paused, Ended.
  String get stateLabel {
    if (status != PromoStatus.active) return status.label;
    if (live) return 'Live';
    return DateTime.now().isBefore(startsOn) ? 'Scheduled' : 'Ended';
  }
}

/// What the merchant fills in. Kind and code are fixed after saving.
@immutable
class PromotionDraft {
  const PromotionDraft({
    required this.kind,
    required this.title,
    required this.percent,
    required this.startsOn,
    required this.endsOn,
    required this.itemIds,
    this.id,
    this.code,
    this.usesPerCustomer,
    this.totalUses,
    this.claimLimit,
    this.minSpend,
    this.isPublic = true,
  });

  final String? id;
  final PromoKind kind;
  final String title;
  final String? code;
  final int percent;
  final DateTime startsOn;
  final DateTime endsOn;
  final Set<String> itemIds;
  final int? usesPerCustomer;
  final int? totalUses;
  final int? claimLimit;
  final Money? minSpend;
  final bool isPublic;

  static String _d(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  Map<String, dynamic> toJson() => {
    'id': ?id,
    'kind': kind.wire,
    'title': title.trim(),
    if (kind == PromoKind.voucher) 'code': code?.trim().toUpperCase(),
    'percent': percent,
    'starts_on': _d(startsOn),
    'ends_on': _d(endsOn),
    'item_ids': itemIds.toList(),
    'uses_per_customer': usesPerCustomer,
    'total_uses': totalUses,
    'claim_limit': claimLimit,
    'min_spend_centavos': minSpend?.centavos,
    'is_public': isPublic,
  };

  /// The same checks as the server, so the form can say what is wrong.
  String? problem() {
    final t = title.trim();
    if (t.isEmpty || t.length > 60) return 'Give it a name (up to 60 letters).';
    if (percent < 1 || percent > 90) return 'The discount must be 1% to 90%.';
    if (endsOn.isBefore(startsOn)) return 'The end date is before the start.';
    if (itemIds.isEmpty) return 'Choose at least one item.';
    if (kind == PromoKind.voucher &&
        !RegExp(r'^[A-Za-z0-9]{4,20}$').hasMatch(code?.trim() ?? '')) {
      return 'The code needs 4 to 20 letters or numbers.';
    }
    return null;
  }
}

abstract interface class PromotionRepository {
  Future<List<StorePromo>> storePromos(String storeId);
  Future<void> claim(String storeId, {String? code, String? voucherId});
  Future<List<MyVoucher>> myVouchers(String storeId);
  Future<CartPrice> priceCart(
    String storeId,
    List<({String menuItemId, int qty})> items, {
    String? voucherId,
  });
  Future<List<Promotion>> mine();

  /// Staff: every promotion (CSR and up); pausing needs manager and up.
  Future<List<Promotion>> all();
  Future<Promotion> save(PromotionDraft draft);
  Future<Promotion> setStatus(String id, PromoStatus status);
}

class SupabasePromotionRepository implements PromotionRepository {
  SupabasePromotionRepository(this._client);
  final SupabaseClient _client;

  SupabaseQuerySchema get _food => _client.schema('food');

  static String message(String code) => switch (code) {
    'bad_percent' => 'The discount must be 1% to 90%.',
    'bad_dates' => 'Check the dates. The end cannot be in the past.',
    'bad_code' => 'The code needs 4 to 20 letters or numbers.',
    'code_taken' => 'Your store already has a voucher with this code.',
    'no_items' || 'bad_items' => 'Choose items from your menu.',
    'bad_title' => 'Give it a name (up to 60 letters).',
    'ended' => 'This promotion has ended and cannot change.',
    'voucher_not_found' => 'No live voucher with this code at this store.',
    'voucher_sold_out' => 'This voucher has run out.',
    'own_store' => "You cannot use your own store's voucher.",
    'not_allowed' => 'You cannot do this with this account.',
    _ => 'Something went wrong. Please try again.',
  };

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on PostgrestException catch (e) {
      throw RejectedFailure(message(e.message), code: e.message);
    } on AuthException {
      throw const AuthFailure();
    } on Exception {
      throw const NetworkFailure();
    }
  }

  List<Map<String, dynamic>> _list(Object? r) => [
    for (final x in (r as List?) ?? const [])
      Map<String, dynamic>.from(x as Map),
  ];

  @override
  Future<List<StorePromo>> storePromos(String storeId) => _guard(() async {
    final r = await _food.rpc<dynamic>(
      'store_promotions',
      params: {'p_store': storeId},
    );
    return [for (final j in _list(r)) StorePromo.fromJson(j)];
  });

  @override
  Future<void> claim(String storeId, {String? code, String? voucherId}) =>
      _guard(
        () => _food.rpc<dynamic>(
          'claim_voucher',
          params: {
            'p_store': storeId,
            'p_code': code,
            'p_voucher': voucherId,
          },
        ),
      );

  @override
  Future<List<MyVoucher>> myVouchers(String storeId) => _guard(() async {
    final r = await _food.rpc<dynamic>(
      'my_vouchers',
      params: {'p_store': storeId},
    );
    return [for (final j in _list(r)) MyVoucher.fromJson(j)];
  });

  @override
  Future<CartPrice> priceCart(
    String storeId,
    List<({String menuItemId, int qty})> items, {
    String? voucherId,
  }) => _guard(() async {
    final r = await _food.rpc<dynamic>(
      'price_cart',
      params: {
        'p_store': storeId,
        'p_items': [
          for (final i in items) {'menu_item_id': i.menuItemId, 'qty': i.qty},
        ],
        'p_voucher': voucherId,
      },
    );
    // A reply in an unexpected shape: say so instead of crashing.
    if (r is! Map) throw const UnexpectedFailure();
    return CartPrice.fromJson(Map<String, dynamic>.from(r));
  });

  @override
  Future<List<Promotion>> mine() => _guard(() async {
    final r = await _food.rpc<dynamic>('my_promotions');
    return [for (final j in _list(r)) Promotion.fromJson(j)];
  });

  @override
  Future<List<Promotion>> all() => _guard(() async {
    final r = await _food.rpc<dynamic>('admin_promotions');
    return [for (final j in _list(r)) Promotion.fromJson(j)];
  });

  @override
  Future<Promotion> save(PromotionDraft draft) => _guard(() async {
    final r = await _food.rpc<dynamic>(
      'save_promotion',
      params: {'p': draft.toJson()},
    );
    return Promotion.fromJson(Map<String, dynamic>.from(r as Map));
  });

  @override
  Future<Promotion> setStatus(String id, PromoStatus status) =>
      _guard(() async {
        final r = await _food.rpc<dynamic>(
          'set_promotion_status',
          params: {'p_id': id, 'p_status': status.wire},
        );
        return Promotion.fromJson(Map<String, dynamic>.from(r as Map));
      });
}

final promotionRepositoryProvider = Provider<PromotionRepository>(
  (ref) => SupabasePromotionRepository(ref.watch(supabaseClientProvider)),
);

// ignore: specify_nonobvious_property_types, Riverpod 3 has no public family type name.
final storePromosProvider = FutureProvider.autoDispose
    .family<List<StorePromo>, String>(
      (ref, storeId) =>
          ref.watch(promotionRepositoryProvider).storePromos(storeId),
    );

// ignore: specify_nonobvious_property_types, Riverpod 3 has no public family type name.
final myVouchersProvider = FutureProvider.autoDispose
    .family<List<MyVoucher>, String>(
      (ref, storeId) =>
          ref.watch(promotionRepositoryProvider).myVouchers(storeId),
    );

// ignore: specify_nonobvious_property_types, Riverpod 3 autoDispose type.
final myPromotionsProvider = FutureProvider.autoDispose<List<Promotion>>(
  (ref) => ref.watch(promotionRepositoryProvider).mine(),
);

// ignore: specify_nonobvious_property_types, Riverpod 3 autoDispose type.
final allPromotionsProvider = FutureProvider.autoDispose<List<Promotion>>(
  (ref) => ref.watch(promotionRepositoryProvider).all(),
);
