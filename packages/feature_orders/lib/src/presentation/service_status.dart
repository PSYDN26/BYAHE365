import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_maps/byahe_maps.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/src/data/order_providers.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:feature_orders/src/presentation/widgets.dart';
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

/// Rider "Online" switch. While online, sends the rider's location about
/// every [every] so the job list shows nearby jobs only.
class RiderOnlineSwitch extends ConsumerStatefulWidget {
  const RiderOnlineSwitch({
    this.every = const Duration(seconds: 60),
    this.locationSource = const DeviceLocationSource(),
    this.onChanged,
    super.key,
  });

  final Duration every;
  final LocationSource locationSource;

  /// Called after going online or offline (to refresh the job list).
  final VoidCallback? onChanged;

  @override
  ConsumerState<RiderOnlineSwitch> createState() => _RiderOnlineSwitchState();
}

class _RiderOnlineSwitchState extends ConsumerState<RiderOnlineSwitch> {
  Timer? _timer;

  /// Location is read only while the app is on screen (Play's foreground-only
  /// location rule; no background location permission). When the app is
  /// hidden the timer stops; the server sees the old heartbeat and treats the
  /// rider as offline. Coming back sends one at once and restarts the timer.
  late final AppLifecycleListener _life;
  bool _online = false;
  bool _busy = false;
  String? _problem;
  LocationProblemKind? _settingsKind;

  @override
  void initState() {
    super.initState();
    _life = AppLifecycleListener(
      onHide: () => _timer?.cancel(),
      onShow: () {
        if (_online && !_busy) unawaited(_goOnline());
      },
    );
    unawaited(_restore());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _life.dispose();
    super.dispose();
  }

  /// Keeps the rider online after an app restart if the server says so.
  Future<void> _restore() async {
    try {
      final online = await ref.read(orderRepositoryProvider).riderIsOnline();
      if (online && mounted) await _goOnline();
    } on AppFailure catch (_) {
      // Stay offline; the rider can switch on by hand.
    }
  }

  Future<bool> _beat() async {
    final result = await widget.locationSource.current();
    if (!mounted) return false;
    switch (result) {
      case LocationProblem(:final message, :final needsSettings, :final kind):
        setState(() {
          _problem = message;
          _settingsKind = needsSettings ? kind : null;
        });
        return false;
      case LocationFix(:final point):
        try {
          await ref
              .read(orderRepositoryProvider)
              .riderHeartbeat(lat: point.latitude, lng: point.longitude);
          if (mounted) setState(() => _problem = null);
          return true;
        } on AppFailure catch (e) {
          if (mounted) {
            setState(() {
              _problem = failureText(e, 'Could not go online.');
              _settingsKind = null;
            });
          }
          return false;
        }
    }
  }

  Future<void> _goOnline() async {
    setState(() => _busy = true);
    final ok = await _beat();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _online = ok;
    });
    if (ok) {
      _timer?.cancel();
      _timer = Timer.periodic(widget.every, (_) => unawaited(_beat()));
      widget.onChanged?.call();
    }
  }

  Future<void> _goOffline() async {
    _timer?.cancel();
    setState(() {
      _busy = true;
      _online = false;
    });
    try {
      await ref.read(orderRepositoryProvider).riderGoOffline();
    } on AppFailure catch (_) {
      // The server also treats an old heartbeat as offline.
    }
    if (!mounted) return;
    setState(() => _busy = false);
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final problem = _problem;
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
                color: _online ? BColors.green : BColors.s300,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _online ? 'You are online' : 'You are offline',
                  style: bText(15, weight: FontWeight.w800),
                ),
              ),
              Switch(
                key: const Key('rider-online-switch'),
                value: _online,
                onChanged: _busy
                    ? null
                    : (v) => unawaited(v ? _goOnline() : _goOffline()),
              ),
            ],
          ),
          Text(
            _online
                ? 'You see jobs near you. Your location is sent every minute '
                      'while this app is open.'
                : 'Go online to see jobs near you.',
            style: bText(12, color: BColors.s500),
          ),
          if (problem != null) ...[
            const SizedBox(height: 8),
            Text(
              problem,
              key: const Key('rider-online-problem'),
              style: bText(12, color: BColors.orangeText),
            ),
            if (_settingsKind case final kind?)
              TextButton(
                onPressed: () =>
                    unawaited(widget.locationSource.openSettings(kind)),
                child: const Text('Open settings'),
              ),
          ],
        ],
      ),
    );
  }
}
