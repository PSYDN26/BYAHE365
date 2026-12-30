import 'package:byahe_core/byahe_core.dart';
import 'package:feature_profile/src/data/supabase_repositories.dart';
import 'package:feature_profile/src/domain/models.dart';
import 'package:feature_profile/src/domain/repositories.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => SupabaseProfileRepository(ref.watch(supabaseClientProvider)),
);
final placeRepositoryProvider = Provider<PlaceRepository>(
  (ref) => SupabasePlaceRepository(ref.watch(supabaseClientProvider)),
);
final addressRepositoryProvider = Provider<AddressRepository>(
  (ref) => SupabaseAddressRepository(ref.watch(supabaseClientProvider)),
);
final kycRepositoryProvider = Provider<KycRepository>(
  (ref) => SupabaseKycRepository(ref.watch(supabaseClientProvider)),
);

// The my... providers load again when another person signs in on this device.

/// Re-read after edits with `ref.invalidate(...)`.
final myProfileProvider = FutureProvider<Profile>((ref) {
  ref.watch(authSessionProvider.select((s) => s.value?.userId));
  return ref.watch(profileRepositoryProvider).myProfile();
});

/// Asked again each time the profile page opens, so an approval or a
/// suspension in another app shows without logging out.
// Riverpod 3 does not export a public name for this type.
// ignore: specify_nonobvious_property_types
final myRolesProvider = FutureProvider.autoDispose<Map<AppRole, AccountStatus>>(
  (ref) {
    ref.watch(authSessionProvider.select((s) => s.value?.userId));
    return ref.watch(profileRepositoryProvider).myRoles();
  },
);
final myAddressesProvider = FutureProvider<List<SavedAddress>>((ref) {
  ref.watch(authSessionProvider.select((s) => s.value?.userId));
  return ref.watch(addressRepositoryProvider).list();
});
final serviceCitiesProvider = FutureProvider<List<Place>>(
  (ref) => ref.watch(placeRepositoryProvider).serviceCities(),
);
// Riverpod 3 does not export a public name for this type.
// ignore: specify_nonobvious_property_types
final barangaysProvider = FutureProvider.family<List<Place>, String>(
  (ref, cityCode) => ref.watch(placeRepositoryProvider).barangays(cityCode),
);
final myKycProvider = FutureProvider<List<KycDocument>>((ref) {
  ref.watch(authSessionProvider.select((s) => s.value?.userId));
  return ref.watch(kycRepositoryProvider).mine();
});

/// Step 1 of every account: ID and live selfie (B365-082).
final myIdentityProvider = FutureProvider<IdentityState>((ref) {
  ref.watch(authSessionProvider.select((s) => s.value?.userId));
  return ref.watch(kycRepositoryProvider).identity();
});

/// Server-side COD eligibility; fail closed if it cannot be confirmed.
final myCodEligibleProvider = FutureProvider<bool>((ref) {
  ref.watch(authSessionProvider.select((s) => s.value?.userId));
  return ref
      .watch(supabaseClientProvider)
      .schema('core')
      .rpc<bool>('my_cod_eligible');
});

/// The limits while cash orders are on without a staff check. Null when there
/// are none (staff approved, or no cash orders yet).
final myCodLimitsProvider = FutureProvider<CodLimits?>((ref) async {
  if (!await ref.watch(myCodEligibleProvider.future)) return null;
  final r = await ref
      .watch(supabaseClientProvider)
      .schema('core')
      .rpc<Map<String, dynamic>>('my_cod_status');
  return r['level'] == 'limited'
      ? CodLimits(
          maxOrderCentavos: (r['max_order_centavos'] as num).toInt(),
          maxOpenOrders: (r['max_open_orders'] as num).toInt(),
        )
      : null;
});
