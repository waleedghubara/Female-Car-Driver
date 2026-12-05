import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:get/get.dart';
import 'package:ride_sharing_user_app/features/auth/controllers/auth_controller.dart';
import 'package:ride_sharing_user_app/features/location/domain/models/zone_response.dart';
import 'package:ride_sharing_user_app/features/location/domain/services/location_service_interface.dart';
import 'package:ride_sharing_user_app/features/map/controllers/map_controller.dart';
import 'package:ride_sharing_user_app/features/out_of_zone/controllers/out_of_zone_controller.dart';
import 'package:ride_sharing_user_app/helper/safe_location.dart';
import 'package:ride_sharing_user_app/map/app_map.dart';

class PlaceSearchSuggestion {
  final String placeId;
  final String description;
  final String mainText;
  final String secondaryText;

  const PlaceSearchSuggestion({
    required this.placeId,
    required this.description,
    required this.mainText,
    required this.secondaryText,
  });
}

class LocationController extends GetxController implements GetxService {
  final LocationServiceInterface locationServiceInterface;
  LocationController({required this.locationServiceInterface}) {
    _restoreSavedManualLocation();
  }

  /// Neutral map camera center (Cairo, Egypt) used strictly to frame an empty
  /// map viewport before the user grants GPS or picks a location manually.
  /// It is NEVER submitted to the backend as the driver's real location.
  static const LatLng defaultMapViewportCenter = LatLng(30.0444, 31.2357);

  static Position _emptyPosition() => Position(
        longitude: 0,
        latitude: 0,
        timestamp: DateTime.now(),
        accuracy: 0,
        altitude: 0,
        heading: 0,
        speed: 0,
        speedAccuracy: 0,
        altitudeAccuracy: 0,
        headingAccuracy: 0,
      );

  Position _position = _emptyPosition();
  Position? _gpsPosition;
  LatLng? _manualLocation;
  String _manualAddress = '';
  String _address = '';
  bool _isLoading = false;
  bool _isSearching = false;
  bool _hasRequestedInitialPermission = false;
  AppMapController? _mapController;
  LocationAccessStatus _accessStatus = LocationAccessStatus.denied;

  bool get isLoading => _isLoading;
  bool get isSearching => _isSearching;
  Position get position => _position;
  Position? get gpsPosition => _gpsPosition;
  LatLng? get manualLocation => _manualLocation;
  String get manualAddress => _manualAddress;
  String get address => _manualLocation != null && _manualAddress.isNotEmpty
      ? _manualAddress
      : _address;
  AppMapController? get mapController => _mapController;
  LocationAccessStatus get accessStatus => _accessStatus;

  bool get hasGpsLocation => _gpsPosition != null;
  bool get hasManualLocation => _manualLocation != null;
  bool get hasActiveLocation => _gpsPosition != null || _manualLocation != null;
  bool get isUsingManualLocation => _gpsPosition == null && _manualLocation != null;

  /// The driver's real coordinates: live GPS if available, otherwise the
  /// location the user explicitly selected manually, otherwise null.
  LatLng? get activeCoordinates {
    if (_gpsPosition != null &&
        (_gpsPosition!.latitude != 0 || _gpsPosition!.longitude != 0)) {
      return LatLng(_gpsPosition!.latitude, _gpsPosition!.longitude);
    }
    return _manualLocation;
  }

  LatLng _initialPosition = defaultMapViewportCenter;
  LatLng get initialPosition => activeCoordinates ?? _initialPosition;

  StreamSubscription<Position>? _locationSubscription;

  void _restoreSavedManualLocation() {
    try {
      final saved = locationServiceInterface.getSavedManualLocation();
      if (saved != null) {
        _manualLocation = LatLng(saved.lat, saved.lng);
        _manualAddress = saved.address;
        _address = saved.address;
        _initialPosition = _manualLocation!;
        _position = Position(
          longitude: saved.lng,
          latitude: saved.lat,
          timestamp: DateTime.now(),
          accuracy: 0,
          altitude: 0,
          heading: 0,
          speed: 0,
          speedAccuracy: 0,
          altitudeAccuracy: 0,
          headingAccuracy: 0,
        );
      }
    } catch (_) {
      // Ignore storage read errors in tests or restricted environments.
    }
  }

