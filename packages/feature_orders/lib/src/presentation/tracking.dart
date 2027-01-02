import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_maps/byahe_maps.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:clock/clock.dart';
import 'package:feature_orders/src/data/order_providers.dart';
import 'package:feature_orders/src/data/order_route.dart';
import 'package:feature_orders/src/data/rider_online.dart';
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
  const OrderTrackingMap({
    required this.orderId,
    this.height = 220,
    this.storeOnly = false,
    super.key,
  });

  /// A pick-up order (B365-073): only the store, no trip and no rider.
  final bool storeOnly;

  final String orderId;
  final double height;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tracking = ref.watch(orderTrackingProvider(orderId));
    // The suggested road route (B365-034). Optional: the map works without.
    final route = storeOnly ? null : ref.watch(orderRouteProvider(orderId));
    if (!storeOnly) {
      // The connection is back: get the route line that failed before.
      ref.listen(orderTrackingProvider(orderId), (_, next) {
        final r = ref.read(orderRouteProvider(orderId));
        if (!next.hasError && r.hasError && !r.isLoading) {
          ref.invalidate(orderRouteProvider(orderId));
        }
      });
    }
    final last = tracking.value;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: BCard(
        key: const Key('order-tracking-map'),
        padding: const EdgeInsets.all(10),
        // A failed refresh keeps the last map; the line tells its age.
        child: last != null && tracking.error is! RejectedFailure
            ? _map(context, last, route?.value?.polyline6)
            : tracking.hasError
            ? _error(context)
            : SizedBox(height: height, child: const LoadingView()),
      ),
    );
  }

  Widget _error(BuildContext context) => Padding(
    padding: const EdgeInsets.all(8),
    child: Text(
      'The map is not available right now. Trying again…',
      key: const Key('order-tracking-error'),
      style: context.bText(12, color: context.colors.s500),
    ),
  );

  Widget _map(BuildContext context, OrderTracking t, String? route) {
    final path = route == null || route.isEmpty
        ? const <LatLng>[]
        : decodePolyline(route);
    final rider = t.rider == null ? null : _ll(t.rider!);
    final pickup = _ll(t.pickup);
    final dropoff = _ll(t.dropoff);
    final line = storeOnly ? null : riderStatusLine(t, DateTime.now());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: height,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(BRadius.control),
            child: _FollowMap(
              middle: LatLng(
                (pickup.latitude + dropoff.latitude) / 2,
                (pickup.longitude + dropoff.longitude) / 2,
              ),
              rider: rider,
              children: [
                if (path.length > 1) routeLayer(path),
                pinsLayer([
                  (
                    at: pickup,
                    color: BColors.green,
                    icon: Icons.storefront_rounded,
                  ),
                  if (!storeOnly)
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
              style: context.bText(12, color: context.colors.s500),
            ),
          ),
      ],
    );
  }
}

/// Keeps the rider in view: centres on the first position, and again when the
/// rider comes near the edge. Waits after the person moved the map.
class _FollowMap extends StatefulWidget {
  const _FollowMap({
    required this.middle,
    required this.rider,
    required this.children,
  });

  final LatLng middle;
  final LatLng? rider;
  final List<Widget> children;

  @override
  State<_FollowMap> createState() => _FollowMapState();
}

class _FollowMapState extends State<_FollowMap> {
  static const _handsOff = Duration(seconds: 30);

  final MapController _map = MapController();
  DateTime? _touched;

  @override
  void didUpdateWidget(_FollowMap old) {
    super.didUpdateWidget(old);
    final rider = widget.rider;
    if (rider == null || rider == old.rider) return;
    final first = old.rider == null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final touched = _touched;
      if (!first) {
        if (touched != null && clock.now().difference(touched) < _handsOff) {
          return;
        }
        if (_inView(rider)) return;
      }
      _map.move(rider, _map.camera.zoom);
    });
  }

  /// Inside the map and not in the outer tenth, where the icon is cut off.
  bool _inView(LatLng p) {
    final b = _map.camera.visibleBounds;
    final dLat = (b.north - b.south) / 10;
    final dLng = (b.east - b.west) / 10;
    return p.latitude < b.north - dLat &&
        p.latitude > b.south + dLat &&
        p.longitude < b.east - dLng &&
        p.longitude > b.west + dLng;
  }

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ByaheMap(
    controller: _map,
    center: widget.rider ?? widget.middle,
    zoom: 14,
    onPositionChanged: (_, hasGesture) {
      if (hasGesture) _touched = clock.now();
    },
    children: widget.children,
  );
}

/// The rider's ongoing notification text for each step (B365-048).
DeliveryNotice deliveryNoticeFor(Order o) => switch (o.status) {
  OrderStatus.pickedUp => DeliveryNotice(
    title: 'Delivering order ${o.code}',
    text: 'To ${o.dropoffText}. Tap to open Byahe365 Partner.',
  ),
  OrderStatus.ready => DeliveryNotice(
    title: 'Order ${o.code} is ready',
    text: 'Pick it up at ${o.pickupText}.',
  ),
  _ => DeliveryNotice(
    title: 'Going to the store for ${o.code}',
    text: 'Head to ${o.pickupText}',
  ),
};

