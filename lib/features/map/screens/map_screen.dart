import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:get/get.dart';
import 'package:ride_sharing_user_app/map/app_map.dart';
import 'package:just_the_tooltip/just_the_tooltip.dart';
import 'package:ride_sharing_user_app/common_widgets/expandable_bottom_sheet.dart';
import 'package:ride_sharing_user_app/features/profile/screens/profile_screen.dart';
import 'package:ride_sharing_user_app/features/ride/domain/models/trip_details_model.dart';
import 'package:ride_sharing_user_app/features/safety_setup/controllers/safety_alert_controller.dart';
import 'package:ride_sharing_user_app/features/safety_setup/widgets/safety_alert_bottomsheet_widget.dart';
import 'package:ride_sharing_user_app/features/splash/controllers/splash_controller.dart';
import 'package:ride_sharing_user_app/features/trip/screens/payment_received_screen.dart';
import 'package:ride_sharing_user_app/theme/theme_controller.dart';
import 'package:ride_sharing_user_app/util/app_constants.dart';
import 'package:ride_sharing_user_app/util/dimensions.dart';
import 'package:ride_sharing_user_app/util/images.dart';
import 'package:ride_sharing_user_app/util/styles.dart';
import 'package:ride_sharing_user_app/features/dashboard/screens/dashboard_screen.dart';
import 'package:ride_sharing_user_app/features/location/controllers/location_controller.dart';
import 'package:ride_sharing_user_app/features/location/screens/manual_location_picker_screen.dart';
import 'package:ride_sharing_user_app/features/location/widgets/location_permission_prompt_sheet.dart';
import 'package:ride_sharing_user_app/features/map/controllers/map_controller.dart';
import 'package:ride_sharing_user_app/features/map/widgets/custom_icon_card_widget.dart';
import 'package:ride_sharing_user_app/features/map/widgets/driver_header_info_widget.dart';
import 'package:ride_sharing_user_app/features/map/widgets/expendale_bottom_sheet_widget.dart';
import 'package:ride_sharing_user_app/features/ride/controllers/ride_controller.dart';
import 'package:ride_sharing_user_app/features/ride/screens/ride_request_list_screen.dart';
import 'package:ride_sharing_user_app/helper/safe_location.dart';

class MapScreen extends StatefulWidget {
  final String fromScreen;
  const MapScreen({super.key, this.fromScreen = 'home'});
  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> with WidgetsBindingObserver {
  AppMapController? _mapController;
  GlobalKey<ExpandableBottomSheetState> key =
      GlobalKey<ExpandableBottomSheetState>();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _findingCurrentRoute();
  }