  @override
  void onClose() {
    stopLocationStream();
    super.onClose();
  }

  void stopLocationStream() {
    _locationSubscription?.cancel();
    _locationSubscription = null;
  }

  /// Checks Location Services and permission state WITHOUT prompting the user
  /// or displaying any dialog. If permission was revoked while running, live
  /// GPS updates are cleanly stopped.
  Future<LocationAccessStatus> refreshLocationStatus() async {
    final LocationAccessStatus status = await SafeLocation.checkStatus();
    _accessStatus = status;
    if (status != LocationAccessStatus.granted) {
      stopLocationStream();
      _gpsPosition = null;
      if (_manualLocation != null) {
        _initialPosition = _manualLocation!;
        _position = Position(
          longitude: _manualLocation!.longitude,
          latitude: _manualLocation!.latitude,
          timestamp: DateTime.now(),
          accuracy: 0,
          altitude: 0,
          heading: 0,
          speed: 0,
          speedAccuracy: 0,
          altitudeAccuracy: 0,
          headingAccuracy: 0,
        );
      } else {
        _position = _emptyPosition();
      }
    }
    update();
    return status;
  }

  /// Prompts for standard "While Using" location permission ONCE per session
  /// when Location Services are enabled and permission has not yet been
  /// determined, then fetches the driver's live GPS location.
  ///
  /// Never prompts or blocks when Location Services are disabled or permission
  /// was already deniedForever/restricted (Apple Guideline 5.1.5 safe).
  Future<void> requestInitialLocationIfNeeded() async {
    final LocationAccessStatus status = await refreshLocationStatus();
    if (status == LocationAccessStatus.granted) {
      await getCurrentLocation(
        callZone: true,
        isAnimate: true,
        requestPermission: false,
      );
      return;
    }
    if (status == LocationAccessStatus.denied && !_hasRequestedInitialPermission) {
      _hasRequestedInitialPermission = true;
      final LocationAccessStatus afterRequest =
          await SafeLocation.requestPermission();
      _accessStatus = afterRequest;
      update();
      if (afterRequest == LocationAccessStatus.granted) {
        await getCurrentLocation(
          callZone: true,
          isAnimate: true,
          requestPermission: false,
        );
      }
    }
  }

  /// Checks (and optionally requests) location permission without ever
  /// blocking the user in a non-dismissible Settings dialog or demanding
  /// "Always" permission. Both `whileInUse` and `always` are accepted.
  Future<bool> checkPermission({bool requestIfDenied = false}) async {
    final LocationAccessStatus status = requestIfDenied
        ? await SafeLocation.requestPermission()
        : await SafeLocation.checkStatus();
    _accessStatus = status;
    if (status != LocationAccessStatus.granted) {
      stopLocationStream();
      _gpsPosition = null;
    }
    update();
    return status == LocationAccessStatus.granted;
  }

