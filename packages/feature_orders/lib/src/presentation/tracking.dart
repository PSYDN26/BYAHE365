import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_maps/byahe_maps.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/src/data/order_providers.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Statuses in which a rider shares a location (same as the server).
bool isTrackingStatus(OrderStatus s) =>
    s == OrderStatus.accepted ||
    s == OrderStatus.preparing ||
    s == OrderStatus.ready ||
    s == OrderStatus.pickedUp;

/// The line under the map, e.g. "Rider location updated 20 s ago".
String? riderStatusLine(OrderTracking t, DateTime now) {
  if (!isTrackingStatus(t.status)) return null;
  final at = t.riderUpdatedAt;
  if (t.rider == null || at == null) {
    return "Waiting for the rider's location.";
  }
  final age = now.difference(at);
  final ago = age.inSeconds < 60
      ? '${age.inSeconds.clamp(0, 59)} s ago'
      : '${age.inMinutes} min ago';
  return age.inMinutes >= 2
      ? 'Rider location last seen $ago. The rider may have weak signal.'
      : 'Rider location updated $ago.';
}

LatLng _ll(({double lat, double lng}) p) => LatLng(p.lat, p.lng);

/// Map with pick-up, drop-off and (while active) the rider. Customer and store.
class OrderTrackingMap extends ConsumerWidget {
  const OrderTrackingMap({required this.orderId, this.height = 220, super.key});

  final String orderId;
  final double height;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tracking = ref.watch(orderTrackingProvider(orderId));
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: BCard(
        key: const Key('order-tracking-map'),
        padding: const EdgeInsets.all(10),
        // Riverpod retries a failed load and stays "loading" meanwhile, so an
        // error shows even while a retry is pending.
        child: tracking.when(
          skipError: false,
          loading: () => tracking.hasError
              ? _error()
              : SizedBox(height: height, child: const LoadingView()),
          error: (_, _) => _error(),
          data: _map,
        ),
      ),
    );
  }

  Widget _error() => Padding(
    padding: const EdgeInsets.all(8),
    child: Text(
      'The map is not available right now.',
      key: const Key('order-tracking-error'),
      style: bText(12, color: BColors.s500),
    ),
  );

  Widget _map(OrderTracking t) {
    final rider = t.rider == null ? null : _ll(t.rider!);
    final pickup = _ll(t.pickup);
    final dropoff = _ll(t.dropoff);
    final center =
        rider ??
        LatLng(
          (pickup.latitude + dropoff.latitude) / 2,
          (pickup.longitude + dropoff.longitude) / 2,
        );
    final line = riderStatusLine(t, DateTime.now());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: height,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(BRadius.control),
            child: ByaheMap(
              // Re-centre when the rider first appears.
              key: ValueKey(rider == null),
              center: center,
              zoom: 14,
              children: [
                pinsLayer([
                  (
                    at: pickup,
                    color: BColors.green,
                    icon: Icons.storefront_rounded,
                  ),
                  (
                    at: dropoff,
                    color: BColors.orange,
                    icon: Icons.location_on_rounded,
                  ),
                  if (rider != null)
                    (
                      at: rider,
                      color: BColors.greenDark,
                      icon: Icons.two_wheeler_rounded,
                    ),
                ]),
              ],
            ),
          ),
        ),
        if (line != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Text(
              line,
              key: const Key('order-tracking-line'),
              style: bText(12, color: BColors.s500),
            ),
          ),
      ],
    );
  }
}

/// Rider: sends the phone's position for the active job every [every] while
/// this widget is on screen. Stops when the job ends. No background tracking.
class RiderLocationSharer extends ConsumerStatefulWidget {
  const RiderLocationSharer({
    required this.orderId,
    this.every = const Duration(seconds: 10),
    this.locationSource = const DeviceLocationSource(),
    super.key,
  });

  final String orderId;
  final Duration every;
  final LocationSource locationSource;

  @override
  ConsumerState<RiderLocationSharer> createState() =>
      _RiderLocationSharerState();
}

class _RiderLocationSharerState extends ConsumerState<RiderLocationSharer> {
  Timer? _timer;
  bool _busy = false;
  bool _stopped = false;
  DateTime? _lastSent;
  LocationProblem? _problem;
  bool _offline = false;

  /// Foreground only: stop when the app is hidden, start again on return.
  late final AppLifecycleListener _life;

  @override
  void initState() {
    super.initState();
    _life = AppLifecycleListener(
      onHide: () => _timer?.cancel(),
      onShow: _start,
    );
    _start();
  }

  void _start() {
    if (_stopped) return;
    _timer?.cancel();
    unawaited(_tick());
    _timer = Timer.periodic(widget.every, (_) => unawaited(_tick()));
  }

  @override
  void dispose() {
    _timer?.cancel();
    _life.dispose();
    super.dispose();
  }

  Future<void> _tick() async {
    if (_busy || _stopped) return;
    _busy = true;
    try {
      final result = await widget.locationSource.current();
      if (!mounted) return;
      switch (result) {
        case LocationProblem():
          setState(() => _problem = result);
        case LocationFix(:final point, :final accuracyM):
          try {
            await ref
                .read(orderRepositoryProvider)
                .sendRiderPing(
                  orderId: widget.orderId,
                  lat: point.latitude,
                  lng: point.longitude,
                  accuracyM: accuracyM,
                );
            if (mounted) {
              setState(() {
                _problem = null;
                _offline = false;
                _lastSent = DateTime.now();
              });
            }
          } on RejectedFailure {
            // Job ended or changed hands: stop sending.
            _timer?.cancel();
            if (mounted) setState(() => _stopped = true);
          } on AppFailure {
            if (mounted) setState(() => _offline = true);
          }
      }
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_stopped) return const SizedBox.shrink();
    final problem = _problem;
    final (IconData icon, Color color, String text) = problem != null
        ? (Icons.location_off_rounded, BColors.orangeText, problem.message)
        : _offline
        ? (
            Icons.wifi_off_rounded,
            BColors.orangeText,
            'No connection. Your location will be sent when you are back online.',
          )
        : _lastSent == null
        ? (Icons.my_location_rounded, BColors.s500, 'Finding your location…')
        : (
            Icons.my_location_rounded,
            BColors.green,
            'Sharing your location with the customer and the store while this '
                'job is active.',
          );
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        key: const Key('rider-location-sharer'),
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: bText(12, color: color)),
          ),
          if (problem != null && problem.needsSettings)
            TextButton(
              key: const Key('rider-location-settings'),
              onPressed: () => widget.locationSource.openSettings(problem.kind),
              child: const Text('Settings'),
            )
          else if (problem != null)
            TextButton(
              key: const Key('rider-location-retry'),
              onPressed: () => unawaited(_tick()),
              child: const Text('Try again'),
            ),
        ],
      ),
    );
  }
}