/// What the background delivery tracker is doing, for the job card.
@immutable
class DeliveryTrackingState {
  const DeliveryTrackingState({
    this.orderId,
    this.lastSent,
    this.problem,
    this.offline = false,
    this.restarts = 0,
  });

  /// The job being tracked, or null when there is none.
  final String? orderId;
  final DateTime? lastSent;
  final LocationProblem? problem;
  final bool offline;

  /// Bumped by "Try again" so the tracker starts the location stream again.
  final int restarts;

  DeliveryTrackingState copyWith({
    String? orderId,
    DateTime? lastSent,
    LocationProblem? problem,
    bool clearProblem = false,
    bool? offline,
  }) => DeliveryTrackingState(
    orderId: orderId ?? this.orderId,
    lastSent: lastSent ?? this.lastSent,
    problem: clearProblem ? null : (problem ?? this.problem),
    offline: offline ?? this.offline,
    restarts: restarts,
  );
}

class DeliveryTracking extends Notifier<DeliveryTrackingState> {
  @override
  DeliveryTrackingState build() => const DeliveryTrackingState();

  // Notifier state is the public surface the tracker writes.
  // ignore: use_setters_to_change_properties
  void set(DeliveryTrackingState next) => state = next;

  void retry() => state = DeliveryTrackingState(
    orderId: state.orderId,
    restarts: state.restarts + 1,
  );
}

final deliveryTrackingProvider =
    NotifierProvider<DeliveryTracking, DeliveryTrackingState>(
      DeliveryTracking.new,
    );

/// Rider app root: while the rider has a job between accept and delivered,
/// keeps sending the phone's position about every [every], also when the app
/// is in the background or the phone is locked, with an ongoing notification
/// that shows the step (B365-035, B365-048, D37). Stops when the job ends.
///
/// The updates of the phone can go quiet without an error (B365-117). So after
/// [quiet] without a position this reads one itself, and starts the updates
/// again when the app is on screen. Android gives no location to updates that
/// start in the background, so a start or a new notification text waits until
/// the rider opens the app.
class ActiveDeliveryTracker extends ConsumerStatefulWidget {
  const ActiveDeliveryTracker({
    required this.child,
    this.source = const DeviceDeliveryLocation(),
    this.every = const Duration(seconds: 10),
    this.quiet = const Duration(seconds: 30),
    super.key,
  });

  /// The longest wait for the server to answer one position.
  static const sendLimit = Duration(seconds: 15);

  final Widget child;
  final DeliveryLocationSource source;
  final Duration every;
  final Duration quiet;

  @override
  ConsumerState<ActiveDeliveryTracker> createState() =>
      _ActiveDeliveryTrackerState();
}

class _ActiveDeliveryTrackerState extends ConsumerState<ActiveDeliveryTracker> {
  StreamSubscription<LocationResult>? _sub;
  String? _orderId;
  DeliveryNotice? _notice;
  int _restarts = 0;
  DateTime? _lastTry;
  bool _sending = false;
  bool _ended = false;
  late final AppLifecycleListener _life;
  Timer? _watchdog;
  DateTime _lastFix = clock.now();
  bool _reading = false;

  @override
  void initState() {
    super.initState();
    _life = AppLifecycleListener(onShow: _sync, onResume: _sync);
  }

  bool get _onScreen => switch (WidgetsBinding.instance.lifecycleState) {
    null || AppLifecycleState.resumed || AppLifecycleState.inactive => true,
    _ => false,
  };

  @override
  void dispose() {
    _life.dispose();
    _watchdog?.cancel();
    unawaited(_sub?.cancel());
    super.dispose();
  }

  Order? _activeJob() {
    final me = ref.read(authSessionProvider).value?.userId;
    if (me == null) return null;
    final mine = ref.read(myOrdersProvider).value ?? const <Order>[];
    return mine
        .where((o) => o.riderId == me && isTrackingStatus(o.status))
        .firstOrNull;
  }

  void _sync() {
    final job = _activeJob();
    final restarts = ref.read(deliveryTrackingProvider).restarts;
    if (job == null) {
      if (_orderId != null) _stop();
      return;
    }
    final notice = deliveryNoticeFor(job);
    if (job.id != _orderId) _ended = false;
    if (_ended) return;
    if (job.id == _orderId && notice == _notice && restarts == _restarts) {
      return;
    }
    // New job, new step (new notification text) or "Try again".
    if (!_onScreen) return;
    final first = job.id != _orderId;
    _orderId = job.id;
    _notice = notice;
    _restarts = restarts;
    if (first) {
      _lastTry = null;
      ref
          .read(deliveryTrackingProvider.notifier)
          .set(DeliveryTrackingState(orderId: job.id, restarts: restarts));
    }
    _listen(job.id, notice);
    _watchdog?.cancel();
    _watchdog = Timer.periodic(widget.quiet, (_) => unawaited(_check()));
  }