  /// Reads the current device location when permission is granted and Location
  /// Services are enabled. By default (`requestPermission: false`), this NEVER
  /// prompts the user or shows dialogs — safe to call during background syncs.
  Future<Position> getCurrentLocation({
    bool isAnimate = true,
    AppMapController? mapController,
    bool callZone = true,
    bool requestPermission = false,
  }) async {
    if (mapController != null) {
      _mapController = mapController;
    }

    final bool isSuccess =
        await checkPermission(requestIfDenied: requestPermission);
    if (!isSuccess) {
      return _position;
    }

    try {
      final Position? livePosition = await SafeLocation.currentPosition(
        accuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 6),
      );
      if (livePosition == null) {
        return _position;
      }

      _gpsPosition = livePosition;
      _position = livePosition;
      _initialPosition = LatLng(livePosition.latitude, livePosition.longitude);

      final AppMapController? targetController = mapController ?? _mapController;
      if (isAnimate && targetController != null) {
        await targetController.animateCamera(
          CameraUpdate.newCameraPosition(
            CameraPosition(
              target: _initialPosition,
              zoom: 16,
            ),
          ),
        );
      }

      if (Get.isRegistered<RiderMapController>()) {
        Get.find<RiderMapController>()
            .updateMarkerAndCircle(_initialPosition);
      }

      if (callZone) {
        await getZone(
          _position.latitude.toString(),
          _position.longitude.toString(),
          false,
        );
        unawaited(getAddressFromGeocode(_initialPosition));
      }

      if (Get.isRegistered<AuthController>() &&
          Get.find<AuthController>().isLoggedIn()) {
        unawaited(updateLastLocation(
          livePosition.latitude.toString(),
          livePosition.longitude.toString(),
        ));
      }

      if (Get.isRegistered<OutOfZoneController>()) {
        Get.find<OutOfZoneController>()
            .checkLocationAgainstZones(_initialPosition);
      }

      stopLocationStream();
      _locationSubscription = SafeLocation.adapter.getPositionStream().listen(
        (Position newLocalData) {
          _gpsPosition = newLocalData;
          _position = newLocalData;
          _initialPosition =
              LatLng(newLocalData.latitude, newLocalData.longitude);
          if (mapController != null) {
            mapController.moveCamera(CameraUpdate.newCameraPosition(
              CameraPosition(
                bearing: newLocalData.heading >= 0 ? newLocalData.heading : 0,
                target: _initialPosition,
                tilt: 0,
                zoom: 16,
              ),
            ));
          }
          if (Get.isRegistered<RiderMapController>()) {
            Get.find<RiderMapController>()
                .updateMarkerAndCircle(_initialPosition);
          }
        },
        onError: (Object error) {
          if (kDebugMode) {
            debugPrint('Location stream error (permission revoked or GPS off): $error');
          }
          stopLocationStream();
          unawaited(refreshLocationStatus());
        },
        cancelOnError: true,
      );

      if (isAnimate) {
        _mapController?.moveCamera(CameraUpdate.newCameraPosition(
          CameraPosition(target: _initialPosition, zoom: 16),
        ));
      }
      update();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('LocationController.getCurrentLocation error: $e');
      }
      final Position? lastKnown = await SafeLocation.lastKnownPosition();
      if (lastKnown != null) {
        _gpsPosition = lastKnown;
        _position = lastKnown;
        _initialPosition = LatLng(lastKnown.latitude, lastKnown.longitude);
        update();
      }
    }
    return _position;
  }

  /// Applies a location explicitly selected by the user (via address search,
  /// service-zone selection, or map pin drop) so all location-dependent
  /// features work reliably without GPS.
  Future<ZoneResponseModel> setManualLocation(
    LatLng coordinates, {
    String? address,
    String? knownZoneId,
  }) async {
    _isLoading = true;
    update();

    _manualLocation = coordinates;
    _initialPosition = coordinates;
    _position = Position(
      longitude: coordinates.longitude,
      latitude: coordinates.latitude,
      timestamp: DateTime.now(),
      accuracy: 0,
      altitude: 0,
      heading: 0,
      speed: 0,
      speedAccuracy: 0,
      altitudeAccuracy: 0,
      headingAccuracy: 0,
    );

    String resolvedAddress = (address ?? '').trim();
    if (resolvedAddress.isEmpty) {
      resolvedAddress = await getAddressFromGeocode(coordinates);
    }
    _manualAddress = resolvedAddress;
    _address = resolvedAddress;

    await locationServiceInterface.saveManualLocation(
      coordinates.latitude,
      coordinates.longitude,
      resolvedAddress,
    );

    ZoneResponseModel zoneResult = await getZone(
      coordinates.latitude.toString(),
      coordinates.longitude.toString(),
      false,
    );

    if (!zoneResult.isSuccess &&
        knownZoneId != null &&
        knownZoneId.isNotEmpty) {
      zoneID = knownZoneId;
      await setUserZoneId(knownZoneId);
      if (Get.isRegistered<AuthController>()) {
        await Get.find<AuthController>().updateZoneId(knownZoneId);
        if (Get.find<AuthController>().isLoggedIn()) {
          unawaited(storeLastLocationApi(
            coordinates.latitude.toString(),
            coordinates.longitude.toString(),
            knownZoneId,
          ));
        }
      }
      zoneResult = ZoneResponseModel(true, '', knownZoneId);
    }

    if (Get.isRegistered<RiderMapController>()) {
      Get.find<RiderMapController>().updateMarkerAndCircle(coordinates);
    }
    if (Get.isRegistered<OutOfZoneController>()) {
      Get.find<OutOfZoneController>().checkLocationAgainstZones(coordinates);
    }

    _isLoading = false;
    update();
    return zoneResult;
  }

  Future<void> clearManualLocation() async {
    _manualLocation = null;
    _manualAddress = '';
    await locationServiceInterface.clearManualLocation();
    if (_gpsPosition == null) {
      _position = _emptyPosition();
    }
    update();
  }

  /// Searches places via the backend's Places Autocomplete API so drivers can
  /// enter a governorate, city, area, or street address without GPS.
  Future<List<PlaceSearchSuggestion>> searchPlaces(String query) async {
    final String trimmed = query.trim();
    if (trimmed.length < 2) return const [];

    _isSearching = true;
    update();
    try {
      final Response response =
          await locationServiceInterface.searchLocation(trimmed);
      if (response.statusCode != 200 || response.body is! Map) {
        return const [];
      }
      final dynamic data = response.body['data'];
      if (data is! Map) return const [];

      final List<PlaceSearchSuggestion> results = [];

      // Google Places API (New) format: data.suggestions[].placePrediction
      final dynamic suggestions = data['suggestions'];
      if (suggestions is List) {
        for (final dynamic item in suggestions) {
          if (item is Map && item['placePrediction'] is Map) {
            final Map pred = item['placePrediction'] as Map;
            final String placeId = (pred['placeId'] ?? '').toString();
            final String text =
                ((pred['text'] is Map ? pred['text']['text'] : null) ?? '')
                    .toString();
            final dynamic structured = pred['structuredFormat'];
            final String mainText = (structured is Map &&
                    structured['mainText'] is Map
                ? (structured['mainText']['text'] ?? '')
                : text).toString();
            final String secondaryText = (structured is Map &&
                    structured['secondaryText'] is Map
                ? (structured['secondaryText']['text'] ?? '')
                : '').toString();
            if (placeId.isNotEmpty && text.isNotEmpty) {
              results.add(PlaceSearchSuggestion(
                placeId: placeId,
                description: text,
                mainText: mainText.isNotEmpty ? mainText : text,
                secondaryText: secondaryText,
              ));
            }
          }
        }
      }

      // Legacy Places Autocomplete format: data.predictions[]
      if (results.isEmpty && data['predictions'] is List) {
        for (final dynamic item in (data['predictions'] as List)) {
          if (item is Map) {
            final String placeId = (item['place_id'] ?? '').toString();
            final String desc = (item['description'] ?? '').toString();
            if (placeId.isNotEmpty && desc.isNotEmpty) {
              results.add(PlaceSearchSuggestion(
                placeId: placeId,
                description: desc,
                mainText: desc,
                secondaryText: '',
              ));
            }
          }
        }
      }
      return results;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('LocationController.searchPlaces error: $e');
      }
      return const [];
    } finally {
      _isSearching = false;
      update();
    }
  }

  /// Resolves a searched Place ID to real geographic coordinates using the
  /// backend Place Details geocoding endpoint.
  Future<({LatLng coordinates, String address})?> resolvePlaceDetails(
      String placeId) async {
    if (placeId.isEmpty) return null;
    try {
      final Response response =
          await locationServiceInterface.getPlaceDetails(placeId);
      if (response.statusCode != 200 || response.body is! Map) return null;
      final dynamic data = response.body['data'];
      if (data is! Map) return null;

      // Places API v1 format: data.location.{latitude, longitude}
      final dynamic v1Loc = data['location'];
      if (v1Loc is Map &&
          v1Loc['latitude'] is num &&
          v1Loc['longitude'] is num) {
        final String addr = (data['formattedAddress'] ??
                (data['displayName'] is Map
                    ? data['displayName']['text']
                    : '') ??
                '')
            .toString();
        return (
          coordinates: LatLng(
            (v1Loc['latitude'] as num).toDouble(),
            (v1Loc['longitude'] as num).toDouble(),
          ),
          address: addr,
        );
      }

      // Legacy Places Details format: data.result.geometry.location.{lat, lng}
      final dynamic result = data['result'];
      if (result is Map &&
          result['geometry'] is Map &&
          result['geometry']['location'] is Map) {
        final Map loc = result['geometry']['location'] as Map;
        if (loc['lat'] is num && loc['lng'] is num) {
          final String addr =
              (result['formatted_address'] ?? result['name'] ?? '').toString();
          return (
            coordinates: LatLng(
              (loc['lat'] as num).toDouble(),
              (loc['lng'] as num).toDouble(),
            ),
            address: addr,
          );
        }
      }
      return null;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('LocationController.resolvePlaceDetails error: $e');
      }
      return null;
    }
  }

  String zoneID = '';
  Future<ZoneResponseModel> getZone(
      String lat, String long, bool markerLoad) async {
    _isLoading = true;
    update();
    ZoneResponseModel responseModel;
    try {
      final Response response =
          await locationServiceInterface.getZone(lat, long);
      final dynamic data =
          response.body is Map ? response.body['data'] : null;
      final String? parsedId =
          data is Map ? data['id']?.toString() : null;

      if (response.statusCode == 200 &&
          parsedId != null &&
          parsedId.isNotEmpty) {
        zoneID = parsedId;
        if (Get.isRegistered<AuthController>() &&
            Get.find<AuthController>().isLoggedIn()) {
          unawaited(storeLastLocationApi(lat, long, zoneID));
        }
        responseModel = ZoneResponseModel(true, '', zoneID);
        if (kDebugMode) {
          debugPrint('Here is your zoneId==> $zoneID');
        }
        await setUserZoneId(zoneID);
        if (Get.isRegistered<AuthController>()) {
          await Get.find<AuthController>().updateZoneId(zoneID);
        }
      } else {
        responseModel = ZoneResponseModel(false, response.statusText, '');
      }
    } catch (e) {
      responseModel = ZoneResponseModel(false, e.toString(), '');
    } finally {
      _isLoading = false;
      update();
    }
    return responseModel;
  }

  Future<void> setUserZoneId(String zoneId) async {
    await locationServiceInterface.saveUserZoneId(zoneId);
  }

  Future<void> updateLastLocation(String lat, String lng) async {
    await storeLastLocationApi(lat, lng, zoneID);
    update();
  }

  bool lastLocationLoading = false;
  Future<void> storeLastLocationApi(
      String lat, String lng, String zoneID) async {
    lastLocationLoading = true;
    update();
    try {
      await locationServiceInterface.storeLastLocationApi(lat, lng, zoneID);
    } catch (_) {
      // Never leave loading flag stuck on network failure.
    } finally {
      lastLocationLoading = false;
      update();
    }
  }

  Future<String> getAddressFromGeocode(LatLng latLng) async {
    try {
      final Response response =
          await locationServiceInterface.getAddressFromGeocode(latLng);
      if (response.statusCode == 200 && response.body is Map) {
        final dynamic data = response.body['data'];
        if (data is Map && data['results'] is List) {
          final List results = data['results'] as List;
          if (results.isNotEmpty && results[0] is Map) {
            final String formatted =
                (results[0]['formatted_address'] ?? '').toString();
            if (formatted.isNotEmpty) {
              _address = formatted;
              update();
              return _address;
            }
          }
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('LocationController.getAddressFromGeocode error: $e');
      }
    }
    return _address;
  }

  /// Returns live GPS coordinates when available (without forcing permission
  /// unless [requestPermission] is true), falling back to the user's manually
  /// selected coordinates, or null if neither exists.
  Future<LatLng?> getCurrentPosition({bool requestPermission = false}) async {
    final bool isSuccess =
        await checkPermission(requestIfDenied: requestPermission);
    if (isSuccess) {
      final Position? live = await SafeLocation.currentPosition(
        accuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 6),
      );
      if (live != null) {
        _gpsPosition = live;
        _position = live;
        _initialPosition = LatLng(live.latitude, live.longitude);
        update();
        return _initialPosition;
      }
    }
    return _manualLocation;
  }
}
