import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_web/src/home/home_screen.dart';
import 'package:byahe_web/src/start/start_screen.dart';
import 'package:feature_admin/feature_admin.dart';
import 'package:feature_auth/feature_auth.dart';
import 'package:feature_orders/feature_orders.dart';
import 'package:feature_profile/feature_profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// App routes. Account pages and guards come from feature_auth.
final routerProvider = Provider<GoRouter>((ref) {
  final ready = ref.watch(backendStatusProvider) == BackendStatus.ready;
  final config = ref.watch(authConfigProvider);
  final auth = ready ? ref.watch(authRepositoryProvider) : null;
  final refresh = auth == null ? null : RefreshStream(auth.sessions());
  final router = GoRouter(
    refreshListenable: refresh,
    redirect: (context, state) => authRedirect(
      location: state.uri.toString(),
      session: auth?.current,
      config: config,
      backendReady: ready,
    ),
    routes: [
      GoRoute(
        path: StartScreen.path,
        builder: (context, state) => const StartScreen(),
      ),
      GoRoute(
        path: HomeScreen.path,
        builder: (context, state) => const HomeScreen(),
      ),
      ...authRoutes(),
      ...profileRoutes(),
      ...merchantOrderRoutes(),
      GoRoute(
        path: '/account',
        builder: (context, state) => Scaffold(
          appBar: AppBar(title: const Text('My account')),
          body: const ProfileView(
            showAddresses: false,
            extra: [WipeTestDataCard()],
          ),
        ),
      ),
    ],
  );
  ref.onDispose(() {
    router.dispose();
    refresh?.dispose();
  });
  return router;
});
