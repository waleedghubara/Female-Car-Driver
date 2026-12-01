import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:ride_sharing_user_app/common_widgets/button_widget.dart';
import 'package:ride_sharing_user_app/features/location/controllers/location_controller.dart';
import 'package:ride_sharing_user_app/features/location/screens/manual_location_picker_screen.dart';
import 'package:ride_sharing_user_app/helper/safe_location.dart';
import 'package:ride_sharing_user_app/util/dimensions.dart';
import 'package:ride_sharing_user_app/util/styles.dart';

/// Non-blocking bottom sheet that explains why location is helpful when the
/// user explicitly activates a location-dependent feature and always provides
/// a manual location selection alternative plus a "Not Now" dismiss action.
class LocationPermissionPromptSheet extends StatelessWidget {
  final LocationAccessStatus status;
  final VoidCallback? onGpsGranted;
  final VoidCallback? onManualSelected;
  final VoidCallback? onContinueWithoutLocation;
  final String? continueLabel;

  const LocationPermissionPromptSheet({
    super.key,
    required this.status,
    this.onGpsGranted,
    this.onManualSelected,
    this.onContinueWithoutLocation,
    this.continueLabel,
  });

  static Future<void> show({
    required LocationAccessStatus status,
    VoidCallback? onGpsGranted,
    VoidCallback? onManualSelected,
    VoidCallback? onContinueWithoutLocation,
    String? continueLabel,
  }) async {
    await Get.bottomSheet(
      LocationPermissionPromptSheet(
        status: status,
        onGpsGranted: onGpsGranted,
        onManualSelected: onManualSelected,
        onContinueWithoutLocation: onContinueWithoutLocation,
        continueLabel: continueLabel,
      ),
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
    );
  }

  String _titleFor(LocationAccessStatus status) {
    switch (status) {
      case LocationAccessStatus.serviceDisabled:
        return 'location_services_disabled_title'.tr;
      case LocationAccessStatus.deniedForever:
      case LocationAccessStatus.restricted:
        return 'location_permission_disabled_title'.tr;
      case LocationAccessStatus.denied:
      case LocationAccessStatus.granted:
        return 'location_access_optional_title'.tr;
    }
  }

  String _descriptionFor(LocationAccessStatus status) {
    switch (status) {
      case LocationAccessStatus.serviceDisabled:
        return 'location_services_disabled_desc'.tr;
      case LocationAccessStatus.deniedForever:
      case LocationAccessStatus.restricted:
        return 'location_permission_disabled_desc'.tr;
      case LocationAccessStatus.denied:
      case LocationAccessStatus.granted:
        return 'location_rationale_desc'.tr;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool canRequestInApp = status == LocationAccessStatus.denied;
    final bool showSettingsOption =
        status == LocationAccessStatus.serviceDisabled ||
            status == LocationAccessStatus.deniedForever ||
            status == LocationAccessStatus.restricted;

    return SafeArea(
      top: false,
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(24),
            topRight: Radius.circular(24),
          ),
        ),
        padding: const EdgeInsets.all(Dimensions.paddingSizeLarge),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Theme.of(context).hintColor.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: Dimensions.paddingSizeLarge),
              Container(
                padding: const EdgeInsets.all(Dimensions.paddingSizeDefault),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Theme.of(context).primaryColor.withValues(alpha: 0.1),
                ),
                child: Icon(
                  Icons.location_on_outlined,
                  size: 36,
                  color: Theme.of(context).primaryColor,
                ),
              ),
              const SizedBox(height: Dimensions.paddingSizeDefault),
              Text(
                _titleFor(status),
                textAlign: TextAlign.center,
                style: textBold.copyWith(fontSize: Dimensions.fontSizeLarge),
              ),
              const SizedBox(height: Dimensions.paddingSizeSmall),
              Text(
                _descriptionFor(status),
                textAlign: TextAlign.center,
                style: textRegular.copyWith(
                  fontSize: Dimensions.fontSizeSmall,
                  color: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.color
                      ?.withValues(alpha: 0.75),
                ),
              ),
              const SizedBox(height: Dimensions.paddingSizeLarge),
              if (canRequestInApp) ...[
                ButtonWidget(
                  key: const Key('prompt_allow_gps_button'),
                  buttonText: 'allow_location_access'.tr,
                  icon: Icons.my_location,
                  fontSize: Dimensions.fontSizeSmall,
                  onPressed: () async {
                    Get.back();
                    final LocationController loc =
                        Get.find<LocationController>();
                    final bool granted =
                        await loc.checkPermission(requestIfDenied: true);
                    if (granted) {
                      await loc.getCurrentLocation(requestPermission: false);
                      onGpsGranted?.call();
                    } else {
                      await LocationPermissionPromptSheet.show(
                        status: loc.accessStatus,
                        onGpsGranted: onGpsGranted,
                        onManualSelected: onManualSelected,
                        onContinueWithoutLocation: onContinueWithoutLocation,
                        continueLabel: continueLabel,
                      );
                    }
                  },
                ),
                const SizedBox(height: Dimensions.paddingSizeSmall),
              ],
              ButtonWidget(
                key: const Key('prompt_manual_location_button'),
                buttonText: 'select_location_manually'.tr,
                icon: Icons.edit_location_alt_outlined,
                fontSize: Dimensions.fontSizeSmall,
                transparent: canRequestInApp,
                showBorder: canRequestInApp,
                borderWidth: 1,
                onPressed: () async {
                  Get.back();
                  final dynamic result = await Get.to(
                    () => const ManualLocationPickerScreen(navigateToDashboard: false),
                  );
                  if (result == true) {
                    onManualSelected?.call();
                  }
                },
              ),
              if (showSettingsOption) ...[
                const SizedBox(height: Dimensions.paddingSizeSmall),
                ButtonWidget(
                  key: const Key('prompt_open_settings_button'),
                  buttonText: 'open_setting'.tr,
                  fontSize: Dimensions.fontSizeSmall,
                  transparent: true,
                  showBorder: true,
                  borderWidth: 1,
                  onPressed: () async {
                    Get.back();
                    if (status == LocationAccessStatus.serviceDisabled) {
                      await SafeLocation.openLocationSettings();
                    } else {
                      await SafeLocation.openAppSettings();
                    }
                  },
                ),
              ],
              const SizedBox(height: Dimensions.paddingSizeSmall),
              TextButton(
                key: const Key('prompt_continue_without_location_button'),
                onPressed: () {
                  Get.back();
                  onContinueWithoutLocation?.call();
                },
                child: Text(
                  continueLabel ?? 'not_now'.tr,
                  style: textMedium.copyWith(
                    color: Theme.of(context).hintColor,
                    fontSize: Dimensions.fontSizeSmall,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
