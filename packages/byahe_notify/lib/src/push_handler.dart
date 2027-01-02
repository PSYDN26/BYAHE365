import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_notify/src/alert_sound.dart';
import 'package:byahe_notify/src/push.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Put in `MaterialApp.builder`. Shows a snack bar for messages that arrive
/// while the app is open (loud ones also beep) and opens the order on tap.
class PushHandler extends ConsumerWidget {
  const PushHandler({
    required this.messengerKey,
    required this.onOpen,
    required this.child,
    this.shownElsewhere,
    this.onMessage,
    super.key,
  });

  final GlobalKey<ScaffoldMessengerState> messengerKey;
  final void Function(PushMessage message) onOpen;
  final Widget child;

  /// True when the page already shows this message by itself (the store's
  /// message window, B365-096): no snack bar and no second sound.
  final bool Function(PushMessage message)? shownElsewhere;

  /// Runs for every message, so lists and counters can load again.
  final VoidCallback? onMessage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(pushMessagesProvider, (_, next) {
      final m = next.value;
      if (m == null) return;
      onMessage?.call();
      // IncomingCallWatcher opens the call screen, which rings (B365-066).
      if (m.isCall) return;
      // Banned, or a ban ended: a new token opens the right page (B365-077).
      if (m.data['type'] == 'account') {
        unawaited(
          ref.read(authRepositoryProvider).refreshSession().catchError((_) {}),
        );
      }
      if (m.tapped) {
        onOpen(m);
        return;
      }
      if (shownElsewhere?.call(m) ?? false) return;
      if (m.data['sound'] == 'new_order') {
        unawaited(playNewOrder());
      } else if (m.data['channel'] == 'alert') {
        unawaited(playAlert());
      }
      messengerKey.currentState
        ?..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(m.body.isEmpty ? m.title : '${m.title}\n${m.body}'),
            duration: const Duration(seconds: 6),
            // A bar with a button stays until it is tapped unless told not to.
            persist: false,
            action: m.orderId == null
                ? null
                : SnackBarAction(
                    label: m.isNewJob ? 'See job' : 'Open',
                    onPressed: () => onOpen(m),
                  ),
          ),
        );
    });
    return child;
  }
}
