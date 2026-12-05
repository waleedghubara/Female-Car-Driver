import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gm;
import 'package:ride_sharing_user_app/map/app_map.dart';

void main() {
  group('Google Maps types', () {
    test('markers preserve markerId and position', () {
      const a = Marker(markerId: MarkerId('x'), position: LatLng(1, 2));
      const b = Marker(markerId: MarkerId('x'), position: LatLng(3, 4));
      expect(a.markerId, b.markerId);
      expect(a.position, const LatLng(1, 2));
    });

    test('bounds contain / exclude points', () {
      final bounds = LatLngBounds(
        southwest: const LatLng(0, 0),
        northeast: const LatLng(10, 10),
      );
      expect(bounds.contains(const LatLng(5, 5)), isTrue);
      expect(bounds.contains(const LatLng(11, 5)), isFalse);
    });
  });

  testWidgets('AppMap renders GoogleMap with markers, polylines, polygons, and style', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: SizedBox(
        width: 400,
        height: 600,
        child: AppMap(
          initialCameraPosition: const CameraPosition(target: LatLng(30.04, 31.23), zoom: 12),
          style: '[{"featureType":"poi","stylers":[{"visibility":"off"}]}]',
          markers: {const Marker(markerId: MarkerId('a'), position: LatLng(30.04, 31.23))},
          polygons: {
            const Polygon(
              polygonId: PolygonId('z'),
              points: [LatLng(30.0, 31.2), LatLng(30.1, 31.2), LatLng(30.1, 31.3)],
              fillColor: Color(0x2200FF00),
              strokeColor: Colors.green,
            )
          },
          polylines: {
            Polyline(
              polylineId: const PolylineId('d'),
              points: const [LatLng(30.0, 31.2), LatLng(30.1, 31.3)],
              color: Colors.green,
              width: 2,
              patterns: [PatternItem.dash(10), PatternItem.gap(8)],
            )
          },
        ),
      ),
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);

    final googleMap = tester.widget<gm.GoogleMap>(find.byType(gm.GoogleMap));
    expect(googleMap.markers, hasLength(1));
    expect(googleMap.polylines, hasLength(1));
    expect(googleMap.polygons, hasLength(1));
    expect(googleMap.style, contains('poi'));
  });

  test('AppMapController safely handles calls before map attaches', () async {
    final ctl = AppMapController();
    expect(ctl.isReady, isFalse);
    await ctl.moveCamera(CameraUpdate.newLatLng(const LatLng(30.04, 31.23)));
    await ctl.animateCamera(CameraUpdate.newLatLng(const LatLng(30.04, 31.23)));
    expect(await ctl.takeSnapshot(), isNull);
    expect(await ctl.getZoomLevel(), 14.0);
  });
}
