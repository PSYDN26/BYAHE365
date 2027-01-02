import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_notify/byahe_notify.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:byahe_web/src/app/dark_mode.dart';
import 'package:byahe_web/src/app/router.dart';
import 'package:feature_auth/feature_auth.dart';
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
    // A store's calls ring in every mode: POS is the default (D43), so a store
    // with one device would never hear a call (B365-066).
    final ready = ref.watch(backendStatusProvider) == BackendStatus.ready;
    final merchant =
        ready && ref.watch(authSessionProvider).value?.role == AppRole.merchant;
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
        child: AccountWatch(
          child: PushHandler(
            messengerKey: messengerKey,
            onMessage: () => refreshNotifications(ref),
            onOpen: (m) {
              final id = m.orderId;
              if (id == null) return;
              if (m.isChat &&
                  ref.read(storePopupsProvider.notifier).openChat(id)) {
                return;
              }
              unawaited(
                router.push(
                  m.isChat ? OrderPaths.chat(id) : OrderPaths.order(id),
                ),
              );
            },
            shownElsewhere: (m) =>
                m.isChat &&
                (ref.read(storePopupsProvider.notifier).canShow?.call() ??
                    false),
            // In-app calls ring here while the app is open (B365-033); when it is
            // closed the push rings (B365-066).
            child: IncomingCallWatcher(
              enabled: merchant,
              onIncoming: (id, {required answer}) {
                // A small window: the orders stay in view (B365-096).
                if (ref
                    .read(storePopupsProvider.notifier)
                    .openCall(id, incoming: true, answer: answer)) {
                  return;
                }
                unawaited(
                  router.push(
                    CallPaths.call(id, incoming: true, answer: answer),
                  ),
                );
              },
              child: Column(
                children: [
                  if (merchant) const CallAlertsCard(),
                  Expanded(child: child ?? const SizedBox.shrink()),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
