import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';
import 'package:ride_sharing_user_app/data/api_client.dart';
import 'package:ride_sharing_user_app/features/auth/domain/repositories/auth_repository_interface.dart';
import 'package:ride_sharing_user_app/util/app_constants.dart';
import 'package:ride_sharing_user_app/features/auth/domain/models/signup_body.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AuthRepository implements AuthRepositoryInterface {
  final ApiClient apiClient;
  final SharedPreferences sharedPreferences;
  AuthRepository({required this.apiClient, required this.sharedPreferences});

  @override
  Future<Response?> login({required String phone, required String password}) async {
    return await apiClient.postData(AppConstants.loginUri,
        {"phone_or_email": phone, "password": password});
  }

  @override
  Future<Response?> logOut() async {
    return await apiClient.postData(AppConstants.logout, {});
  }

  @override
  Future<Response> registration({required SignUpBody signUpBody, XFile? profileImage, List<MultipartBody>? identityImage, List<MultipartDocument>? documents}) async {
    return await apiClient.postMultipartData(AppConstants.registration,
      signUpBody.toJson(),
      identityImage!,
      MultipartBody('profile_image', profileImage), documents ?? []);
  }


  @override
  Future<Response?> sendOtp({required String phone}) async {
    return await apiClient.postData(AppConstants.sendOtp,
        {"phone_or_email": phone});
  }

  @override
  Future<Response?> verifyOtp({required String phone, required String otp}) async {
    return await apiClient.postData(AppConstants.otpVerification,
        {"phone_or_email": phone,
          "otp": otp
        });
  }

  @override
  Future<Response?> verifyFirebaseOtp({required String phone, required String otp, required String session}) async {
    return await apiClient.postData(AppConstants.otpFirebaseVerification,
        {"phone_or_email": phone,
          "code": otp,
          "session_info": session
        });
  }

  @override
  Future<Response?> resetPassword(String phoneOrEmail, String password) async {
    return await apiClient.postData(AppConstants.resetPassword,
      { "phone_or_email": phoneOrEmail,
        "password": password,},
    );
  }

  @override
  Future<Response?> changePassword(String oldPassword, String password) async {
    return await apiClient.postData(AppConstants.changePassword,
      { "password": oldPassword,
        "new_password": password,
      },
    );
  }



  static bool _tokenRefreshListenerBound = false;
  String? deviceToken;

  Future<void> _waitForApnsTokenOnIos() async {
    if (!GetPlatform.isIOS || GetPlatform.isWeb) return;
    for (int i = 0; i < 10; i++) {
      try {
        final String? apns = await FirebaseMessaging.instance.getAPNSToken();
        if (apns != null && apns.isNotEmpty) return;
      } catch (_) {
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
  }

  void _bindTokenRefreshListener() {
    if (_tokenRefreshListenerBound || GetPlatform.isWeb) return;
    _tokenRefreshListenerBound = true;
    FirebaseMessaging.instance.onTokenRefresh.listen((String newToken) async {
      if (newToken.isEmpty) return;
      deviceToken = newToken;
      await saveDeviceToken();
      if ((sharedPreferences.getString(AppConstants.token) ?? '').isEmpty) {
        return;
      }
      try {
        await apiClient.postData(
            AppConstants.fcmTokenUpdate, {"_method": "put", "fcm_token": newToken});
      } catch (_) {}
    });
  }

  @override
  Future<Response?> updateToken() async {
    if (GetPlatform.isIOS) {
      try {
        await FirebaseMessaging.instance
            .setForegroundNotificationPresentationOptions(
                alert: true, badge: true, sound: true);
        NotificationSettings settings =
            await FirebaseMessaging.instance.requestPermission(
          alert: true,
          announcement: false,
          badge: true,
          carPlay: false,
          criticalAlert: false,
          provisional: false,
          sound: true,
        );
        if (settings.authorizationStatus == AuthorizationStatus.authorized ||
            settings.authorizationStatus == AuthorizationStatus.provisional) {
          await _waitForApnsTokenOnIos();
          deviceToken = await _saveDeviceToken();
          if (deviceToken != null && deviceToken!.isNotEmpty) {
            await saveDeviceToken();
          }
        }
      } catch (_) {}
    } else if (!GetPlatform.isWeb) {
      try {
        await FirebaseMessaging.instance.requestPermission(
          alert: true,
          announcement: false,
          badge: true,
          carPlay: false,
          criticalAlert: false,
          provisional: false,
          sound: true,
        );
      } catch (_) {}
      deviceToken = await _saveDeviceToken();
      if (deviceToken != null && deviceToken!.isNotEmpty) {
        await saveDeviceToken();
      }
    } else {
      deviceToken = await _saveDeviceToken();
      await saveDeviceToken();
    }

    _bindTokenRefreshListener();

    if (!GetPlatform.isWeb) {
      try {
        await FirebaseMessaging.instance.subscribeToTopic(AppConstants.topic);
      } catch (_) {}
    }
    if (deviceToken == null || deviceToken!.isEmpty || deviceToken == '@') {
      return const Response(statusCode: 200);
    }
    return await apiClient.postData(
        AppConstants.fcmTokenUpdate, {"_method": "put", "fcm_token": deviceToken});
  }

  Future<String?> _saveDeviceToken() async {
    String? token;
    try {
      token = await FirebaseMessaging.instance.getToken();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('FCM getToken error: $e');
      }
    }
    if (token != null && kDebugMode) {
      debugPrint('--------Device Token---------- $token');
    }
    return token;
  }

  @override
  Future<Response?> forgetPassword(String? phone) async {
    return await apiClient.postData(AppConstants.configUri, {"phone_or_email": phone});
  }



  @override
  Future<Response?> verifyPhone(String phone, String otp) async {
    return await apiClient.postData(AppConstants.configUri, {"phone": phone, "otp": otp});
  }

  @override
  Future<bool?> saveUserToken(String token, String zoneId) async {
    apiClient.token = token;
    apiClient.updateHeader(token, sharedPreferences.getString(AppConstants.languageCode), "latitude", "longitude", zoneId);
    return await sharedPreferences.setString(AppConstants.token, token);

  }

  @override
  String getUserToken() {
    return sharedPreferences.getString(AppConstants.token) ?? "";
  }

  @override
  bool isLoggedIn() {
    return sharedPreferences.containsKey(AppConstants.token);
  }

  @override
  bool clearSharedData() {
    sharedPreferences.remove(AppConstants.token);
    return true;
  }

  @override
  Future<void> saveUserCredential(String code ,String number, String password) async {
    try {
      await sharedPreferences.setString(AppConstants.userPassword, password);
      await sharedPreferences.setString(AppConstants.userNumber, number);
      await sharedPreferences.setString(AppConstants.loginCountryCode, code);

    } catch (e) {
      rethrow;
    }
  }

  @override
  Future<void> saveDeviceToken() async {
    try {
      await sharedPreferences.setString(AppConstants.deviceToken, deviceToken??'');
    } catch (e) {
      rethrow;
    }
  }

  @override
  String getDeviceToken() {
    return sharedPreferences.getString(AppConstants.deviceToken) ?? "";
  }
  
  @override
  String getUserNumber() {
   return sharedPreferences.getString(AppConstants.userNumber) ?? "";
  }

  @override
  String getUserCountryCode() {
   // return sharedPreferences.getString(AppConstants.USER_COUNTRY_CODE) ?? "";
    return "";
  }

  @override
  String getUserPassword() {
    return sharedPreferences.getString(AppConstants.userPassword) ?? "";
  }

  @override
  bool isNotificationActive() {
    //return sharedPreferences.getBool(AppConstants.NOTIFICATION) ?? true;
    return true;
  }

  @override
  toggleNotificationSound(bool isNotification){
    //sharedPreferences.setBool(AppConstants.NOTIFICATION, isNotification);
  }

  @override
  Future<bool> clearUserCredential() async {
    await sharedPreferences.remove(AppConstants.userPassword);
    return await sharedPreferences.remove(AppConstants.userNumber);
  }

  @override
  bool clearSharedAddress(){
    //sharedPreferences.remove(AppConstants.USER_ADDRESS);
    return true;
  }
  
  @override
  String getZonId() {
    return sharedPreferences.getString(AppConstants.zoneId) ?? "";

  }
  
  @override
  Future<void> updateZone(String zoneId) async {
    try {
      await sharedPreferences.setString(AppConstants.zoneId, zoneId);
      apiClient.updateHeader(sharedPreferences.getString(AppConstants.token) ?? '', sharedPreferences.getString(AppConstants.languageCode), 'latitude', 'longitude', zoneId);
    } catch (e) {
      rethrow;
    }
  }

  @override
  Future add(value) {
    // TODO: implement add
    throw UnimplementedError();
  }

  @override
  Future delete(int id) {
    // TODO: implement delete
    throw UnimplementedError();
  }

  @override
  Future get(String id) {
    // TODO: implement get
    throw UnimplementedError();
  }

  @override
  Future getList({int? offset = 1}) {
    // TODO: implement getList
    throw UnimplementedError();
  }

  @override
  Future update(Map<String, dynamic> body, int id) {
    // TODO: implement update
    throw UnimplementedError();
  }

  @override
  Future<Response?> permanentDelete() async{
    return await apiClient.postData(AppConstants.permanentDelete, {});
  }

  @override
  Future<void> saveRideCreatedTime(DateTime dateTime) async {
     await sharedPreferences.setString('DateTime', dateTime.toString());
  }

  @override
  Future<String> remainingTime() async{
    return  sharedPreferences.getString('DateTime') ?? '';
  }

  @override
  String getLoginCountryCode() {
    return sharedPreferences.getString(AppConstants.loginCountryCode) ?? "";
  }
  @override
  Future<Response?> isUserRegistered({required String phone}) async {
    return await apiClient.postData(AppConstants.checkRegisteredUserUri,
        {"phone_or_email": phone});
  }

}
