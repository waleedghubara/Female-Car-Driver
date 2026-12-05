import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:get/get.dart';
import 'package:ride_sharing_user_app/common_widgets/confirmation_dialog_widget.dart';
import 'package:ride_sharing_user_app/features/location/controllers/location_controller.dart';
import 'package:ride_sharing_user_app/features/location/domain/services/location_service_interface.dart';
import 'package:ride_sharing_user_app/features/location/screens/access_location_screen.dart';
import 'package:ride_sharing_user_app/features/location/screens/manual_location_picker_screen.dart';
import 'package:ride_sharing_user_app/features/location/widgets/location_permission_prompt_sheet.dart';
import 'package:ride_sharing_user_app/features/out_of_zone/controllers/out_of_zone_controller.dart';
import 'package:ride_sharing_user_app/features/out_of_zone/domain/service/out_of_zone_service_interface.dart';
import 'package:ride_sharing_user_app/helper/safe_location.dart';
import 'package:ride_sharing_user_app/map/app_map.dart';
import 'package:ride_sharing_user_app/util/images.dart';

class _FakePlatformAdapter extends LocationPlatformAdapter {
  bool serviceEnabled = true;
  LocationPermission currentPermission = LocationPermission.denied;
  LocationPermission requestResult = LocationPermission.denied;
  Position? positionToReturn;
  Position? lastKnownToReturn;
  StreamController<Position> streamController = StreamController<Position>.broadcast();

  int requestCalls = 0;
  int openAppSettingsCalls = 0;
  int openLocationSettingsCalls = 0;

  @override
  Future<bool> isLocationServiceEnabled() async => serviceEnabled;

  @override
  Future<LocationPermission> checkPermission() async => currentPermission;

  @override
  Future<LocationPermission> requestPermission() async {
    requestCalls++;
    currentPermission = requestResult;
    return requestResult;
  }

  @override
  Future<Position> getCurrentPosition({required LocationSettings locationSettings}) async {
    if (positionToReturn == null) {
      throw Exception('GPS unavailable');
    }
    return positionToReturn!;
  }

  @override
  Future<Position?> getLastKnownPosition() async => lastKnownToReturn;

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) =>
      streamController.stream;

  @override
  Future<bool> openAppSettings() async {
    openAppSettingsCalls++;
    return true;
  }

  @override
  Future<bool> openLocationSettings() async {
    openLocationSettingsCalls++;
    return true;
  }
}

class _FakeLocationService implements LocationServiceInterface {
  ({double lat, double lng, String address})? savedManual;
  String? savedZoneId;
  Response zoneResponse = const Response(
    statusCode: 200,
    body: {'data': {'id': 'zone-egypt'}},
  );
  Response geocodeResponse = const Response(
    statusCode: 200,
    body: {
      'data': {
        'results': [
          {'formatted_address': 'Nasr City, Cairo, Egypt'}
        ]
      }
    },
  );
  Response searchResponse = const Response(
    statusCode: 200,
    body: {
      'data': {
        'suggestions': [
          {
            'placePrediction': {
              'placeId': 'ChIJ_cairo',
              'text': {'text': 'Cairo, Egypt'},
              'structuredFormat': {
                'mainText': {'text': 'Cairo'},
                'secondaryText': {'text': 'Egypt'},
              },
            }
          }
        ]
      }
    },
  );
  Response placeDetailsResponse = const Response(
    statusCode: 200,
    body: {
      'data': {
        'formattedAddress': 'Cairo, Cairo Governorate, Egypt',
        'location': {'latitude': 30.0444, 'longitude': 31.2357},
      }
    },
  );

  int storeLastLocationCalls = 0;

  @override
  Future getZone(String lat, String lng) async => zoneResponse;

  @override
  Future<bool?> saveUserZoneId(String zoneId) async {
    savedZoneId = zoneId;
    return true;
  }

  @override
  Future getAddressFromGeocode(LatLng? latLng) async => geocodeResponse;

  @override
  Future searchLocation(String text) async => searchResponse;

  @override
  Future getPlaceDetails(String placeId) async => placeDetailsResponse;

  @override
  Future storeLastLocationApi(String lat, String lng, String zoneID) async {
    storeLastLocationCalls++;
    return const Response(statusCode: 200);
  }

