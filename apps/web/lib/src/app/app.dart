import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_notify/byahe_notify.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:byahe_web/src/app/dark_mode.dart';
import 'package:byahe_web/src/app/router.dart';
import 'package:feature_orders/feature_orders.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Root widget of the Byahe365 Partners.
class PartnersWebApp extends ConsumerWidget {
  const PartnersWebApp({super.key});

  static final messengerKey = GlobalKey<ScaffoldMessengerState>();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final env = ref.watch(appEnvProvider);
    final router = ref.watch(routerProvider);
    // Stores take calls on the front-of-house or one-phone device (D30).
    final ready = ref.watch(backendStatusProvider) == BackendStatus.ready;
    final role = ready ? ref.watch(authSessionProvider).value?.role : null;
    final mode = role == AppRole.merchant
        ? ref.watch(storeModeProvider).value
        : null;
    final callsOn = mode == StoreMode.foh || mode == StoreMode.onePhone;
    return MaterialApp.router(
      title: 'Byahe365 Partners',
      debugShowCheckedModeBanner: false,
      theme: ref.watch(darkModeOnProvider)
          ? buildByaheTheme(BPalette.dark)
          : buildByaheTheme(),
      routerConfig: router,
      scaffoldMessengerKey: messengerKey,
      builder: (context, child) => StageBanner(
        label: env.isProd ? null : env.stage.name,
        buildLabel: BuildInfo.label(),
        child: PushHandler(
          messengerKey: messengerKey,
          onOpen: (m) {
            final id = m.orderId;
            if (id == null) return;
            unawaited(
              router.push(
                m.isChat ? OrderPaths.chat(id) : OrderPaths.order(id),
              ),
            );
          },
          // In-app calls ring here while the app is open (B365-033).
          child: IncomingCallWatcher(
            enabled: callsOn,
            onIncoming: (id) =>
                unawaited(router.push(CallPaths.call(id, incoming: true))),
            child: child ?? const SizedBox.shrink(),
          ),
        ),
      ),
    );
  }
}
