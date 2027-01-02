import 'package:byahe_core/byahe_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Pick-up fees this store took in cash and still owes Byahe365 (B365-073).
// ignore: specify_nonobvious_property_types, Riverpod 3 has no public family type name.
final storeFeesOwedProvider = FutureProvider.autoDispose.family<Money, String>((
  ref,
  storeId,
) async {
  ref.watch(authSessionProvider.select((s) => s.value?.userId));
  try {
    final r = await ref
        .watch(supabaseClientProvider)
        .schema('food')
        .rpc<Map<String, dynamic>>(
          'my_store_fees',
          params: {'p_store': storeId},
        );
    return Money((r['owed_centavos'] as num).toInt());
  } on Exception catch (_) {
    throw const NetworkFailure();
  }
});