  void _listen(String orderId, DeliveryNotice notice) {
    unawaited(_sub?.cancel());
    _lastFix = clock.now();
    _sub = widget.source.watch(notice).listen((r) {
      if (r is LocationFix) _lastFix = clock.now();
      unawaited(_onLocation(orderId, r));
    });
  }

  Future<void> _check() async {
    final orderId = _orderId;
    final notice = _notice;
    if (orderId == null || notice == null || _reading) return;
    if (clock.now().difference(_lastFix) < widget.quiet) return;
    // Never ask again by itself for a permission the rider refused.
    final problem = ref.read(deliveryTrackingProvider).problem?.kind;
    if (problem == LocationProblemKind.denied ||
        problem == LocationProblemKind.deniedForever) {
      return;
    }
    _reading = true;
    try {
      final r = await ref.read(riderLocationSourceProvider).current();
      if (!mounted || orderId != _orderId || r is! LocationFix) return;
      await _onLocation(orderId, r);
      if (mounted && orderId == _orderId && _onScreen) {
        _listen(orderId, _notice ?? notice);
      }
    } finally {
      _reading = false;
    }
  }

  void _stop() {
    _watchdog?.cancel();
    _watchdog = null;
    unawaited(_sub?.cancel());
    _sub = null;
    _orderId = null;
    _notice = null;
    _lastTry = null;
    ref
        .read(deliveryTrackingProvider.notifier)
        .set(DeliveryTrackingState(restarts: _restarts));
  }

  Future<void> _onLocation(String orderId, LocationResult r) async {
    if (!mounted || orderId != _orderId) return;
    final tracking = ref.read(deliveryTrackingProvider.notifier);
    switch (r) {
      case LocationProblem():
        tracking.set(ref.read(deliveryTrackingProvider).copyWith(problem: r));
      case LocationFix(:final point, :final accuracyM):
        final now = clock.now();
        final last = _lastTry;
        if (_sending || (last != null && now.difference(last) < widget.every)) {
          return;
        }
        _sending = true;
        _lastTry = now;
        try {
          await ref
              .read(orderRepositoryProvider)
              .sendRiderPing(
                orderId: orderId,
                lat: point.latitude,
                lng: point.longitude,
                accuracyM: accuracyM,
              )
              // A call that hangs must not block the next positions.
              .timeout(ActiveDeliveryTracker.sendLimit);
          if (mounted && orderId == _orderId) {
            tracking.set(
              ref
                  .read(deliveryTrackingProvider)
                  .copyWith(
                    lastSent: clock.now(),
                    clearProblem: true,
                    offline: false,
                  ),
            );
          }
        } on RejectedFailure {
          // Job ended or changed hands: stop until the job list changes.
          if (mounted && orderId == _orderId) {
            _ended = true;
            _stop();
          }
        } on Exception {
          if (mounted && orderId == _orderId) {
            tracking.set(
              ref.read(deliveryTrackingProvider).copyWith(offline: true),
            );
          }
        } finally {
          _sending = false;
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref
      ..listen(myOrdersProvider, (_, _) => _sync())
      ..listen(authSessionProvider, (_, _) => _sync())
      ..listen(
        deliveryTrackingProvider.select((s) => s.restarts),
        (_, _) => _sync(),
      );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _orderId == null) _sync();
    });
    return widget.child;
  }
}

/// Rider job card line: what the background tracker is doing for [orderId].
class RiderLocationSharer extends ConsumerWidget {
  const RiderLocationSharer({
    required this.orderId,
    this.settings = const DeviceDeliveryLocation(),
    super.key,
  });

  final String orderId;
  final DeliveryLocationSource settings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(deliveryTrackingProvider);
    if (s.orderId != orderId) return const SizedBox.shrink();
    final problem = s.problem;
    final (IconData icon, Color color, String text) = problem != null
        ? (
            Icons.location_off_rounded,
            context.colors.orangeText,
            problem.message,
          )
        : s.offline
        ? (
            Icons.wifi_off_rounded,
            context.colors.orangeText,
            'No connection. Your location will be sent when you are back online.',
          )
        : s.lastSent == null
        ? (
            Icons.my_location_rounded,
            context.colors.s500,
            'Finding your location…',
          )
        : (
            Icons.my_location_rounded,
            context.colors.green,
            'Sharing your location with the customer and the store until this '
                'job ends, also when the app is closed. The notification shows '
                'while it is on.',
          );
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        key: const Key('rider-location-sharer'),
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: context.bText(12, color: color)),
          ),
          if (problem != null && problem.needsSettings)
            TextButton(
              key: const Key('rider-location-settings'),
              onPressed: () => settings.openSettings(problem.kind),
              child: const Text('Settings'),
            )
          else if (problem != null)
            TextButton(
              key: const Key('rider-location-retry'),
              onPressed: () =>
                  ref.read(deliveryTrackingProvider.notifier).retry(),
              child: const Text('Try again'),
            ),
        ],
      ),
    );
  }
}
