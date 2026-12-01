import 'package:geolocator/geolocator.dart';

/// Normalized location access states across iOS and Android so UI and
/// controllers can handle every state cleanly without ever assuming GPS is on.
enum LocationAccessStatus {
  granted,
  serviceDisabled,
  denied,
  deniedForever,
  restricted,
}

/// Thin abstraction over [Geolocator] so unit tests can simulate every
/// permission and service state (disabled, denied, deniedForever, revoked)
/// without hitting platform channels.
class LocationPlatformAdapter {
  const LocationPlatformAdapter();

  Future<bool> isLocationServiceEnabled() => Geolocator.isLocationServiceEnabled();

  Future<LocationPermission> checkPermission() => Geolocator.checkPermission();

  Future<LocationPermission> requestPermission() => Geolocator.requestPermission();

  Future<Position> getCurrentPosition({required LocationSettings locationSettings}) =>
      Geolocator.getCurrentPosition(locationSettings: locationSettings);

  Future<Position?> getLastKnownPosition() => Geolocator.getLastKnownPosition();

  Stream<Position> getPositionStream({LocationSettings? locationSettings}) =>
      Geolocator.getPositionStream(locationSettings: locationSettings);

  Future<bool> openAppSettings() => Geolocator.openAppSettings();

  Future<bool> openLocationSettings() => Geolocator.openLocationSettings();
}

/// Reads the device position and permission status without ever throwing:
/// returns null / a clean status enum when Location Services are off,
/// permission is denied or restricted, or the platform call fails/times out.
class SafeLocation {
  static LocationPlatformAdapter adapter = const LocationPlatformAdapter();

  static void resetAdapter() {
    adapter = const LocationPlatformAdapter();
  }

  static LocationAccessStatus _mapPermission(LocationPermission permission) {
    switch (permission) {
      case LocationPermission.always:
      case LocationPermission.whileInUse:
        return LocationAccessStatus.granted;
      case LocationPermission.deniedForever:
        return LocationAccessStatus.deniedForever;
      case LocationPermission.unableToDetermine:
        return LocationAccessStatus.restricted;
      case LocationPermission.denied:
        return LocationAccessStatus.denied;
    }
  }

  /// Checks Location Services + permission status WITHOUT prompting the user.
  static Future<LocationAccessStatus> checkStatus() async {
    try {
      if (!await adapter.isLocationServiceEnabled()) {
        return LocationAccessStatus.serviceDisabled;
      }
      final LocationPermission permission = await adapter.checkPermission();
      return _mapPermission(permission);
    } catch (_) {
      return LocationAccessStatus.serviceDisabled;
    }
  }

  /// Returns true only when Location Services are enabled AND either
  /// `whileInUse` or `always` permission is granted. Never prompts.
  static Future<bool> isGrantedAndEnabled() async {
    return (await checkStatus()) == LocationAccessStatus.granted;
  }

  /// Requests location permission ONLY when explicitly invoked by a user
  /// action. Never forces "Always" permission (`whileInUse` is accepted), and
  /// never throws.
  static Future<LocationAccessStatus> requestPermission() async {
    try {
      if (!await adapter.isLocationServiceEnabled()) {
        return LocationAccessStatus.serviceDisabled;
      }
      LocationPermission permission = await adapter.checkPermission();
      if (permission == LocationPermission.always ||
          permission == LocationPermission.whileInUse) {
        return LocationAccessStatus.granted;
      }
      if (permission == LocationPermission.deniedForever) {
        return LocationAccessStatus.deniedForever;
      }
      permission = await adapter.requestPermission();
      return _mapPermission(permission);
    } catch (_) {
      return LocationAccessStatus.denied;
    }
  }

  /// Reads the current device position safely without prompting the user.
  /// Returns null if Location Services are disabled, permission is not granted,
  /// or the platform call times out/fails.
  static Future<Position?> currentPosition({
    LocationAccuracy accuracy = LocationAccuracy.high,
    Duration timeLimit = const Duration(seconds: 6),
  }) async {
    try {
      if (!await isGrantedAndEnabled()) return null;
      return await adapter.getCurrentPosition(
        locationSettings: LocationSettings(
          accuracy: accuracy,
          timeLimit: timeLimit,
        ),
      );
    } catch (_) {
      return await lastKnownPosition();
    }
  }

  /// Safely reads the last known position without throwing or prompting.
  static Future<Position?> lastKnownPosition() async {
    try {
      if (!await isGrantedAndEnabled()) return null;
      return await adapter.getLastKnownPosition();
    } catch (_) {
      return null;
    }
  }

  static Future<bool> openAppSettings() async {
    try {
      return await adapter.openAppSettings();
    } catch (_) {
      return false;
    }
  }

  static Future<bool> openLocationSettings() async {
    try {
      return await adapter.openLocationSettings();
    } catch (_) {
      return false;
    }
  }
}
