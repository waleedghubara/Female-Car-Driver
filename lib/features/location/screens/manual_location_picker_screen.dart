import 'dart:async';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:ride_sharing_user_app/common_widgets/app_bar_widget.dart';
import 'package:ride_sharing_user_app/common_widgets/button_widget.dart';
import 'package:ride_sharing_user_app/features/dashboard/screens/dashboard_screen.dart';
import 'package:ride_sharing_user_app/features/location/controllers/location_controller.dart';
import 'package:ride_sharing_user_app/features/out_of_zone/controllers/out_of_zone_controller.dart';
import 'package:ride_sharing_user_app/features/out_of_zone/domain/models/zone_list_model.dart'
    as zone_model;
import 'package:ride_sharing_user_app/helper/display_helper.dart';
import 'package:ride_sharing_user_app/map/app_map.dart';
import 'package:ride_sharing_user_app/util/app_constants.dart';
import 'package:ride_sharing_user_app/util/dimensions.dart';
import 'package:ride_sharing_user_app/util/styles.dart';

/// Allows drivers to choose their working location manually without GPS by:
/// 1. Searching a governorate, city, neighborhood, or street address,
/// 2. Selecting from available service zones returned by the backend, or
/// 3. Tapping anywhere on the interactive OpenStreetMap map.
class ManualLocationPickerScreen extends StatefulWidget {
  final bool navigateToDashboard;
  const ManualLocationPickerScreen({
    super.key,
    this.navigateToDashboard = false,
  });

  @override
  State<ManualLocationPickerScreen> createState() =>
      _ManualLocationPickerScreenState();
}

