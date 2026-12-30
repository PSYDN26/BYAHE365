import 'dart:async';
import 'dart:typed_data';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_partner/src/app/router.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_auth/feature_auth.dart';
import 'package:feature_auth/testing.dart';
import 'package:feature_profile/feature_profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _NoKyc implements KycRepository {
  @override
  Future<List<KycDocument>> mine() async => const [];

  @override
  Future<String> submit(
    KycDocType type,
    Uint8List bytes, {
    required String mimeType,
  }) async => 'doc';

  @override
  Future<void> saveChecks(
    String docId,
    Map<String, Object?> hints, {
    String? idNumber,
  }) async {}

  @override
  Future<IdentityState> identity() async => IdentityState.todo;

  @override
  Future<String> checkFaces() async => 'none';
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  // The token's role is the account's first role (customer here). The rider
  // app must still treat the account as a pending rider.
  for (final (name, session) in [
    (
      'rider only',
      const AuthSession(
        userId: 'u',
        role: AppRole.deliveryRider,
        status: AccountStatus.pendingReview,
        roles: {AppRole.deliveryRider: AccountStatus.pendingReview},
      ),
    ),
    (
      'customer who applied as rider',
      const AuthSession(
        userId: 'u',
        role: AppRole.customer,
        status: AccountStatus.active,
        roles: {
          AppRole.customer: AccountStatus.active,
          AppRole.deliveryRider: AccountStatus.pendingReview,
        },
      ),
    ),
  ]) {
    testWidgets('$name: documents page stays after a token refresh', (
      tester,
    ) async {
      final auth = FakeAuthRepository(initial: session);
      final c = ProviderContainer(
        overrides: [
          backendStatusProvider.overrideWithValue(BackendStatus.ready),
          authRepositoryProvider.overrideWithValue(auth),
          authConfigProvider.overrideWithValue(
            const AuthConfig(app: ByaheApp.partner, tagline: 't'),
          ),
          currentAppProvider.overrideWithValue(ByaheApp.partner),
          kycRepositoryProvider.overrideWithValue(_NoKyc()),
        ],
      );
      addTearDown(c.dispose);
      final r = c.read(routerProvider);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: MaterialApp.router(
            theme: buildByaheTheme(),
            routerConfig: r,
          ),
        ),
      );
      r.go(AuthPaths.pending);
      await tester.pump();
      expect(r.state.matchedLocation, AuthPaths.pending);

      unawaited(r.push(AuthPaths.documents));
      await tester.pump();
      expect(r.state.matchedLocation, AuthPaths.documents);

      auth.emit(session);
      await tester.pump();
      await tester.pump();
      expect(r.state.matchedLocation, AuthPaths.documents);
    });
  }
}
