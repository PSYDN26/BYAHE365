import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/src/data/order_providers.dart';
import 'package:feature_orders/src/data/rider_online.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Service status at a point (smart service areas). Null when the check
/// itself fails: the server still checks when the order is placed.
// ignore: specify_nonobvious_property_types, Riverpod 3 has no public family type name.
final serviceStatusProvider = FutureProvider.autoDispose
    .family<ServiceStatus?, (ServiceKind, double, double)>((ref, args) async {
      try {
        return await ref
            .watch(orderRepositoryProvider)
            .serviceStatus(args.$1, lat: args.$2, lng: args.$3);
      } on AppFailure catch (_) {
        return null;
      }
    });

/// A warning above checkout when the service cannot run here now
/// (closed hours, service not offered, no riders online).
class ServiceStatusNote extends ConsumerWidget {
  const ServiceStatusNote({
    required this.service,
    required this.lat,
    required this.lng,
    super.key,
  });

  final ServiceKind service;
  final double lat;
  final double lng;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(serviceStatusProvider((service, lat, lng))).value;
    final message = status?.message;
    if (message == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        key: const Key('service-status-note'),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: BColors.cream,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: BColors.orange.withValues(alpha: .4)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.info_outline_rounded, color: BColors.orangeText),
            const SizedBox(width: 10),
            Expanded(child: Text(message, style: bText(13))),
          ],
        ),
      ),
    );
  }
}

/// Rider "Online" switch. The status itself lives in [riderOnlineProvider],
/// so it survives tab changes.
class RiderOnlineSwitch extends ConsumerWidget {
  const RiderOnlineSwitch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(riderOnlineProvider);
    final rider = ref.read(riderOnlineProvider.notifier);
    return BCard(
      key: const Key('rider-online'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.circle,
                size: 12,
                color: s.online ? BColors.green : BColors.s300,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  s.checking
                      ? 'Checking your status…'
                      : s.online
                      ? 'You are online'
                      : 'You are offline',
                  style: bText(15, weight: FontWeight.w800),
                ),
              ),
              Switch(
                key: const Key('rider-online-switch'),
                value: s.online,
                onChanged: s.busy
                    ? null
                    : (v) =>
                          unawaited(v ? rider.goOnline() : rider.goOffline()),
              ),
            ],
          ),
          Text(
            s.online
                ? 'You see jobs near you. You stay online until you switch it '
                      'off. Your location is sent every minute while this app '
                      'is open.'
                : 'Go online to see jobs near you.',
            style: bText(12, color: BColors.s500),
          ),
          if (s.problem case final problem?) ...[
            const SizedBox(height: 8),
            Text(
              problem,
              key: const Key('rider-online-problem'),
              style: bText(12, color: BColors.orangeText),
            ),
            if (s.settingsKind case final kind?)
              TextButton(
                onPressed: () => unawaited(
                  ref.read(riderLocationSourceProvider).openSettings(kind),
                ),
                child: const Text('Open settings'),
              ),
          ],
        ],
      ),
    );
  }
}

/// Small Online or Offline label for the page headers of the Rider app
/// (B365-065). It reads the same [riderOnlineProvider] as the switch on the
/// Jobs tab, so the two never disagree. A tap opens the switch, so one wrong
/// tap never takes a rider offline. Hidden for anyone who is not an approved
/// rider yet.
class RiderStatusPill extends ConsumerWidget {
  const RiderStatusPill({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(authSessionProvider).value;
    if (session == null ||
        !session.isActive ||
        session.role != AppRole.deliveryRider) {
      return const SizedBox.shrink();
    }
    final s = ref.watch(riderOnlineProvider);
    final label = s.checking || s.busy
        ? 'Checking'
        : s.online
        ? 'Online'
        : 'Offline';
    final color = s.online ? context.colors.green : context.colors.s500;
    return Semantics(
      button: true,
      label: 'Your status: $label. Tap to change.',
      excludeSemantics: true,
      child: InkWell(
        key: const Key('rider-status-pill'),
        borderRadius: BorderRadius.circular(BRadius.pill),
        onTap: () => showModalBottomSheet<void>(
          context: context,
          builder: (_) => const SafeArea(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(BSpace.lg),
              child: RiderOnlineSwitch(),
            ),
          ),
        ),
        child: Padding(
          // A taller area to tap than the label itself.
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: s.online ? context.colors.mint : context.colors.s100,
              borderRadius: BorderRadius.circular(BRadius.pill),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: context.bText(
                    11,
                    weight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
