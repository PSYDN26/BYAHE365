import 'package:feature_profile/src/domain/models.dart';
import 'package:feature_profile/src/presentation/address_screens.dart';
import 'package:feature_profile/src/presentation/kyc_screen.dart';
import 'package:go_router/go_router.dart';

abstract final class ProfilePaths {
  static const addresses = '/profile/addresses';
  static const newAddress = '/profile/addresses/new';
  static const editAddress = '/profile/addresses/edit';
  static const documents = '/profile/documents';
}

/// Routes to add to an app's GoRouter.
List<RouteBase> profileRoutes() => [
  GoRoute(
    path: ProfilePaths.addresses,
    builder: (context, state) => const AddressListScreen(),
  ),
  GoRoute(
    path: ProfilePaths.newAddress,
    builder: (context, state) => const AddressFormScreen(),
  ),
  GoRoute(
    path: ProfilePaths.editAddress,
    redirect: (context, state) =>
        state.extra is SavedAddress ? null : ProfilePaths.addresses,
    builder: (context, state) =>
        AddressFormScreen(existing: state.extra! as SavedAddress),
  ),
  GoRoute(
    path: ProfilePaths.documents,
    builder: (context, state) => const KycScreen(),
  ),
];
