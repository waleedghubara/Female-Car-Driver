import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:get/get.dart';
import 'package:ride_sharing_user_app/data/api_checker.dart';
import 'package:ride_sharing_user_app/features/location/controllers/location_controller.dart';
import 'package:ride_sharing_user_app/features/out_of_zone/domain/models/zone_list_model.dart';
import 'package:ride_sharing_user_app/features/out_of_zone/domain/service/out_of_zone_service_interface.dart';
import 'package:ride_sharing_user_app/features/out_of_zone/widgets/out_of_zone_bottoms_sheet_widget.dart';
import 'package:ride_sharing_user_app/helper/map_helper.dart';
import 'package:ride_sharing_user_app/helper/safe_location.dart';
import 'package:ride_sharing_user_app/map/app_map.dart';

class OutOfZoneController extends GetxController implements GetxService {
  final OutOfZoneServiceInterface outOfZoneServiceInterface;
  OutOfZoneController({required this.outOfZoneServiceInterface});

  ZoneListModel? zoneListModel;
  LatLng? currentCoordinates;
  bool isDriverOutOfZone = false;
  List<List<LatLngPoint>> polygones = [];
  List<LatLngPoint> nearestZone = [];
  List<LatLngPoint> currentZone = [];
  Timer? _timer;
  bool _isShowDialog = true;

  void updateShowDialog(bool action) {
    _isShowDialog = action;
  }

  @override
  void onClose() {
    _timer?.cancel();
    super.onClose();
  }

  Future<void> getZoneList() async {
    try {
      final Response response = await outOfZoneServiceInterface.getZoneList();
      if (response.statusCode == 200 && response.body is Map) {
        polygones = [];
        zoneListModel = ZoneListModel.fromJson(response.body);
        for (final v in zoneListModel?.data ?? <Data>[]) {
          final List<LatLngPoint>? pts = v.zoneCoordinates?.coordinatesPoint;
          if (pts != null && pts.isNotEmpty) {
            polygones.add(pts);
          }
        }
        update();
        await findDriverCurrentZone();
      } else {
        ApiChecker.checkApi(response);
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('OutOfZoneController.getZoneList error: $e');
      }
    }
  }

  /// Reads the driver's real coordinates without ever prompting or throwing:
  /// prefers live GPS when granted and enabled, and falls back to the driver's
  /// explicitly selected manual working location. Returns false when neither
  /// is available.
  Future<bool> getDriverCurrentPosition() async {
    try {
      final Position? live = await SafeLocation.currentPosition(
        accuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 6),
      );
      if (live != null) {
        currentCoordinates = LatLng(live.latitude, live.longitude);
        return true;
      }
      if (Get.isRegistered<LocationController>()) {
        final LatLng? manual = Get.find<LocationController>().manualLocation;
        if (manual != null) {
          currentCoordinates = manual;
          return true;
        }
      }
      currentCoordinates = null;
      return false;
    } catch (e) {
      debugPrint('OutOfZoneController: could not get current position: $e');
      currentCoordinates = null;
      return false;
    }
  }

  /// Updates out-of-zone status immediately for a given real coordinate (live
  /// GPS or manually selected working location).
  void checkLocationAgainstZones(LatLng coords) {
    currentCoordinates = coords;
    if (polygones.isEmpty) {
      isDriverOutOfZone = false;
      update();
      return;
    }

    bool insideAny = false;
    for (int i = 0; i < polygones.length; i++) {
      if (MapHelper.isPointInPolygon(
          LatLngPoint(coords.latitude, coords.longitude), polygones[i])) {
        currentZone = polygones[i];
        insideAny = true;
        break;
      }
    }
    isDriverOutOfZone = !insideAny;
    nearestZone = MapHelper.findNearestPolygon(
      LatLngPoint(coords.latitude, coords.longitude),
      polygones,
    );
    update();
  }

  /// Computes the centroid of a service zone polygon so users can select a
  /// service zone manually even when GPS and geocoding are unavailable.
  static LatLng? polygonCentroid(List<LatLngPoint>? points) {
    if (points == null || points.isEmpty) return null;
    double latSum = 0;
    double lngSum = 0;
    for (final p in points) {
      latSum += p.latitude;
      lngSum += p.longitude;
    }
    return LatLng(latSum / points.length, lngSum / points.length);
  }

  Future<void> findDriverCurrentZone() async {
    if (polygones.isEmpty) {
      isDriverOutOfZone = false;
      update();
      return;
    }
    if (!await getDriverCurrentPosition() || currentCoordinates == null) {
      // No GPS and no manual location yet: do not flag as out-of-zone or
      // show blocking sheets.
      isDriverOutOfZone = false;
      update();
      return;
    }
    checkLocationAgainstZones(currentCoordinates!);
    outOfZoneOnListener();
  }

  void outOfZoneOnListener() {
    if (polygones.isEmpty || currentCoordinates == null) return;

    bool isBottomSheetOpen = false;
    nearestZone = MapHelper.findNearestPolygon(
      LatLngPoint(currentCoordinates!.latitude, currentCoordinates!.longitude),
      polygones,
    );

    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 10), (_) async {
      final bool hasPosition = await getDriverCurrentPosition();
      if (!hasPosition || currentCoordinates == null || polygones.isEmpty) {
        return;
      }

      final LatLngPoint point = LatLngPoint(
        currentCoordinates!.latitude,
        currentCoordinates!.longitude,
      );

      if (currentZone.isEmpty || !MapHelper.isPointInPolygon(point, currentZone)) {
        nearestZone = MapHelper.findNearestPolygon(point, polygones);
        if (MapHelper.isPointInPolygon(point, nearestZone)) {
          currentZone = nearestZone;
          isDriverOutOfZone = false;
          update();
          if ((Get.isBottomSheetOpen ?? false) && isBottomSheetOpen) {
            isBottomSheetOpen = false;
            if (Get.currentRoute != '/OutOfZoneMapView') {
              Get.back();
            }
            Get.back();
          }
        } else {
          isDriverOutOfZone = true;
          update();
          if (!(Get.isBottomSheetOpen ?? false) &&
              (Get.currentRoute != '/OutOfZoneMapView') &&
              _isShowDialog) {
            isBottomSheetOpen = true;
            await Get.bottomSheet(const OutOfZoneBottomSheetWidget());
            isBottomSheetOpen = false;
          }
        }
      } else {
        if (isDriverOutOfZone) {
          isDriverOutOfZone = false;
          update();
        }
        if ((Get.isBottomSheetOpen ?? false) && isBottomSheetOpen) {
          isBottomSheetOpen = false;
          Get.back();
        }
      }
    });
  }
}
