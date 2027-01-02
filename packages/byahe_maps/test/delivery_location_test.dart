import 'dart:async';

import 'package:byahe_maps/byahe_maps.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';

/// Keeps one shared position stream while somebody listens, like the plugin.
class _FakePlugin extends GeolocatorPlatform {
  final asked = <LocationSettings?>[];
  StreamController<Position>? live;

  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) {
    final shared = live;
    if (shared != null) return shared.stream;
    asked.add(locationSettings);
    return (live = StreamController<Position>.broadcast(
      onCancel: () => live = null,
    )).stream;
  }
}

Position _at(double lat) => Position(
  latitude: lat,
  longitude: 121.18,
  timestamp: DateTime(2027),
  accuracy: 8,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

const _going = DeliveryNotice(title: 'Going to the store', text: 'a');
const _delivering = DeliveryNotice(title: 'Delivering', text: 'b');

void main() {
  late _FakePlugin plugin;

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    GeolocatorPlatform.instance = plugin = _FakePlugin();
  });
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('a rider who stands still keeps sending (no distance filter)', () async {
    for (final os in [TargetPlatform.android, TargetPlatform.iOS]) {
      debugDefaultTargetPlatformOverride = os;
      final sub = const DeviceDeliveryLocation().watch(_going).listen((_) {});
      await pumpEventQueue();
      expect(plugin.asked.last!.distanceFilter, 0, reason: '$os');
      await sub.cancel();
    }
  });

  test('a new step starts new updates with its own notification', () async {
    const source = DeviceDeliveryLocation();
    final first = source.watch(_going).listen((_) {});
    await pumpEventQueue();
    // No position came yet: the cancel must work without one.
    unawaited(first.cancel());
    final got = <LocationResult>[];
    final second = source.watch(_delivering).listen(got.add);
    await pumpEventQueue();
    expect(plugin.asked, hasLength(2));
    expect(
      (plugin.asked.last! as AndroidSettings)
          .foregroundNotificationConfig!
          .notificationTitle,
      'Delivering',
    );
    plugin.live!.add(_at(13.41));
    await pumpEventQueue();
    expect((got.single as LocationFix).point.latitude, 13.41);
    await second.cancel();
    expect(plugin.live, isNull, reason: 'the updates stop with the job');
  });

  test('location switched off during the job is told', () async {
    final got = <LocationResult>[];
    const DeviceDeliveryLocation().watch(_going).listen(got.add);
    await pumpEventQueue();
    plugin.live!.addError(const LocationServiceDisabledException());
    await pumpEventQueue();
    expect(
      (got.single as LocationProblem).kind,
      LocationProblemKind.serviceOff,
    );
  });
}