  @override
  Future<void> saveManualLocation(double lat, double lng, String address) async {
    savedManual = (lat: lat, lng: lng, address: address);
  }

  @override
  ({double lat, double lng, String address})? getSavedManualLocation() => savedManual;

  @override
  Future<void> clearManualLocation() async {
    savedManual = null;
  }
}

class _FakeOutOfZoneService implements OutOfZoneServiceInterface {
  Response zoneListResponse = const Response(
    statusCode: 200,
    body: {
      'response_code': 'default_200',
      'message': 'ok',
      'errors': <String>[],
      'data': [
        {
          'id': 'zone-cairo',
          'name': 'Cairo',
          'readable_id': 1,
          'is_active': true,
          'zone_coordinates': {
            'type': 'Polygon',
            'coordinates': [
              [
                [31.0, 29.8],
                [31.6, 29.8],
                [31.6, 30.3],
                [31.0, 30.3],
                [31.0, 29.8],
              ]
            ]
          }
        }
      ]
    },
  );

  @override
  Future getZoneList() async => zoneListResponse;
}

Position _pos(double lat, double lng) => Position(
      longitude: lng,
      latitude: lat,
      timestamp: DateTime.now(),
      accuracy: 5,
      altitude: 0,
      heading: 0,
      speed: 0,
      speedAccuracy: 0,
      altitudeAccuracy: 0,
      headingAccuracy: 0,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakePlatformAdapter adapter;
  late _FakeLocationService locService;

  setUp(() {
    Get.reset();
    adapter = _FakePlatformAdapter();
    SafeLocation.adapter = adapter;
    locService = _FakeLocationService();
  });

  tearDown(() async {
    await adapter.streamController.close();
    SafeLocation.resetAdapter();
    Get.reset();
  });

  group('SafeLocation permission & service matrix (Guideline 5.1.5)', () {
    test('Location Services disabled -> serviceDisabled, never prompts, returns null position', () async {
      adapter.serviceEnabled = false;
      adapter.currentPermission = LocationPermission.whileInUse;

      expect(await SafeLocation.checkStatus(), LocationAccessStatus.serviceDisabled);
      expect(await SafeLocation.requestPermission(), LocationAccessStatus.serviceDisabled);
      expect(await SafeLocation.currentPosition(), isNull);
      expect(adapter.requestCalls, 0);
    });

    test('whileInUse permission is accepted (does NOT require Always permission)', () async {
      adapter.serviceEnabled = true;
      adapter.currentPermission = LocationPermission.whileInUse;
      adapter.positionToReturn = _pos(30.05, 31.24);

      expect(await SafeLocation.checkStatus(), LocationAccessStatus.granted);
      expect(await SafeLocation.isGrantedAndEnabled(), isTrue);
      final Position? pos = await SafeLocation.currentPosition();
      expect(pos?.latitude, 30.05);
      expect(pos?.longitude, 31.24);
    });

    test('denied permission -> checkStatus does NOT prompt; requestPermission prompts once', () async {
      adapter.serviceEnabled = true;
      adapter.currentPermission = LocationPermission.denied;
      adapter.requestResult = LocationPermission.denied;

      expect(await SafeLocation.checkStatus(), LocationAccessStatus.denied);
      expect(adapter.requestCalls, 0);

      expect(await SafeLocation.requestPermission(), LocationAccessStatus.denied);
      expect(adapter.requestCalls, 1);
    });

    test('deniedForever permission -> returns deniedForever without requesting again', () async {
      adapter.serviceEnabled = true;
      adapter.currentPermission = LocationPermission.deniedForever;

      expect(await SafeLocation.requestPermission(), LocationAccessStatus.deniedForever);
      expect(adapter.requestCalls, 0);
    });

    test('unableToDetermine (iOS restricted) -> returns restricted safely', () async {
      adapter.serviceEnabled = true;
      adapter.currentPermission = LocationPermission.unableToDetermine;

      expect(await SafeLocation.checkStatus(), LocationAccessStatus.restricted);
      expect(await SafeLocation.currentPosition(), isNull);
    });
  });

  group('LocationController optional GPS & manual fallback', () {
    test('startup / silent getCurrentLocation NEVER prompts when Location Services are off', () async {
      adapter.serviceEnabled = false;
      final controller = LocationController(locationServiceInterface: locService);

      await controller.getCurrentLocation(requestPermission: false);

      expect(adapter.requestCalls, 0);
      expect(controller.accessStatus, LocationAccessStatus.serviceDisabled);
      expect(controller.hasActiveLocation, isFalse);
      expect(controller.activeCoordinates, isNull,
          reason: 'Must never fabricate GPS coordinates when none exist');
    });

    test('searchPlaces + resolvePlaceDetails + setManualLocation work with GPS disabled', () async {
      adapter.serviceEnabled = false;
      final controller = LocationController(locationServiceInterface: locService);

      final suggestions = await controller.searchPlaces('Cairo');
      expect(suggestions, hasLength(1));
      expect(suggestions.first.placeId, 'ChIJ_cairo');
      expect(suggestions.first.mainText, 'Cairo');

      final details = await controller.resolvePlaceDetails(suggestions.first.placeId);
      expect(details, isNotNull);
      expect(details!.coordinates.latitude, closeTo(30.0444, 0.0001));
      expect(details.coordinates.longitude, closeTo(31.2357, 0.0001));

      final zone = await controller.setManualLocation(
        details.coordinates,
        address: details.address,
      );

      expect(zone.isSuccess, isTrue);
      expect(zone.zoneIds, 'zone-egypt');
      expect(locService.savedZoneId, 'zone-egypt');
      expect(controller.hasManualLocation, isTrue);
      expect(controller.isUsingManualLocation, isTrue);
      expect(controller.activeCoordinates, details.coordinates);
      expect(controller.manualAddress, 'Cairo, Cairo Governorate, Egypt');
      expect(await controller.getCurrentPosition(requestPermission: false), details.coordinates);
      expect(adapter.requestCalls, 0);
    });

    test('saved manual location restores cleanly on next app launch without GPS', () async {
      adapter.serviceEnabled = false;
      locService.savedManual = (
        lat: 30.06,
        lng: 31.33,
        address: 'Nasr City, Cairo',
      );

      final controller = LocationController(locationServiceInterface: locService);

      expect(controller.hasManualLocation, isTrue);
      expect(controller.activeCoordinates?.latitude, 30.06);
      expect(controller.activeCoordinates?.longitude, 31.33);
      expect(controller.address, 'Nasr City, Cairo');
    });

    test('revoking permission mid-session cancels GPS stream and preserves manual fallback', () async {
      adapter.serviceEnabled = true;
      adapter.currentPermission = LocationPermission.whileInUse;
      adapter.positionToReturn = _pos(30.04, 31.23);

      final controller = LocationController(locationServiceInterface: locService);
      await controller.setManualLocation(
        const LatLng(30.06, 31.33),
        address: 'Nasr City',
      );
      await controller.getCurrentLocation(requestPermission: false);
      expect(controller.hasGpsLocation, isTrue);

      // Simulate user revoking permission in iOS Settings while app is running.
      adapter.currentPermission = LocationPermission.denied;
      adapter.streamController.addError(Exception('Permission revoked'));
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(controller.accessStatus, LocationAccessStatus.denied);
      expect(controller.hasGpsLocation, isFalse);
      expect(controller.hasManualLocation, isTrue);
      expect(controller.activeCoordinates, const LatLng(30.06, 31.33));
    });

    test('requestInitialLocationIfNeeded prompts once when services enabled, never when disabled', () async {
      // Services disabled: never prompts.
      adapter.serviceEnabled = false;
      final disabledCtl = LocationController(locationServiceInterface: locService);
      await disabledCtl.requestInitialLocationIfNeeded();
      expect(adapter.requestCalls, 0);

      // Services enabled + denied: prompts once and fetches live GPS if granted.
      adapter.serviceEnabled = true;
      adapter.currentPermission = LocationPermission.denied;
      adapter.requestResult = LocationPermission.whileInUse;
      adapter.positionToReturn = _pos(30.07, 31.28);

      final enabledCtl = LocationController(locationServiceInterface: locService);
      await enabledCtl.requestInitialLocationIfNeeded();
      expect(adapter.requestCalls, 1);
      expect(enabledCtl.accessStatus, LocationAccessStatus.granted);
      expect(enabledCtl.activeCoordinates?.latitude, closeTo(30.07, 0.0001));
      expect(enabledCtl.activeCoordinates?.longitude, closeTo(31.28, 0.0001));

      // If user denies on first prompt, calling again in the same session does not nag.
      adapter.requestCalls = 0;
      adapter.currentPermission = LocationPermission.denied;
      adapter.requestResult = LocationPermission.denied;
      final deniedCtl = LocationController(locationServiceInterface: locService);
      await deniedCtl.requestInitialLocationIfNeeded();
      await deniedCtl.requestInitialLocationIfNeeded();
      expect(adapter.requestCalls, 1);
    });
  });

  group('OutOfZoneController without GPS', () {
    test('does not crash or flag out-of-zone when GPS is off and no manual location is set', () async {
      adapter.serviceEnabled = false;
      final outOfZone = OutOfZoneController(outOfZoneServiceInterface: _FakeOutOfZoneService());

      await outOfZone.getZoneList();

      expect(outOfZone.polygones, hasLength(1));
      expect(outOfZone.currentCoordinates, isNull);
      expect(outOfZone.isDriverOutOfZone, isFalse);
    });

    test('uses real manually selected location to evaluate zone membership when GPS is off', () async {
      adapter.serviceEnabled = false;
      final loc = Get.put(LocationController(locationServiceInterface: locService));
      final outOfZone = Get.put(OutOfZoneController(outOfZoneServiceInterface: _FakeOutOfZoneService()));

      await outOfZone.getZoneList();
      await loc.setManualLocation(const LatLng(30.0444, 31.2357), address: 'Cairo');

      expect(outOfZone.currentCoordinates, const LatLng(30.0444, 31.2357));
      expect(outOfZone.isDriverOutOfZone, isFalse);

      await loc.setManualLocation(const LatLng(25.0, 25.0), address: 'Outside');
      expect(outOfZone.isDriverOutOfZone, isTrue);
    });
  });

  group('Non-blocking UI flows when Location Services are disabled', () {
    testWidgets('AccessLocationScreen offers manual selection and skip without forcing Settings', (tester) async {
      Get.put(LocationController(locationServiceInterface: locService));
      await tester.pumpWidget(const GetMaterialApp(home: AccessLocationScreen()));
      await tester.pump();

      expect(find.byKey(const Key('access_use_current_location_button')), findsOneWidget);
      expect(find.byKey(const Key('access_select_manually_button')), findsOneWidget);
      expect(find.byKey(const Key('access_skip_location_button')), findsOneWidget);
    });

    testWidgets('LocationPermissionPromptSheet for serviceDisabled always shows Manual + Not Now', (tester) async {
      Get.put(LocationController(locationServiceInterface: locService));
      await tester.pumpWidget(
        const GetMaterialApp(
          home: Scaffold(
            body: LocationPermissionPromptSheet(
              status: LocationAccessStatus.serviceDisabled,
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byKey(const Key('prompt_manual_location_button')), findsOneWidget);
      expect(find.byKey(const Key('prompt_open_settings_button')), findsOneWidget);
      expect(find.byKey(const Key('prompt_continue_without_location_button')), findsOneWidget);
      expect(find.byKey(const Key('prompt_allow_gps_button')), findsNothing);
    });

    testWidgets('ManualLocationPickerScreen renders search, service zones, and confirm button without GPS', (tester) async {
      adapter.serviceEnabled = false;
      Get.put(LocationController(locationServiceInterface: locService));
      final outOfZone = Get.put(OutOfZoneController(outOfZoneServiceInterface: _FakeOutOfZoneService()));
      await outOfZone.getZoneList();

      await tester.pumpWidget(const GetMaterialApp(home: ManualLocationPickerScreen()));
      await tester.pump();

      expect(find.byKey(const Key('manual_location_search_field')), findsOneWidget);
      expect(find.text('Cairo'), findsOneWidget);
      expect(find.byKey(const Key('confirm_manual_location_button')), findsOneWidget);
    });

    testWidgets('ConfirmationDialogWidget(fromOpenLocation: true) always includes a Not Now dismiss button', (tester) async {
      await tester.pumpWidget(
        GetMaterialApp(
          home: Scaffold(
            body: ConfirmationDialogWidget(
              icon: Images.logo,
              description: 'test',
              fromOpenLocation: true,
              onYesPressed: () {},
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('not_now'), findsOneWidget);
      expect(find.text('open_setting'), findsOneWidget);
    });
  });
}
