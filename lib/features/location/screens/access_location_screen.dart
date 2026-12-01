import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:ride_sharing_user_app/common_widgets/button_widget.dart';
import 'package:ride_sharing_user_app/common_widgets/loader_widget.dart';
import 'package:ride_sharing_user_app/features/auth/controllers/auth_controller.dart';
import 'package:ride_sharing_user_app/features/auth/screens/sign_in_screen.dart';
import 'package:ride_sharing_user_app/features/dashboard/screens/dashboard_screen.dart';
import 'package:ride_sharing_user_app/features/location/controllers/location_controller.dart';
import 'package:ride_sharing_user_app/features/location/screens/manual_location_picker_screen.dart';
import 'package:ride_sharing_user_app/features/location/widgets/location_permission_prompt_sheet.dart';
import 'package:ride_sharing_user_app/features/out_of_zone/controllers/out_of_zone_controller.dart';
import 'package:ride_sharing_user_app/helper/safe_location.dart';
import 'package:ride_sharing_user_app/util/dimensions.dart';
import 'package:ride_sharing_user_app/util/images.dart';
import 'package:ride_sharing_user_app/util/styles.dart';

class AccessLocationScreen extends StatelessWidget {
  final bool canSkip;
  const AccessLocationScreen({super.key, this.canSkip = true});

  void _navigateNext(BuildContext context) {
    if (Navigator.canPop(context)) {
      Get.back();
      return;
    }
    if (Get.find<AuthController>().isLoggedIn()) {
      Get.find<OutOfZoneController>().getZoneList();
      Get.offAll(() => const DashboardScreen());
    } else {
      Get.offAll(() => const SignInScreen());
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Scaffold(
        appBar: Navigator.canPop(context)
            ? AppBar(
                backgroundColor: Colors.transparent,
                elevation: 0,
                iconTheme: IconThemeData(
                  color: Theme.of(context).textTheme.bodyMedium?.color,
                ),
              )
            : null,
        body: Center(
          child: GetBuilder<LocationController>(builder: (locationController) {
            return SingleChildScrollView(
              padding: const EdgeInsets.all(Dimensions.paddingSizeLarge),
              child: SizedBox(
                width: Dimensions.webMaxWidth,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Image.asset(Images.mapLocationIcon, height: 200),
                    const SizedBox(height: Dimensions.paddingSizeDefault),
                    Text(
                      'find_customer_near_you'.tr,
                      textAlign: TextAlign.center,
                      style: textMedium.copyWith(
                        fontSize: Dimensions.fontSizeExtraLarge,
                        color: Get.isDarkMode
                            ? Theme.of(context).primaryColorLight
                            : Theme.of(context).primaryColor,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(Dimensions.paddingSizeDefault),
                      child: Text(
                        'location_rationale_desc'.tr,
                        textAlign: TextAlign.center,
                        style: textRegular.copyWith(
                          fontSize: Dimensions.fontSizeSmall,
                          color: Get.isDarkMode
                              ? Theme.of(context).primaryColorLight
                              : Theme.of(context).textTheme.bodyMedium?.color,
                        ),
                      ),
                    ),
                    const SizedBox(height: Dimensions.paddingSizeLarge),
                    BottomButton(
                      canSkip: canSkip,
                      onCompleted: () => _navigateNext(context),
                    ),
                  ],
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}

class BottomButton extends StatelessWidget {
  final bool canSkip;
  final VoidCallback onCompleted;
  const BottomButton({
    super.key,
    required this.canSkip,
    required this.onCompleted,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SizedBox(
        width: MediaQuery.of(context).size.width - 40,
        child: Column(
          children: [
            ButtonWidget(
              key: const Key('access_use_current_location_button'),
              buttonText: 'use_current_location'.tr,
              fontSize: Dimensions.fontSizeSmall,
              icon: Icons.my_location,
              onPressed: () async {
                final LocationController loc = Get.find<LocationController>();
                final bool granted =
                    await loc.checkPermission(requestIfDenied: true);
                if (granted) {
                  Get.dialog(const LoaderWidget(), barrierDismissible: false);
                  final value = await loc.getCurrentLocation(
                    requestPermission: false,
                  );
                  if (Get.isDialogOpen ?? false) {
                    Get.back();
                  }
                  if (value.latitude != 0 && value.longitude != 0) {
                    onCompleted();
                  } else {
                    await LocationPermissionPromptSheet.show(
                      status: LocationAccessStatus.serviceDisabled,
                      onManualSelected: onCompleted,
                      onContinueWithoutLocation: onCompleted,
                    );
                  }
                } else {
                  await LocationPermissionPromptSheet.show(
                    status: loc.accessStatus,
                    onGpsGranted: onCompleted,
                    onManualSelected: onCompleted,
                    onContinueWithoutLocation: onCompleted,
                  );
                }
              },
            ),
            const SizedBox(height: Dimensions.paddingSizeDefault),
            ButtonWidget(
              key: const Key('access_select_manually_button'),
              buttonText: 'select_location_manually'.tr,
              fontSize: Dimensions.fontSizeSmall,
              icon: Icons.edit_location_alt_outlined,
              transparent: true,
              showBorder: true,
              borderWidth: 1,
              onPressed: () async {
                final dynamic selected = await Get.to(
                  () => ManualLocationPickerScreen(
                    navigateToDashboard: !Navigator.canPop(context),
                  ),
                );
                if (selected == true) {
                  onCompleted();
                }
              },
            ),
            if (canSkip) ...[
              const SizedBox(height: Dimensions.paddingSizeSmall),
              TextButton(
                key: const Key('access_skip_location_button'),
                onPressed: onCompleted,
                child: Text(
                  'continue_without_location'.tr,
                  style: textMedium.copyWith(
                    fontSize: Dimensions.fontSizeSmall,
                    color: Theme.of(context).hintColor,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
