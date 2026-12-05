import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:ride_sharing_user_app/helper/safe_location.dart';
import 'package:ride_sharing_user_app/map/app_map.dart';

/// Google Maps widget that draws the driving route between [from] and [to]
/// and shows its distance.
class OsmRouteMap extends StatefulWidget {
  final LatLng from;
  final LatLng to;
  final String? fromLabel;
  final String? toLabel;
  final Color routeColor;
  final double height;
  final String routingBaseUrl;

  const OsmRouteMap({
    super.key,
    required this.from,
    required this.to,
    this.fromLabel,
    this.toLabel,
    this.routeColor = const Color(0xFF8B1038),
    this.height = 260,
    this.routingBaseUrl = 'https://router.project-osrm.org',
  });

  @override
  State<OsmRouteMap> createState() => _OsmRouteMapState();
}

class _OsmRouteMapState extends State<OsmRouteMap> {
  List<LatLng> _route = const [];
  double? _distanceMeters;
  bool _loading = true;
  bool _approximate = false;
  bool _routeFound = false;
  AppMapController? _mapController;
  LatLng? _me;
  bool _locating = false;

  @override
  void initState() {
    super.initState();
    _loadRoute();
  }

  @override
  void didUpdateWidget(covariant OsmRouteMap old) {
    super.didUpdateWidget(old);
    if (old.from != widget.from || old.to != widget.to) {
      _loadRoute();
    }
  }

  Future<void> _loadRoute() async {
    setState(() => _loading = true);
    final from = widget.from, to = widget.to;
    List<LatLng> points = const [];
    double distance = Geolocator.distanceBetween(
        from.latitude, from.longitude, to.latitude, to.longitude);
    bool approximate = true;
    try {
      final uri = Uri.parse(
        '${widget.routingBaseUrl}/route/v1/driving/'
        '${from.longitude},${from.latitude};${to.longitude},${to.latitude}'
        '?overview=full&geometries=geojson',
      );
      final response = await http.get(uri).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final body = jsonDecode(response.body) as Map<String, dynamic>;
        final routes = body['routes'] as List?;
        if (body['code'] == 'Ok' && routes != null && routes.isNotEmpty) {
          final coords = (routes.first['geometry']['coordinates'] as List)
              .map((c) => LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()))
              .toList();
          if (coords.length >= 2) {
            points = coords;
            distance = (routes.first['distance'] as num).toDouble();
            approximate = false;
          }
        }
      }
    } catch (_) {
      // keep the fallback distance
    }
    if (!mounted) return;
    setState(() {
      _route = points;
      _routeFound = !approximate;
      _distanceMeters = distance;
      _approximate = approximate;
      _loading = false;
    });
    _fitToRoute();
  }

  LatLngBounds _boundsForPoints(List<LatLng> pts) {
    double minLat = pts.first.latitude;
    double maxLat = pts.first.latitude;
    double minLng = pts.first.longitude;
    double maxLng = pts.first.longitude;
    for (final p in pts) {
      minLat = math.min(minLat, p.latitude);
      maxLat = math.max(maxLat, p.latitude);
      minLng = math.min(minLng, p.longitude);
      maxLng = math.max(maxLng, p.longitude);
    }
    if ((maxLat - minLat).abs() < 0.0005) {
      minLat -= 0.001;
      maxLat += 0.001;
    }
    if ((maxLng - minLng).abs() < 0.0005) {
      minLng -= 0.001;
      maxLng += 0.001;
    }
    return LatLngBounds(
      southwest: LatLng(minLat, minLng),
      northeast: LatLng(maxLat, maxLng),
    );
  }

  void _fitToRoute() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _mapController == null) return;
      final pts = _route.isEmpty ? [widget.from, widget.to] : _route;
      _mapController!.animateCamera(
        CameraUpdate.newLatLngBounds(_boundsForPoints(pts), 44),
      );
    });
  }

  Future<void> _goToMyLocation() async {
    if (_locating) return;
    setState(() => _locating = true);
    try {
      final LocationAccessStatus status = await SafeLocation.requestPermission();
      if (status != LocationAccessStatus.granted) {
        if (mounted) {
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            SnackBar(content: Text('location_not_available'.tr)),
          );
        }
        return;
      }
      final Position? p = await SafeLocation.currentPosition(
        accuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 8),
      );
      if (p != null && mounted) {
        final me = LatLng(p.latitude, p.longitude);
        setState(() => _me = me);
        _mapController?.animateCamera(CameraUpdate.newLatLngZoom(me, 16));
      } else if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text('location_not_available'.tr)),
        );
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  String _distanceText() {
    final m = _distanceMeters ?? 0;
    final text =
        m >= 1000 ? '${(m / 1000).toStringAsFixed(2)} Km' : '${m.round()} m';
    return _approximate ? '≈ $text' : text;
  }

  @override
  Widget build(BuildContext context) {
    final center = LatLng(
      (widget.from.latitude + widget.to.latitude) / 2,
      (widget.from.longitude + widget.to.longitude) / 2,
    );

    final markers = <Marker>{
      Marker(
        markerId: const MarkerId('route_from'),
        position: widget.from,
        infoWindow: InfoWindow(title: widget.fromLabel),
      ),
      Marker(
        markerId: const MarkerId('route_to'),
        position: widget.to,
        infoWindow: InfoWindow(title: widget.toLabel),
      ),
      if (_me != null)
        Marker(
          markerId: const MarkerId('route_me'),
          position: _me!,
        ),
    };

    final polylines = <Polyline>{
      if (_routeFound)
        Polyline(
          polylineId: const PolylineId('route_line'),
          points: _route,
          width: 5,
          color: widget.routeColor,
        ),
    };

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        height: widget.height,
        child: Stack(children: [
          AppMap(
            initialCameraPosition: CameraPosition(target: center, zoom: 13),
            markers: markers,
            polylines: polylines,
            rotateGesturesEnabled: false,
            zoomControlsEnabled: false,
            myLocationButtonEnabled: false,
            onMapCreated: (controller) {
              _mapController = controller;
              _fitToRoute();
            },
          ),
          if (_loading)
            Positioned.fill(
              child: Container(
                color: Colors.white.withValues(alpha: 0.55),
                alignment: Alignment.center,
                child: const CircularProgressIndicator(),
              ),
            ),
          PositionedDirectional(
            bottom: 10,
            end: 10,
            child: Material(
              color: Colors.white,
              shape: const CircleBorder(),
              elevation: 3,
              child: InkWell(
                key: const Key('osm_my_location_button'),
                customBorder: const CircleBorder(),
                onTap: _goToMyLocation,
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: _locating
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : Icon(Icons.my_location,
                          size: 22, color: widget.routeColor),
                ),
              ),
            ),
          ),
          PositionedDirectional(
            top: 8,
            start: 8,
            end: 8,
            child: Row(children: [
              Flexible(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: const [
                      BoxShadow(color: Colors.black26, blurRadius: 4)
                    ],
                  ),
                  child: _loading
                      ? const SizedBox(width: 16, height: 16)
                      : Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            _distanceText(),
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: Colors.black87),
                          ),
                        ),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}
