import 'dart:async';

import 'package:byahe_maps/src/my_location.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

/// The text of the rider's ongoing delivery notification (B365-048).
@immutable
class DeliveryNotice {
  const DeliveryNotice({required this.title, required this.text});

  final String title;
  final String text;

  @override
  bool operator ==(Object other) =>
      other is DeliveryNotice && other.title == title && other.text == text;

  @override
  int get hashCode => Object.hash(title, text);
}

/// Location during an active delivery, also while the app is in the
/// background or the phone is locked (B365-035, D19, D37).
///
/// Android: a foreground service of type "location" with an ongoing
/// notification showing [DeliveryNotice]; it is started while the app is on
/// screen, so it needs only the "while using the app" permission, never
/// ACCESS_BACKGROUND_LOCATION. iOS: background location updates with the
/// blue status-bar indicator. Web: plain updates while the tab is open.
abstract interface class DeliveryLocationSource {
  /// Starts updates and the notice. Cancel the subscription to stop both.
  Stream<LocationResult> watch(DeliveryNotice notice);

  /// Opens the app or location settings. Returns false if it could not.
  Future<bool> openSettings(LocationProblemKind kind);
}

class DeviceDeliveryLocation implements DeliveryLocationSource {
  const DeviceDeliveryLocation({this.every = const Duration(seconds: 10)});

  final Duration every;

  Future<LocationProblem?> _check() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return const LocationProblem(LocationProblemKind.serviceOff);
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    return switch (permission) {
      LocationPermission.denied => const LocationProblem(
        LocationProblemKind.denied,
      ),
      LocationPermission.deniedForever => const LocationProblem(
        LocationProblemKind.deniedForever,
      ),
      LocationPermission.unableToDetermine => const LocationProblem(
        LocationProblemKind.unavailable,
      ),
      _ => null,
    };
  }

  /// No distance filter: a rider who stands still must keep sending, or the
  /// order map thinks the signal is gone (B365-117).
  LocationSettings _settings(DeliveryNotice n) {
    if (kIsWeb) return const LocationSettings();
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => AndroidSettings(
        intervalDuration: every,
        foregroundNotificationConfig: ForegroundNotificationConfig(
          notificationTitle: n.title,
          notificationText: n.text,
          notificationChannelName: 'Active delivery',
          // In each app's own drawable folders (B365-116).
          notificationIcon: const AndroidResource(name: 'ic_stat_byahe'),
          setOngoing: true,
          enableWakeLock: true,
        ),
      ),
      TargetPlatform.iOS => AppleSettings(
        activityType: ActivityType.automotiveNavigation,
        showBackgroundLocationIndicator: true,
      ),
      _ => const LocationSettings(),
    };
  }

  /// Not an `async*` function: cancelling one that waits for a position does
  /// nothing until the next position. The old updates then stayed on, and the
  /// plugin gave them to the next [watch] with the old notification (B365-117).
  @override
  Stream<LocationResult> watch(DeliveryNotice notice) {
    late final StreamController<LocationResult> out;
    StreamSubscription<Position>? positions;
    var cancelled = false;

    void fail(Object e) {
      if (cancelled) return;
      out.add(
        LocationProblem(switch (e) {
          LocationServiceDisabledException() => LocationProblemKind.serviceOff,
          PermissionDeniedException() => LocationProblemKind.denied,
          _ => LocationProblemKind.unavailable,
        }),
      );
      unawaited(out.close());
    }

    Future<void> start() async {
      try {
        final problem = await _check();
        if (cancelled) return;
        if (problem != null) {
          out.add(problem);
          unawaited(out.close());
          return;
        }
        positions =
            Geolocator.getPositionStream(
              locationSettings: _settings(notice),
            ).listen(
              (p) => out.add(
                LocationFix(
                  LatLng(p.latitude, p.longitude),
                  accuracyM: p.accuracy,
                ),
              ),
              onError: fail,
              onDone: out.close,
              cancelOnError: true,
            );
      } on Exception catch (e) {
        fail(e);
      }
    }

    out = StreamController<LocationResult>(
      onListen: start,
      onCancel: () {
        cancelled = true;
        return positions?.cancel();
      },
    );
    return out.stream;
  }

  @override
  Future<bool> openSettings(LocationProblemKind kind) async {
    try {
      return kind == LocationProblemKind.serviceOff
          ? await Geolocator.openLocationSettings()
          : await Geolocator.openAppSettings();
    } on Exception {
      return false;
    }
  }
}
