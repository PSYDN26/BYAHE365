import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

/// Why the device could not give a location.
enum LocationProblemKind {
  /// Location (GPS) is turned off on the device.
  serviceOff,

  /// The user said no this time. We may ask again.
  denied,

  /// The user said "never". Only the phone settings can change it.
  deniedForever,

  /// No fix in time (indoors, weak signal).
  timeout,

  /// Any other failure.
  unavailable,
}

/// The result of one "use my current location" request.
sealed class LocationResult {
  const LocationResult();
}

/// A position from the device. [accuracyM] is the radius in metres.
final class LocationFix extends LocationResult {
  const LocationFix(this.point, {required this.accuracyM});

  final LatLng point;
  final double accuracyM;

  /// Above this, the pin is only a rough guess and the user must check it.
  static const double roughAboveM = 50;

  bool get isRough => accuracyM > roughAboveM;
}

/// No position, with a message the user can act on.
final class LocationProblem extends LocationResult {
  const LocationProblem(this.kind);

  final LocationProblemKind kind;

  /// True when only the phone settings can fix it.
  bool get needsSettings =>
      kind == LocationProblemKind.deniedForever ||
      kind == LocationProblemKind.serviceOff;

  String get message => switch (kind) {
    LocationProblemKind.serviceOff =>
      'Location is turned off on your phone. Turn it on, or move the map '
          'to pin the spot yourself.',
    LocationProblemKind.denied =>
      'Byahe365 needs location permission to find you. You can still move '
          'the map to pin the spot yourself.',
    LocationProblemKind.deniedForever =>
      'Location permission is blocked for Byahe365. Allow it in Settings, '
          'or move the map to pin the spot yourself.',
    LocationProblemKind.timeout =>
      'We could not find your location in time. Try again near a window, '
          'or move the map to pin the spot yourself.',
    LocationProblemKind.unavailable =>
      'Your location is not available right now. Move the map to pin the '
          'spot yourself.',
  };
}

/// Where the device location comes from. Tests use a fake.
abstract interface class LocationSource {
  /// Asks for permission when needed, then reads one position.
  Future<LocationResult> current();

  /// Opens the app or location settings. Returns false if it could not.
  Future<bool> openSettings(LocationProblemKind kind);
}

/// The real source (Android, iOS, web) using the `geolocator` plugin.
///
/// Reads one position only, while the screen is open. No background tracking.
class DeviceLocationSource implements LocationSource {
  const DeviceLocationSource({this.timeLimit = const Duration(seconds: 15)});

  final Duration timeLimit;

  @override
  Future<LocationResult> current() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return const LocationProblem(LocationProblemKind.serviceOff);
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      switch (permission) {
        case LocationPermission.denied:
          return const LocationProblem(LocationProblemKind.denied);
        case LocationPermission.deniedForever:
          return const LocationProblem(LocationProblemKind.deniedForever);
        case LocationPermission.unableToDetermine:
          return const LocationProblem(LocationProblemKind.unavailable);
        case LocationPermission.whileInUse:
        case LocationPermission.always:
          break;
      }
      final p = await Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(timeLimit: timeLimit),
      );
      return LocationFix(
        LatLng(p.latitude, p.longitude),
        accuracyM: p.accuracy,
      );
    } on TimeoutException {
      return const LocationProblem(LocationProblemKind.timeout);
    } on LocationServiceDisabledException {
      return const LocationProblem(LocationProblemKind.serviceOff);
    } on PermissionDeniedException {
      return const LocationProblem(LocationProblemKind.denied);
    } on Exception {
      return const LocationProblem(LocationProblemKind.unavailable);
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
