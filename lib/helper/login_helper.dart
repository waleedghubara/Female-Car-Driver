import 'dart:async';
import 'dart:io';
import 'package:get/get.dart';
import 'package:ride_sharing_user_app/features/auth/controllers/auth_controller.dart';
import 'package:ride_sharing_user_app/features/auth/screens/sign_in_screen.dart';
import 'package:ride_sharing_user_app/features/dashboard/screens/dashboard_screen.dart';
import 'package:ride_sharing_user_app/features/maintainance_mode/screens/maintainance_screen.dart';
import 'package:ride_sharing_user_app/features/out_of_zone/controllers/out_of_zone_controller.dart';
import 'package:ride_sharing_user_app/features/profile/controllers/profile_controller.dart';
import 'package:ride_sharing_user_app/features/splash/controllers/splash_controller.dart';
import 'package:ride_sharing_user_app/features/splash/domain/models/config_model.dart';
import 'package:ride_sharing_user_app/features/splash/screens/app_version_warning_screen.dart';
import 'package:ride_sharing_user_app/helper/firebase_helper.dart';
import 'package:ride_sharing_user_app/helper/notification_helper.dart';
import 'package:ride_sharing_user_app/util/app_constants.dart';
import 'pusher_helper.dart';

class LoginHelper {
  LoginHelper();

  void checkLoginRoutes(
      Map<String, dynamic>? notificationData, String? userName) {
    final ConfigModel? config = Get.find<SplashController>().config;
    if (_isForceUpdate(config)) {
      Get.offAll(() => const AppVersionWarningScreen());
      return;
    }

    FirebaseHelper().subscribeFirebaseTopic();
    if (Get.find<AuthController>().getUserToken().isNotEmpty) {
      PusherHelper.initializePusher();
    }

    Future.delayed(const Duration(milliseconds: 800), () async {
      if (Get.find<AuthController>().isLoggedIn()) {
        // Ensure returning drivers also have full notification access requested,
        // a synced FCM token, and an active onTokenRefresh listener.
        unawaited(Get.find<AuthController>().updateToken());

        // Load service zones without ever prompting for Location Services or
        // blocking app launch.
        Get.find<OutOfZoneController>().getZoneList();

        try {
          final Response value =
              await Get.find<ProfileController>().getProfileInfo();
          if (value.statusCode == 200) {
            final dynamic data = value.body is Map ? value.body['data'] : null;
            final String? driverId = data is Map ? data['id']?.toString() : null;
            if (driverId != null && driverId.isNotEmpty) {
              PusherHelper().driverTripRequestSubscribe(driverId);
            }

            if (notificationData != null) {
              NotificationHelper.notificationToRoute(
                notificationData,
                formSplash: true,
                userName: userName,
              );
            } else {
              Get.offAll(() => const DashboardScreen());
            }
          } else if (value.statusCode == 401) {
            Get.offAll(() => const SignInScreen());
          } else {
            // Do not trap the user on the splash screen if the profile call
            // hits a transient error; open the dashboard so they can retry.
            Get.offAll(() => const DashboardScreen());
          }
        } catch (_) {
          Get.offAll(() => const DashboardScreen());
        }
      } else {
        if (config?.maintenanceMode != null &&
            config!.maintenanceMode!.maintenanceStatus == 1 &&
            config.maintenanceMode!.selectedMaintenanceSystem?.driverApp == 1) {
          Get.offAll(() => const MaintenanceScreen());
        } else {
          Get.offAll(() => const SignInScreen());
        }
      }
    });
  }

  bool _isForceUpdate(ConfigModel? config) {
    double minimumVersion = Platform.isAndroid
        ? config?.androidAppMinimumVersion ?? 0
        : Platform.isIOS
            ? config?.iosAppMinimumVersion ?? 0
            : 0;

    return minimumVersion > 0 && minimumVersion > AppConstants.appVersion;
  }
}
