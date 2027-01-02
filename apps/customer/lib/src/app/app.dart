import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_customer/src/app/router.dart';
import 'package:byahe_notify/byahe_notify.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_auth/feature_auth.dart';
import 'package:feature_orders/feature_orders.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Root widget of the Byahe365.
class CustomerApp extends ConsumerWidget {
  const CustomerApp({super.key});

  static final messengerKey = GlobalKey<ScaffoldMessengerState>();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final env = ref.watch(appEnvProvider);
    final router = ref.watch(routerProvider);
    return MaterialApp.router(
      title: 'Byahe365',
      debugShowCheckedModeBanner: false,
      theme: buildByaheTheme(),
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
              unawaited(
                router.push(
                  m.isChat ? OrderPaths.chat(id) : OrderPaths.order(id),
                ),
              );
            },
            // In-app calls ring here while the app is open (B365-033); when it is
            // closed the push rings (B365-066).
            child: IncomingCallWatcher(
              onIncoming: (id, {required answer}) => unawaited(
                router.push(
                  CallPaths.call(id, incoming: true, answer: answer),
                ),
              ),
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        ),
      ),
    );
  }
}