class _ManualLocationPickerScreenState
    extends State<ManualLocationPickerScreen> {
  final TextEditingController _searchController = TextEditingController();
  AppMapController? _mapController;
  Timer? _debounce;

  LatLng? _selectedPoint;
  String _selectedAddress = '';
  String? _selectedZoneId;
  List<PlaceSearchSuggestion> _suggestions = const [];
  bool _resolvingSelection = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final LocationController loc = Get.find<LocationController>();
    if (loc.manualLocation != null) {
      _selectedPoint = loc.manualLocation;
      _selectedAddress = loc.manualAddress;
      _searchController.text = loc.manualAddress;
    } else if (loc.activeCoordinates != null) {
      _selectedPoint = loc.activeCoordinates;
      _selectedAddress = loc.address;
    }

    if (Get.isRegistered<OutOfZoneController>()) {
      final OutOfZoneController outOfZone = Get.find<OutOfZoneController>();
      if (outOfZone.zoneListModel == null) {
        outOfZone.getZoneList();
      }
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    _mapController?.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    final String query = value.trim();
    if (query.length < 2) {
      setState(() => _suggestions = const []);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 400), () async {
      final List<PlaceSearchSuggestion> results =
          await Get.find<LocationController>().searchPlaces(query);
      if (mounted) {
        setState(() => _suggestions = results);
      }
    });
  }

  Future<void> _selectSuggestion(PlaceSearchSuggestion suggestion) async {
    FocusScope.of(context).unfocus();
    setState(() {
      _resolvingSelection = true;
      _suggestions = const [];
      _searchController.text = suggestion.description;
    });

    final LocationController loc = Get.find<LocationController>();
    final resolved = await loc.resolvePlaceDetails(suggestion.placeId);
    if (!mounted) return;

    if (resolved != null) {
      setState(() {
        _selectedPoint = resolved.coordinates;
        _selectedAddress = resolved.address.isNotEmpty
            ? resolved.address
            : suggestion.description;
        _selectedZoneId = null;
        _resolvingSelection = false;
      });
      _mapController?.moveCamera(CameraUpdate.newCameraPosition(
        CameraPosition(target: resolved.coordinates, zoom: 14),
      ));
    } else {
      setState(() => _resolvingSelection = false);
      showCustomSnackBar('unable_to_resolve_location'.tr);
    }
  }

  Future<void> _selectZone(zone_model.Data zone) async {
    final LatLng? center = OutOfZoneController.polygonCentroid(
      zone.zoneCoordinates?.coordinatesPoint,
    );
    if (center == null) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _selectedPoint = center;
      _selectedAddress = zone.name ?? '';
      _selectedZoneId = zone.id;
      _suggestions = const [];
      _searchController.text = zone.name ?? '';
    });
    _mapController?.moveCamera(CameraUpdate.newCameraPosition(
      CameraPosition(target: center, zoom: 11),
    ));
  }

  Future<void> _onMapTap(LatLng point) async {
    FocusScope.of(context).unfocus();
    setState(() {
      _selectedPoint = point;
      _selectedZoneId = null;
      _suggestions = const [];
      _resolvingSelection = true;
    });

    final String address =
        await Get.find<LocationController>().getAddressFromGeocode(point);
    if (!mounted) return;
    setState(() {
      _selectedAddress = address.isNotEmpty
          ? address
          : '${point.latitude.toStringAsFixed(4)}, ${point.longitude.toStringAsFixed(4)}';
      _searchController.text = _selectedAddress;
      _resolvingSelection = false;
    });
  }

  Future<void> _confirmSelection() async {
    if (_selectedPoint == null) {
      showCustomSnackBar('please_select_location_first'.tr);
      return;
    }

    setState(() => _saving = true);
    final LocationController loc = Get.find<LocationController>();
    await loc.setManualLocation(
      _selectedPoint!,
      address: _selectedAddress,
      knownZoneId: _selectedZoneId,
    );
    if (!mounted) return;
    setState(() => _saving = false);

    showCustomSnackBar('manual_location_saved'.tr, isError: false);
    if (widget.navigateToDashboard) {
      Get.offAll(() => const DashboardScreen());
    } else {
      Get.back(result: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final LocationController locationController = Get.find<LocationController>();
    final LatLng initialCenter =
        _selectedPoint ?? locationController.initialPosition;

    return SafeArea(
      top: false,
      child: Scaffold(
        appBar: AppBarWidget(
          title: 'select_location_manually'.tr,
          showBackButton: true,
          regularAppbar: true,
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Dimensions.paddingSizeDefault,
                Dimensions.paddingSizeSmall,
                Dimensions.paddingSizeDefault,
                Dimensions.paddingSizeExtraSmall,
              ),
              child: TextField(
                key: const Key('manual_location_search_field'),
                controller: _searchController,
                onChanged: _onSearchChanged,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'search_city_or_address_hint'.tr,
                  prefixIcon: Icon(
                    Icons.search,
                    color: Theme.of(context).primaryColor,
                  ),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 18),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _suggestions = const []);
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: Theme.of(context).cardColor,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: Dimensions.paddingSizeDefault,
                    vertical: Dimensions.paddingSizeSmall,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(Dimensions.radiusLarge),
                    borderSide: BorderSide(
                      color: Theme.of(context).hintColor.withValues(alpha: 0.3),
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(Dimensions.radiusLarge),
                    borderSide: BorderSide(
                      color: Theme.of(context).hintColor.withValues(alpha: 0.3),
                    ),
                  ),
                ),
              ),
            ),

            if (_suggestions.isNotEmpty)
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 200),
                child: Container(
                  margin: const EdgeInsets.symmetric(
                    horizontal: Dimensions.paddingSizeDefault,
                  ),
                  decoration: BoxDecoration(
                    color: Theme.of(context).cardColor,
                    borderRadius:
                        BorderRadius.circular(Dimensions.radiusDefault),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.08),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _suggestions.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final PlaceSearchSuggestion item = _suggestions[index];
                      return ListTile(
                        dense: true,
                        leading: Icon(
                          Icons.location_on_outlined,
                          color: Theme.of(context).primaryColor,
                        ),
                        title: Text(
                          item.mainText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textMedium.copyWith(
                            fontSize: Dimensions.fontSizeSmall,
                          ),
                        ),
                        subtitle: item.secondaryText.isNotEmpty
                            ? Text(
                                item.secondaryText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textRegular.copyWith(
                                  fontSize: Dimensions.fontSizeExtraSmall,
                                  color: Theme.of(context).hintColor,
                                ),
                              )
                            : null,
                        onTap: () => _selectSuggestion(item),
                      );
                    },
                  ),
                ),
              ),

            if (Get.isRegistered<OutOfZoneController>())
              GetBuilder<OutOfZoneController>(
                builder: (outOfZoneController) {
                  final List<zone_model.Data> zones =
                      outOfZoneController.zoneListModel?.data ?? const [];
                  if (zones.isEmpty) return const SizedBox.shrink();
                  return SizedBox(
                    height: 44,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(
                        horizontal: Dimensions.paddingSizeDefault,
                        vertical: 4,
                      ),
                      itemCount: zones.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        final zone = zones[index];
                        final bool isSelected = _selectedZoneId == zone.id;
                        return ChoiceChip(
                          label: Text(
                            zone.name ?? '',
                            style: textRegular.copyWith(
                              fontSize: Dimensions.fontSizeExtraSmall,
                              color: isSelected
                                  ? Colors.white
                                  : Theme.of(context)
                                      .textTheme
                                      .bodyMedium
                                      ?.color,
                            ),
                          ),
                          selected: isSelected,
                          selectedColor: Theme.of(context).primaryColor,
                          onSelected: (_) => _selectZone(zone),
                        );
                      },
                    ),
                  );
                },
              ),

            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Dimensions.paddingSizeDefault,
                vertical: Dimensions.paddingSizeExtraSmall,
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.touch_app_outlined,
                    size: 16,
                    color: Theme.of(context).hintColor,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'tap_map_or_search_to_pick_location'.tr,
                      style: textRegular.copyWith(
                        fontSize: Dimensions.fontSizeExtraSmall,
                        color: Theme.of(context).hintColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            Expanded(
              child: Stack(
                children: [
                  AppMap(
                    initialCameraPosition: CameraPosition(
                      target: initialCenter,
                      zoom: _selectedPoint != null ? 13 : 11,
                    ),
                    minMaxZoomPreference:
                        const MinMaxZoomPreference(3, AppConstants.mapZoom),
                    markers: _selectedPoint == null
                        ? const {}
                        : {
                            Marker(
                              markerId: const MarkerId('manual_selected_pin'),
                              position: _selectedPoint!,
                            ),
                          },
                    onMapCreated: (AppMapController controller) {
                      _mapController = controller;
                    },
                    onTap: _onMapTap,
                  ),
                  if (_resolvingSelection)
                    Positioned(
                      top: 12,
                      left: 16,
                      right: 16,
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: Theme.of(context).cardColor,
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.12),
                                blurRadius: 6,
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'resolving_location'.tr,
                                style: textRegular.copyWith(
                                  fontSize: Dimensions.fontSizeExtraSmall,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),

            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(Dimensions.paddingSizeDefault),
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 10,
                    offset: const Offset(0, -2),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_selectedPoint != null) ...[
                    Row(
                      children: [
                        Icon(
                          Icons.location_on,
                          size: 18,
                          color: Theme.of(context).primaryColor,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _selectedAddress.isNotEmpty
                                ? _selectedAddress
                                : '${_selectedPoint!.latitude.toStringAsFixed(4)}, ${_selectedPoint!.longitude.toStringAsFixed(4)}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: textMedium.copyWith(
                              fontSize: Dimensions.fontSizeSmall,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: Dimensions.paddingSizeSmall),
                  ],
                  ButtonWidget(
                    key: const Key('confirm_manual_location_button'),
                    buttonText: _saving
                        ? 'saving'.tr
                        : 'confirm_location'.tr,
                    onPressed: _saving ? null : _confirmSelection,
                    radius: Dimensions.radiusDefault,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
