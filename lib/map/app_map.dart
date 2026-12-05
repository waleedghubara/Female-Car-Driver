// Google Maps based map layer for the whole app.
//
// Wraps `google_maps_flutter` behind `AppMap` and `AppMapController` while
// re-exporting the standard Google Maps data types (`LatLng`, `LatLngBounds`,
// `CameraPosition`, `CameraUpdate`, `Marker`, `Polyline`, `Polygon`, etc.).
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gm;

export 'package:google_maps_flutter/google_maps_flutter.dart'
    show
        BitmapDescriptor,
        CameraPosition,
        CameraUpdate,
        InfoWindow,
        LatLng,
        LatLngBounds,
        Marker,
        MarkerId,
        MinMaxZoomPreference,
        PatternItem,
        Polygon,
        PolygonId,
        Polyline,
        PolylineId;

// ---------------------------------------------------------------------------
// Controller
// ---------------------------------------------------------------------------

class AppMapController {
  gm.GoogleMapController? _inner;
  bool _disposed = false;

  void _attach(gm.GoogleMapController controller) {
    _inner = controller;
    _disposed = false;
  }

  bool get isReady => !_disposed && _inner != null;

  /// PNG screenshot of the map as currently drawn (used e.g. to attach a trip
  /// proof image). Returns null when the map is not ready.
  Future<Uint8List?> takeSnapshot({double pixelRatio = 1.5}) async {
    if (!isReady) return null;
    try {
      return await _inner!.takeSnapshot();
    } catch (_) {
      return null;
    }
  }

  Future<void> animateCamera(gm.CameraUpdate update) async {
    if (!isReady) return;
    try {
      await _inner!.animateCamera(update);
    } catch (_) {
      // map not laid out yet / disposed: ignore
    }
  }

  Future<void> moveCamera(gm.CameraUpdate update) async {
    if (!isReady) return;
    try {
      await _inner!.moveCamera(update);
    } catch (_) {
      // map not laid out yet / disposed: ignore
    }
  }

  Future<gm.LatLngBounds> getVisibleRegion() async {
    if (!isReady) {
      return gm.LatLngBounds(
        southwest: const gm.LatLng(0, 0),
        northeast: const gm.LatLng(0, 0),
      );
    }
    return _inner!.getVisibleRegion();
  }

  Future<double> getZoomLevel() async {
    if (!isReady) return 14.0;
    return _inner!.getZoomLevel();
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    try {
      _inner?.dispose();
    } catch (_) {
      // ignore if already disposed by platform view
    }
    _inner = null;
  }
}

// ---------------------------------------------------------------------------
// Widget
// ---------------------------------------------------------------------------

class AppMap extends StatefulWidget {
  final gm.CameraPosition initialCameraPosition;
  final Set<gm.Marker> markers;
  final Set<gm.Polyline> polylines;
  final Set<gm.Polygon> polygons;
  final void Function(AppMapController controller)? onMapCreated;
  final void Function(gm.CameraPosition position)? onCameraMove;
  final VoidCallback? onCameraMoveStarted;
  final VoidCallback? onCameraIdle;
  final void Function(gm.LatLng position)? onTap;
  final gm.MinMaxZoomPreference minMaxZoomPreference;
  final bool scrollGesturesEnabled;
  final bool zoomGesturesEnabled;

  final String? style;
  final Set<Factory<OneSequenceGestureRecognizer>>? gestureRecognizers;
  final bool? myLocationEnabled;
  final bool? myLocationButtonEnabled;
  final bool? zoomControlsEnabled;
  final bool? compassEnabled;
  final bool? mapToolbarEnabled;
  final bool? indoorViewEnabled;
  final bool? tiltGesturesEnabled;
  final bool? rotateGesturesEnabled;
  final bool? buildingsEnabled;
  final bool? trafficEnabled;

  const AppMap({
    super.key,
    required this.initialCameraPosition,
    this.markers = const {},
    this.polylines = const {},
    this.polygons = const {},
    this.onMapCreated,
    this.onCameraMove,
    this.onCameraMoveStarted,
    this.onCameraIdle,
    this.onTap,
    this.minMaxZoomPreference = const gm.MinMaxZoomPreference(0, 20),
    this.scrollGesturesEnabled = true,
    this.zoomGesturesEnabled = true,
    this.style,
    this.gestureRecognizers,
    this.myLocationEnabled,
    this.myLocationButtonEnabled,
    this.zoomControlsEnabled,
    this.compassEnabled,
    this.mapToolbarEnabled,
    this.indoorViewEnabled,
    this.tiltGesturesEnabled,
    this.rotateGesturesEnabled,
    this.buildingsEnabled,
    this.trafficEnabled,
  });

  @override
  State<AppMap> createState() => _AppMapState();
}

class _AppMapState extends State<AppMap> {
  final AppMapController _controller = AppMapController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String? _resolvedStyle() {
    final s = widget.style?.trim();
    if (s == null || s.isEmpty || s == '[]') return null;
    return s;
  }

  @override
  Widget build(BuildContext context) {
    return gm.GoogleMap(
      initialCameraPosition: widget.initialCameraPosition,
      markers: widget.markers,
      polylines: widget.polylines,
      polygons: widget.polygons,
      style: _resolvedStyle(),
      minMaxZoomPreference: widget.minMaxZoomPreference,
      scrollGesturesEnabled: widget.scrollGesturesEnabled,
      zoomGesturesEnabled: widget.zoomGesturesEnabled,
      tiltGesturesEnabled: widget.tiltGesturesEnabled ?? true,
      rotateGesturesEnabled: widget.rotateGesturesEnabled ?? true,
      myLocationEnabled: widget.myLocationEnabled ?? false,
      myLocationButtonEnabled: widget.myLocationButtonEnabled ?? false,
      zoomControlsEnabled: widget.zoomControlsEnabled ?? false,
      compassEnabled: widget.compassEnabled ?? false,
      mapToolbarEnabled: widget.mapToolbarEnabled ?? false,
      indoorViewEnabled: widget.indoorViewEnabled ?? false,
      buildingsEnabled: widget.buildingsEnabled ?? true,
      trafficEnabled: widget.trafficEnabled ?? false,
      gestureRecognizers:
          widget.gestureRecognizers ?? const <Factory<OneSequenceGestureRecognizer>>{},
      onMapCreated: (gm.GoogleMapController nativeController) {
        _controller._attach(nativeController);
        widget.onMapCreated?.call(_controller);
      },
      onCameraMove: widget.onCameraMove,
      onCameraMoveStarted: widget.onCameraMoveStarted,
      onCameraIdle: widget.onCameraIdle,
      onTap: widget.onTap,
    );
  }
}
