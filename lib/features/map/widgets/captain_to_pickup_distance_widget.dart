import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:get/get.dart';
import 'package:ride_sharing_user_app/features/location/controllers/location_controller.dart';
import 'package:ride_sharing_user_app/features/ride/domain/models/trip_details_model.dart';
import 'package:ride_sharing_user_app/helper/date_converter.dart';
import 'package:ride_sharing_user_app/helper/display_helper.dart';
import 'package:ride_sharing_user_app/helper/safe_location.dart';
import 'package:ride_sharing_user_app/map/app_map.dart';
import 'package:ride_sharing_user_app/features/map/widgets/ride_route_preview_card.dart';
import 'package:ride_sharing_user_app/helper/pickup_distance_helper.dart';
import 'package:ride_sharing_user_app/util/dimensions.dart';
import 'package:ride_sharing_user_app/util/styles.dart';

/// Shows the distance between the captain's current location (or manually
/// selected working location when GPS is off) and the customer's pickup
/// location, with an "eye" button that opens both locations on the map.
class CaptainToPickupDistanceWidget extends StatefulWidget {
  final TripDetail rideRequest;
  const CaptainToPickupDistanceWidget({super.key, required this.rideRequest});

  @override
  State<CaptainToPickupDistanceWidget> createState() => _CaptainToPickupDistanceWidgetState();
}

class _CaptainToPickupDistanceWidgetState extends State<CaptainToPickupDistanceWidget> {
  LatLng? _captain;

  @override
  void initState() {
    super.initState();
    _loadCaptainLocation();
  }

  Future<void> _loadCaptainLocation() async {
    try {
      // First check if a manual or cached active location already exists.
      if (Get.isRegistered<LocationController>()) {
        final active = Get.find<LocationController>().activeCoordinates;
        if (mounted && active != null) {
          setState(() => _captain = LatLng(active.latitude, active.longitude));
        }
      }

      // Silently read live GPS ONLY if permission is granted & service enabled.
      final Position? position = await SafeLocation.currentPosition(
        accuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 6),
      );
      if (mounted && position != null) {
        setState(() => _captain = LatLng(position.latitude, position.longitude));
      }
    } catch (_) {
      // Keep whatever we have (manual / last known) or fall back to estimated distance.
    }
  }

  @override
  Widget build(BuildContext context) {
    final pickup = PickupDistanceHelper.parseGeoJson(widget.rideRequest.pickupCoordinates?.coordinates);
    final captain = _captain;
    final hasBoth = pickup != null && captain != null;

    String distanceText;
    if (hasBoth) {
      distanceText = PickupDistanceHelper.format(
        PickupDistanceHelper.distanceKm(captain.latitude, captain.longitude, pickup.lat, pickup.lng),
      );
    } else {
      distanceText = '${widget.rideRequest.estimatedDistance?.toStringAsFixed(2) ?? '--'} Km';
    }

    return Row(mainAxisSize: MainAxisSize.min, children: [
      Text('${'distance'.tr}: ${DateConverter.ltrIsolate(distanceText)}', style: textRegular.copyWith(
        color: Theme.of(context).textTheme.bodyMedium?.color?.withValues(alpha: 0.7),
        fontSize: Dimensions.fontSizeSmall,
      )),
      const SizedBox(width: Dimensions.paddingSizeSmall),

      InkWell(
        key: const Key('captain_pickup_eye_button'),
        borderRadius: BorderRadius.circular(20),
        onTap: () async {
          if (!hasBoth) {
            showCustomSnackBar('location_not_available'.tr);
            return;
          }
          final dest = PickupDistanceHelper.parseGeoJson(widget.rideRequest.destinationCoordinates?.coordinates);
          await RideRoutePreviewCard.show(
            context,
            captain: LatLng(captain.latitude, captain.longitude),
            pickup: LatLng(pickup.lat, pickup.lng),
            destination: dest == null ? null : LatLng(dest.lat, dest.lng),
            pickupAddress: widget.rideRequest.pickupAddress,
            destinationAddress: widget.rideRequest.destinationAddress,
          );
        },
        child: Tooltip(
          message: 'view_both_locations'.tr,
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Icon(Icons.remove_red_eye_outlined, size: 22, color: Theme.of(context).primaryColor),
          ),
        ),
      ),
    ]);
  }
}
