import 'package:ride_sharing_user_app/map/app_map.dart';

abstract class LocationServiceInterface {
  Future<dynamic> getZone(String lat, String lng);
  Future<bool?> saveUserZoneId(String zoneId);
  Future<dynamic> getAddressFromGeocode(LatLng? latLng);
  Future<dynamic> searchLocation(String text);
  Future<dynamic> getPlaceDetails(String placeId);
  Future<dynamic> storeLastLocationApi(String lat, String lng, String zoneID);
  Future<void> saveManualLocation(double lat, double lng, String address);
  ({double lat, double lng, String address})? getSavedManualLocation();
  Future<void> clearManualLocation();
}