  void _findingCurrentRoute() {
    Get.find<RideController>().updateRoute(false, notify: false);
    Get.find<RiderMapController>().setSheetHeight(
        Get.find<RiderMapController>().currentRideState == RideState.initial
            ? 300
            : 270,
        false);
    Get.find<RideController>().getPendingRideRequestList(1);
    Get.find<RiderMapController>().setMarkersInitialPosition();
    getCurrentLocation();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
      Get.find<LocationController>().refreshLocationStatus();
      if (Get.find<RiderMapController>().currentRideState != RideState.initial) {
        _setMapCurrentRoutes();
      }
    }
  }

  @override
  void dispose() {
    _mapController?.dispose();
    WidgetsBinding.instance.removeObserver(this);
    if (_locationSubscription != null) {
      _locationSubscription!.cancel();
    }
    super.dispose();
  }

  StreamSubscription? _locationSubscription;
  Marker? marker;
  AppMapController? _controller;

  Future<Uint8List> getMarker() async {
    ByteData byteData =
        await DefaultAssetBundle.of(context).load(Images.carTop);
    return byteData.buffer.asUint8List();
  }

  void updateMarkerAndCircle(Position? newLocalData, Uint8List imageData) {
    // Location/marker callbacks can arrive after the screen was closed.
    if (!mounted) return;
    LatLng latLng = LatLng(newLocalData!.latitude, newLocalData.longitude);
    setState(() {
      marker = Marker(
          markerId: const MarkerId("home"),
          position: latLng,
          rotation: newLocalData.heading,
          draggable: false,
          zIndexInt: 2,
          flat: true,
          anchor: const Offset(0.5, 0.5),
          icon: BitmapDescriptor.bytes(imageData));
    });
  }

  void getCurrentLocation() async {
    try {
      final LocationController locController = Get.find<LocationController>();
      final LocationAccessStatus status =
          await locController.refreshLocationStatus();
      if (status != LocationAccessStatus.granted) {
        // Location Services off or permission denied: do not prompt
        // automatically or throw. Keep manual location (if selected) active.
        return;
      }

      Uint8List imageData = await getMarker();
      final Position? location = await SafeLocation.currentPosition(
        accuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 6),
      );
      if (!mounted || location == null) return;
      final LatLng currentLatLng = LatLng(location.latitude, location.longitude);
      updateMarkerAndCircle(location, imageData);
      if (Get.find<RiderMapController>().currentRideState == RideState.initial) {
        Get.find<RiderMapController>().updateMarkerAndCircle(currentLatLng);
        _mapController?.animateCamera(
          CameraUpdate.newCameraPosition(
            CameraPosition(
              target: currentLatLng,
              zoom: 16,
            ),
          ),
        );
      }
      if (_locationSubscription != null) {
        _locationSubscription!.cancel();
      }

      _locationSubscription =
          SafeLocation.adapter.getPositionStream().listen(
        (newLocalData) {
          final LatLng updatedLatLng =
              LatLng(newLocalData.latitude, newLocalData.longitude);
          updateMarkerAndCircle(newLocalData, imageData);
          if (_controller != null &&
              Get.find<RiderMapController>().currentRideState ==
                  RideState.initial) {
            _controller!.moveCamera(CameraUpdate.newCameraPosition(
                CameraPosition(
                    bearing: newLocalData.heading >= 0 ? newLocalData.heading : 0,
                    target: updatedLatLng,
                    tilt: 0,
                    zoom: 16)));
          }
        },
        onError: (_) {
          _locationSubscription?.cancel();
          _locationSubscription = null;
          if (mounted) {
            Get.find<LocationController>().refreshLocationStatus();
          }
        },
        cancelOnError: true,
      );
    } on PlatformException catch (e) {
      if (e.code == 'PERMISSION_DENIED') {
        debugPrint("Permission Denied");
      }
    } catch (_) {
      // Never crash map screen when GPS is unavailable.
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: PopScope(
        canPop: Navigator.canPop(context),
        onPopInvokedWithResult: (res, val) {
          if (res) {
            Get.find<RideController>().getOngoingParcelList();
            Get.find<RideController>().ongoingTripList();
            Get.find<RideController>().updateRoute(true, notify: true);
          } else {
            Get.offAll(() => const DashboardScreen());
          }
        },
        child: Scaffold(
          resizeToAvoidBottomInset: false,
          body: GetBuilder<RiderMapController>(builder: (riderMapController) {
            return GetBuilder<RideController>(builder: (rideController) {
              return ExpandableBottomSheet(
                key: key,
                persistentContentHeight: riderMapController.sheetHeight,
                background:
                    GetBuilder<RideController>(builder: (rideController) {
                  return Stack(children: [
                    Padding(
                      padding: EdgeInsets.only(
                        bottom: riderMapController.sheetHeight -
                            (Get.find<RiderMapController>().currentRideState ==
                                    RideState.initial
                                ? 80
                                : 20),
                      ),
                      child: GetBuilder<LocationController>(
                        builder: (locationController) {
                          final Set<Marker> displayMarkers =
                              Set<Marker>.of(riderMapController.markers);
                          if (marker != null &&
                              !displayMarkers
                                  .any((m) => m.markerId == marker!.markerId)) {
                            displayMarkers.add(marker!);
                          }
                          final bool gpsGranted =
                              locationController.accessStatus ==
                                  LocationAccessStatus.granted;
                          return AppMap(
                            style: Get.isDarkMode
                                ? Get.find<ThemeController>().darkMap
                                : Get.find<ThemeController>().lightMap,
                            initialCameraPosition: CameraPosition(
                              target: (rideController.tripDetail != null &&
                                      rideController
                                              .tripDetail!.pickupCoordinates !=
                                          null)
                                  ? LatLng(
                                      rideController.tripDetail!
                                          .pickupCoordinates!.coordinates![1],
                                      rideController.tripDetail!
                                          .pickupCoordinates!.coordinates![0],
                                    )
                                  : locationController.initialPosition,
                              zoom: 16,
                            ),
                            onMapCreated: (AppMapController controller) async {
                              riderMapController.mapController = controller;
                              _mapController = controller;
                              _controller = controller;
                              if (riderMapController.currentRideState.name !=
                                  'initial') {
                                if (riderMapController.currentRideState.name ==
                                        'accepted' ||
                                    riderMapController.currentRideState.name ==
                                        AppConstants.ongoing) {
                                  Get.find<RideController>().remainingDistance(
                                      Get.find<RideController>()
                                          .tripDetail!
                                          .id!,
                                      mapBound: true);
                                } else {
                                  riderMapController
                                      .getPickupToDestinationPolyline();
                                }
                              } else {
                                final LatLng? current =
                                    locationController.activeCoordinates;
                                if (current != null) {
                                  riderMapController
                                      .updateMarkerAndCircle(current);
                                  await controller.moveCamera(
                                    CameraUpdate.newCameraPosition(
                                      CameraPosition(target: current, zoom: 16),
                                    ),
                                  );
                                }
                                await locationController.getCurrentLocation(
                                  mapController: controller,
                                  isAnimate: true,
                                  requestPermission: false,
                                );
                              }
                            },
                            onCameraMove: (CameraPosition cameraPosition) {},
                            onCameraIdle: () {},
                            minMaxZoomPreference: const MinMaxZoomPreference(
                                0, AppConstants.mapZoom),
                            markers: displayMarkers,
                            polylines: riderMapController.polylines,
                            myLocationEnabled: gpsGranted,
                            myLocationButtonEnabled: false,
                            zoomControlsEnabled: false,
                            compassEnabled: false,
                            trafficEnabled: riderMapController.isTrafficEnable,
                            indoorViewEnabled: true,
                            mapToolbarEnabled: true,
                          );
                        },
                      ),
                    ),
                    InkWell(
                      onTap: () => Get.to(const ProfileScreen()),
                      child: const DriverHeaderInfoWidget(),
                    ),
                    GetBuilder<LocationController>(
                        builder: (locationController) {
                      if (locationController.accessStatus ==
                          LocationAccessStatus.granted) {
                        return const SizedBox.shrink();
                      }
                      final bool hasManual =
                          locationController.hasManualLocation;
                      return Positioned(
                        top: GetPlatform.isIOS ? 128 : 104,
                        left: Dimensions.paddingSizeDefault,
                        right: Dimensions.paddingSizeDefault,
                        child: Material(
                          elevation: 3,
                          borderRadius:
                              BorderRadius.circular(Dimensions.radiusDefault),
                          color: Theme.of(context).cardColor,
                          child: InkWell(
                            key: const Key('map_manual_location_banner'),
                            borderRadius: BorderRadius.circular(
                                Dimensions.radiusDefault),
                            onTap: () async {
                              final dynamic selected = await Get.to(
                                () => const ManualLocationPickerScreen(
                                    navigateToDashboard: false),
                              );
                              if (selected == true &&
                                  locationController.activeCoordinates !=
                                      null) {
                                _mapController?.moveCamera(
                                  CameraUpdate.newCameraPosition(
                                    CameraPosition(
                                      target: locationController
                                          .activeCoordinates!,
                                      zoom: 15,
                                    ),
                                  ),
                                );
                              }
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: Dimensions.paddingSizeDefault,
                                vertical: Dimensions.paddingSizeSmall,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    hasManual
                                        ? Icons.edit_location_alt_outlined
                                        : Icons.location_off_outlined,
                                    size: 18,
                                    color: Theme.of(context).primaryColor,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      hasManual
                                          ? '${'manual_location_active'.tr}: ${locationController.manualAddress.isNotEmpty ? locationController.manualAddress : 'selected_area'.tr}'
                                          : 'gps_off_select_location_banner'.tr,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: textMedium.copyWith(
                                        fontSize: Dimensions.fontSizeExtraSmall,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    hasManual ? 'change'.tr : 'set_location'.tr,
                                    style: textBold.copyWith(
                                      fontSize: Dimensions.fontSizeExtraSmall,
                                      color: Theme.of(context).primaryColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                    Positioned(
                        bottom: Get.width * 0.87,
                        right: 0,
                        child: Align(
                          alignment: Alignment.bottomRight,
                          child: GetBuilder<LocationController>(
                              builder: (locationController) {
                            return CustomIconCardWidget(
                              title: '',
                              icon: riderMapController.isTrafficEnable
                                  ? Images.trafficOnlineIcon
                                  : Images.trafficOfflineIcon,
                              iconColor: riderMapController.isTrafficEnable
                                  ? Theme.of(context)
                                      .colorScheme
                                      .secondaryContainer
                                  : Theme.of(context).hintColor,
                              onTap: () =>
                                  riderMapController.toggleTrafficView(),
                            );
                          }),
                        )),
                    Positioned(
                        bottom: Get.width * 0.73,
                        right: 0,
                        child: Align(
                          alignment: Alignment.bottomRight,
                          child: GetBuilder<LocationController>(
                              builder: (locationController) {
                            return CustomIconCardWidget(
                              iconColor: Theme.of(context).primaryColor,
                              title: '',
                              icon: Images.currentLocation,
                              onTap: () async {
                                final LocationAccessStatus status =
                                    await locationController
                                        .refreshLocationStatus();
                                if (status == LocationAccessStatus.granted) {
                                  await locationController.getCurrentLocation(
                                    mapController: _mapController,
                                    isAnimate: true,
                                    requestPermission: false,
                                  );
                                } else {
                                  await LocationPermissionPromptSheet.show(
                                    status: status,
                                    onGpsGranted: () async {
                                      await locationController
                                          .getCurrentLocation(
                                        mapController: _mapController,
                                        isAnimate: true,
                                        requestPermission: false,
                                      );
                                    },
                                    onManualSelected: () {
                                      final LatLng? target = locationController
                                          .activeCoordinates;
                                      if (target != null) {
                                        _mapController?.moveCamera(
                                          CameraUpdate.newCameraPosition(
                                            CameraPosition(
                                              target: target,
                                              zoom: 15,
                                            ),
                                          ),
                                        );
                                      }
                                    },
                                  );
                                }
                              },
                            );
                          }),
                        )),
                    Positioned(
                        child: Align(
                      alignment: Alignment.centerLeft,
                      child: GestureDetector(
                        onTap: () {
                          Get.find<RideController>()
                              .updateRoute(true, notify: true);
                          Get.off(() => const DashboardScreen());
                        },
                        onHorizontalDragEnd: (DragEndDetails details) {
                          _onHorizontalDrag(details);
                          Get.find<RideController>()
                              .updateRoute(true, notify: true);
                          Get.off(() => const DashboardScreen());
                        },
                        child: Stack(children: [
                          SizedBox(
                              width: Dimensions.iconSizeExtraLarge,
                              child: Image.asset(
                                Images.mapToHomeIcon,
                                color: Theme.of(context).primaryColor,
                              )),
                          Positioned(
                            top: 0,
                            bottom: 0,
                            left: 5,
                            right: 5,
                            child: SizedBox(
                                width: 15,
                                child: Image.asset(
                                  Images.homeSmallIcon,
                                  color:
                                      Theme.of(context).colorScheme.onPrimary,
                                )),
                          )
                        ]),
                      ),
                    )),
                    if (_isSafetyFeatureActive())
                      Positioned(
                          bottom: Get.height * 0.48,
                          right: 0,
                          child: Align(
                              alignment: Alignment.bottomRight,
                              child: JustTheTooltip(
                                backgroundColor: Get.isDarkMode
                                    ? Theme.of(context).primaryColor
                                    : Theme.of(context)
                                        .textTheme
                                        .bodyMedium!
                                        .color,
                                controller: rideController.justTheController,
                                preferredDirection: AxisDirection.right,
                                tailLength: 10,
                                tailBaseWidth: 20,
                                content: Container(
                                  width: 130,
                                  padding: const EdgeInsets.all(
                                      Dimensions.paddingSizeSmall),
                                  child: Text(
                                    'safety_alert_sent'.tr,
                                    style: textRegular.copyWith(
                                      color: Colors.white,
                                      fontSize: Dimensions.fontSizeSmall,
                                    ),
                                  ),
                                ),
                                child: GetBuilder<SafetyAlertController>(
                                    builder: (safetyAlertController) {
                                  return CustomIconCardWidget(
                                    title: '',
                                    icon: safetyAlertController.currentState ==
                                            SafetyAlertState.afterSendAlert
                                        ? Images.shieldCheckIcon
                                        : Images.safelyShieldIcon2,
                                    backGroundColor:
                                        safetyAlertController.currentState ==
                                                SafetyAlertState.afterSendAlert
                                            ? Colors.red
                                            : null,
                                    onTap: () {
                                      Get.bottomSheet(
                                        isScrollControlled: true,
                                        const SafetyAlertBottomSheetWidget(),
                                        backgroundColor:
                                            Theme.of(context).cardColor,
                                        isDismissible: false,
                                      );
                                    },
                                  );
                                }),
                              ))),
                  ]);
                }),
                persistentHeader: SizedBox(
                    height: 50,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.start,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Center(child: GetBuilder<RideController>(
                            builder: (rideController) {
                          return InkWell(
                            onTap: () =>
                                Get.to(() => const RideRequestScreen()),
                            child: Container(
                              decoration: BoxDecoration(
                                color: Theme.of(context).primaryColor,
                                borderRadius: BorderRadius.circular(
                                    Dimensions.paddingSizeExtraLarge),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: Dimensions.paddingSizeDefault,
                                  vertical: Dimensions.paddingSizeSmall,
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    SizedBox(
                                        height: Dimensions.iconSizeSmall,
                                        child: Image.asset(Images.reqListIcon)),
                                    const SizedBox(
                                        width: Dimensions.paddingSizeSmall),
                                    Text(
                                      '${rideController.pendingRideRequestModel?.totalSize ?? 0} ${'more_request'.tr}',
                                      style: textRegular.copyWith(
                                          color: Colors.white),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        })),
                      ],
                    )),
                expandableContent: Builder(builder: (context) {
                  return Column(mainAxisSize: MainAxisSize.min, children: [
                    RiderBottomSheetWidget(expandableKey: key),
                    SizedBox(height: MediaQuery.of(context).viewInsets.bottom),
                  ]);
                }),
              );
            });
          }),
        ),
      ),
    );
  }

  void _onHorizontalDrag(DragEndDetails details) {
    if (details.primaryVelocity == 0)
      return; // user have just tapped on screen (no dragging)

    if (details.primaryVelocity!.compareTo(0) == -1) {
    } else {}
  }

  void _setMapCurrentRoutes() async {
    await Get.find<RideController>()
        .getRideDetails(Get.find<RideController>().tripDetail?.id ?? '');
    TripDetail? tripDetail = Get.find<RideController>().tripDetail;
    if (tripDetail?.currentStatus == AppConstants.accepted ||
        tripDetail?.currentStatus == AppConstants.outForPickup) {
      if (tripDetail?.currentStatus == AppConstants.outForPickup) {
        Get.find<RiderMapController>()
            .setRideCurrentState(RideState.outForPickup);
      } else {
        Get.find<RiderMapController>().setRideCurrentState(RideState.accepted);
      }
      Get.find<RideController>().updateRoute(false, notify: true);
      Get.find<RiderMapController>().setMarkersInitialPosition();
    } else if (tripDetail?.currentStatus == AppConstants.ongoing) {
      Get.find<RiderMapController>().setRideCurrentState(RideState.ongoing);
      Get.find<RideController>().updateRoute(false, notify: true);
      Get.find<RiderMapController>().setMarkersInitialPosition();
    } else if (tripDetail?.currentStatus == AppConstants.completed &&
        tripDetail?.paymentStatus == AppConstants.unPaid) {
      Get.find<RideController>().getFinalFare(tripDetail!.id!);
      Get.offAll(() => const PaymentReceivedScreen());
    } else if (tripDetail?.currentStatus == AppConstants.cancelled) {
      Get.offAll(() => const DashboardScreen());
    }
  }

  bool _isSafetyFeatureActive() {
    return (Get.find<SplashController>().config?.safetyFeatureStatus ??
                false) &&
            (Get.find<RiderMapController>().currentRideState.name ==
                AppConstants.ongoing) &&
            Get.find<RideController>().tripDetail?.type != AppConstants.parcel
        ? true
        : false;
  }
}
