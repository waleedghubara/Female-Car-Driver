import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:ride_sharing_user_app/common_widgets/zoom_drawer_context_widget.dart';
import 'package:flutter/services.dart';
import 'package:flutter_downloader/flutter_downloader.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:get/get.dart';
import 'package:ride_sharing_user_app/firebase_options.dart';
import 'package:ride_sharing_user_app/helper/notification_helper.dart';
import 'package:ride_sharing_user_app/helper/startup_guard.dart';
import 'package:ride_sharing_user_app/util/dimensions.dart';
import 'package:ride_sharing_user_app/util/images.dart';
import 'package:ride_sharing_user_app/features/map/screens/map_screen.dart';
import 'package:ride_sharing_user_app/features/ride/controllers/ride_controller.dart';
import 'package:ride_sharing_user_app/features/splash/controllers/splash_controller.dart';
import 'package:ride_sharing_user_app/helper/di_container.dart' as di;
import 'package:ride_sharing_user_app/helper/route_helper.dart';
import 'package:ride_sharing_user_app/localization/localization_controller.dart';
import 'package:ride_sharing_user_app/localization/messages.dart';
import 'package:ride_sharing_user_app/theme/dark_theme.dart';
import 'package:ride_sharing_user_app/theme/light_theme.dart';
import 'package:ride_sharing_user_app/theme/theme_controller.dart';
import 'package:ride_sharing_user_app/util/app_constants.dart';
import 'features/map/controllers/map_controller.dart';

final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
    FlutterLocalNotificationsPlugin();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
        statusBarIconBrightness: Brightness.dark,
        statusBarColor: Colors.transparent),
  );

  // Nothing before runApp may throw or hang: a failure here used to leave iOS
  // users on a black screen (see helper/startup_guard.dart).
  final bool firebaseReady = await initFirebaseSafely(
    hasApps: () => Firebase.apps.isNotEmpty,
    initialize: () => Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform),
    fallbackApp: () => Firebase.app(),
  );
  Map<String, Map<String, String>> languages = {};
  try {
    languages = await di.init();
  } catch (e) {
    debugPrint('di.init failed: $e');
  }

  RemoteMessage? remoteMessage;
  if (firebaseReady) {
    remoteMessage = await guardedStep<RemoteMessage?>(
      () => FirebaseMessaging.instance.getInitialMessage(),
      timeout: const Duration(seconds: 3),
      label: 'getInitialMessage',
    );
  }

  await guardedStep(
    () => NotificationHelper.initialize(flutterLocalNotificationsPlugin),
    label: 'notification init',
  );

  if (firebaseReady) {
    FirebaseMessaging.onBackgroundMessage(myBackgroundMessageHandler);
  }
  await guardedStep(
    () => SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]),
    label: 'orientation lock',
  );

  await guardedStep(
    () => FlutterDownloader.initialize(debug: kDebugMode, ignoreSsl: false),
    label: 'downloader init',
  );

  runApp(MyApp(languages: languages, notificationData: remoteMessage?.data));
}

class MyApp extends StatelessWidget {
  final Map<String, Map<String, String>> languages;
  final Map<String, dynamic>? notificationData;
  const MyApp({super.key, required this.languages, this.notificationData});

  @override
  Widget build(BuildContext context) {
    if (GetPlatform.isWeb) {
      Get.find<SplashController>().initSharedData();
    }

    return GetBuilder<ThemeController>(builder: (themeController) {
      return GetBuilder<LocalizationController>(builder: (localizeController) {
        return GetBuilder<SplashController>(builder: (configController) {
          return (GetPlatform.isWeb && configController.config == null)
              ? const SizedBox()
              : GetMaterialApp(
                  title: AppConstants.appName,
                  debugShowCheckedModeBanner: false,
                  navigatorKey: Get.key,
                  scrollBehavior: const MaterialScrollBehavior().copyWith(
                    dragDevices: {
                      PointerDeviceKind.mouse,
                      PointerDeviceKind.touch
                    },
                  ),
                  theme: themeController.darkTheme ? darkTheme : lightTheme,
                  locale: localizeController.locale,
                  translations: Messages(languages: languages),
                  fallbackLocale: Locale(AppConstants.languages[0].languageCode,
                      AppConstants.languages[0].countryCode),
                  initialRoute: RouteHelper.getSplashRoute(
                      notificationData: notificationData),
                  getPages: RouteHelper.routes,
                  defaultTransition: Transition.fade,
                  transitionDuration: const Duration(milliseconds: 500),
                  builder: (context, child) {
                    return MediaQuery(
                      data: MediaQuery.of(context)
                          .copyWith(textScaler: TextScaler.linear(0.95)),
                      child: SafeArea(
                        top: false,
                        child: GetBuilder<RideController>(
                            builder: (rideController) {
                          return Stack(
                            children: [
                              child!,
                              if (rideController.notSplashRoute) ...[
                                if (!(Get.find<SplashController>()
                                                .config
                                                ?.maintenanceMode !=
                                            null &&
                                        Get.find<SplashController>()
                                                .config
                                                ?.maintenanceMode
                                                ?.maintenanceStatus ==
                                            1 &&
                                        Get.find<SplashController>()
                                                .config
                                                ?.maintenanceMode
                                                ?.selectedMaintenanceSystem
                                                ?.driverApp ==
                                            1) ||
                                    Get.find<SplashController>()
                                        .haveOngoingRides()) ...[
                                  Positioned(
                                    top: Get.height * 0.3,
                                    right: 0,
                                    child: ValueListenableBuilder<bool>(
                                      valueListenable: ZoomDrawerState.drawerVisible,
                                      builder: (context, drawerVisible, child) =>
                                          drawerVisible ? const SizedBox.shrink() : child!,
                                      child: GestureDetector(
                                      onTap: () async {
                                        Response res =
                                            await rideController.getRideDetails(
                                                rideController.rideId ?? '1',
                                                fromHomeScreen: true);
                                        if (res.statusCode == 403 ||
                                            rideController.tripDetail
                                                    ?.currentStatus ==
                                                'returning' ||
                                            rideController.tripDetail
                                                    ?.currentStatus ==
                                                'returned') {
                                          Get.find<RiderMapController>()
                                              .setRideCurrentState(
                                                  RideState.initial);
                                        }
                                        Get.to(() => const MapScreen());
                                      },
                                      onHorizontalDragEnd:
                                          (DragEndDetails details) {
                                        _onHorizontalDrag(details);
                                        Get.to(() => const MapScreen());
                                      },
                                      child: Stack(children: [
                                        SizedBox(
                                            width:
                                                Dimensions.iconSizeExtraLarge,
                                            child: Image.asset(
                                                Images.homeToMapIcon,
                                                color: Theme.of(context)
                                                    .primaryColor)),
                                        Positioned(
                                            top: 0,
                                            bottom: 0,
                                            left: 5,
                                            right: 5,
                                            child: SizedBox(
                                                width: 15,
                                                child: Image.asset(Images.map,
                                                    color: Theme.of(context)
                                                        .colorScheme
                                                        .onPrimary)))
                                      ]),
                                    ),
                                    ),
                                  ),
                                ]
                              ]
                            ],
                          );
                        }),
                      ),
                    );
                  });
        });
      });
    });
  }

  void _onHorizontalDrag(DragEndDetails details) {
    if (details.primaryVelocity == 0) return;

    if (details.primaryVelocity!.compareTo(0) == -1) {
      debugPrint('dragged from left');
    } else {
      debugPrint('dragged from right');
    }
  }
}
