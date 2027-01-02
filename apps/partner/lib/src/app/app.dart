import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_notify/byahe_notify.dart';
import 'package:byahe_partner/src/app/router.dart';
import 'package:byahe_partner/src/home/home_screen.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_auth/feature_auth.dart';
import 'package:feature_orders/feature_orders.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Root widget of the Byahe365 Partner.
class PartnerApp extends ConsumerWidget {
  const PartnerApp({super.key});

  static final messengerKey = GlobalKey<ScaffoldMessengerState>();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final env = ref.watch(appEnvProvider);
    final router = ref.watch(routerProvider);
    // Keeps the online status alive on every tab and page (B365-055).
    ref.listen(riderOnlineProvider, (_, _) {});
    return MaterialApp.router(
      title: 'Byahe365 Partner',
      debugShowCheckedModeBanner: false,
      theme: buildByaheTheme(),
      routerConfig: router,
      scaffoldMessengerKey: messengerKey,
      builder: (context, child) => BrandScope(
        mark: BrandMark.rider,
        child: StageBanner(
          label: env.isProd ? null : env.stage.name,
          buildLabel: BuildInfo.label(),
          child: AccountWatch(
            child: PushHandler(
              messengerKey: messengerKey,
              onMessage: () => refreshNotifications(ref),
              onOpen: (m) {
                if (m.isNewJob) {
                  // A free job is taken on the Jobs tab (B365-054).
                  ref.read(homeTabProvider.notifier).show(HomeTab.jobs);
                  ref.read(wantedJobProvider.notifier).open(m.orderId);
                  router.go(HomeScreen.path);
                  return;
                }
                final id = m.orderId;
                if (id == null) return;
                unawaited(
                  router.push(
                    m.isChat ? OrderPaths.chat(id) : OrderPaths.order(id),
                  ),
                );
              },
              // Background location + ongoing notification while a job is
              // active (B365-035, B365-048).
              child: ActiveDeliveryTracker(
                // In-app calls ring here while the app is open (B365-033); when it is
                // closed the push rings (B365-066).
                child: IncomingCallWatcher(
                  onIncoming: (id, {required answer}) => unawaited(
                    router.push(
                      CallPaths.call(id, incoming: true, answer: answer),
                    ),
                  ),
                  // Online or Offline in the header of every page (B365-065).
                  child: HeaderStatusScope(
                    status: const RiderStatusPill(),
                    child: child ?? const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
