
import 'package:ride_sharing_user_app/map/app_map.dart';
import 'package:ride_sharing_user_app/features/location/domain/repositories/location_repository_interface.dart';
import 'package:ride_sharing_user_app/features/location/domain/services/location_service_interface.dart';

class LocationService implements LocationServiceInterface{
  final LocationRepositoryInterface locationRepositoryInterface;
  LocationService({required this.locationRepositoryInterface});

  @override
  Future getAddressFromGeocode(LatLng? latLng) {
    return locationRepositoryInterface.getAddressFromGeocode(latLng);
  }


  @override
  Future getZone(String lat, String lng) {
    return locationRepositoryInterface.getZone(lat, lng);
  }

  @override
  Future<bool?> saveUserZoneId(String zoneId) {
    return locationRepositoryInterface.saveUserZoneId(zoneId);
  }

  @override
  Future searchLocation(String text) {
    return locationRepositoryInterface.searchLocation(text);
  }

  @override
  Future getPlaceDetails(String placeId) {
    return locationRepositoryInterface.getPlaceDetails(placeId);
  }

  @override
  Future storeLastLocationApi(String lat, String lng, String zoneID) {
    return locationRepositoryInterface.storeLastLocationApi(lat, lng, zoneID);
  }

  @override
  Future<void> saveManualLocation(double lat, double lng, String address) {
    return locationRepositoryInterface.saveManualLocation(lat, lng, address);
  }

  @override
  ({double lat, double lng, String address})? getSavedManualLocation() {
    return locationRepositoryInterface.getSavedManualLocation();
  }

  @override
  Future<void> clearManualLocation() {
    return locationRepositoryInterface.clearManualLocation();
  }


}