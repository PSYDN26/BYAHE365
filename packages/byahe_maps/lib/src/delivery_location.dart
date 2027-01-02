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

  LocationSettings _settings(DeliveryNotice n) {
    if (kIsWeb) return const LocationSettings(distanceFilter: 10);
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => AndroidSettings(
        distanceFilter: 10,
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
        distanceFilter: 10,
        activityType: ActivityType.automotiveNavigation,
        showBackgroundLocationIndicator: true,
      ),
      _ => const LocationSettings(distanceFilter: 10),
    };
  }

  @override
  Stream<LocationResult> watch(DeliveryNotice notice) async* {
    final problem = await _check();
    if (problem != null) {
      yield problem;
      return;
    }
    try {
      await for (final p in Geolocator.getPositionStream(
        locationSettings: _settings(notice),
      )) {
        yield LocationFix(
          LatLng(p.latitude, p.longitude),
          accuracyM: p.accuracy,
        );
      }
    } on LocationServiceDisabledException {
      yield const LocationProblem(LocationProblemKind.serviceOff);
    } on PermissionDeniedException {
      yield const LocationProblem(LocationProblemKind.denied);
    } on Exception {
      yield const LocationProblem(LocationProblemKind.unavailable);
    }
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
