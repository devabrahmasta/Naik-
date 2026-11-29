import 'dart:math' as math;

import 'package:geo_core/geo_core.dart';
import 'package:test/test.dart';

final start = DateTime(2026, 1, 1, 8, 0, 0);

GnssFix fixAt(double lat, double lon, double accuracy, int second) {
  return GnssFix(
    latitude: lat,
    longitude: lon,
    altitude: 2600,
    accuracy: accuracy,
    speed: 1,
    bearing: 0,
    satellitesUsed: 9,
    timestamp: start.add(Duration(seconds: second)),
  );
}

Waypoint wpAt(double lat, double lon) => Waypoint('Pos', lat, lon, 0, start);

/// Jarak Haversine (meter), hanya untuk membandingkan hasil di tes.
double haversine(double lat1, double lon1, double lat2, double lon2) {
  const r = 6371000.0;
  final dLat = (lat2 - lat1) * math.pi / 180;
  final dLon = (lon2 - lon1) * math.pi / 180;
  final a =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(lat1 * math.pi / 180) *
          math.cos(lat2 * math.pi / 180) *
          math.pow(math.sin(dLon / 2), 2);
  return 2 * r * math.asin(math.sqrt(a));
}

void main() {
  test('menandai waypoint dari fix yang lolos gating', () {
    final gating = FixGating();
    gating.evaluate(fixAt(-7.45, 110.43, 8, 0));

    final wp = markWaypoint(gating, 'Pos 1');
    expect(wp, isNotNull);
    expect(wp!.name, 'Pos 1');
    expect(wp.lat, -7.45);
    expect(wp.lon, 110.43);
    expect(wp.altitude, 2600);
    expect(wp.time, start);
  });

  test('belum ada fix: hasilnya null', () {
    expect(markWaypoint(FixGating(), 'Pos 1'), isNull);
  });

  test('fix terbaru ditolak: memakai fix bagus sebelumnya', () {
    final gating = FixGating();
    gating.evaluate(fixAt(-7.45, 110.43, 8, 0));
    gating.evaluate(fixAt(-7.44, 110.42, 40, 2)); // akurasi 40 m, ditolak

    final wp = markWaypoint(gating, 'Pos 1');
    expect(wp!.lat, -7.45);
    expect(wp.lon, 110.43);
  });

  test('waypoint 100 m ke utara dan 100 m ke timur', () {
    // 100 m ke utara = 100 / 111195 derajat lintang.
    final north = distanceToWaypoint(
      -7.45,
      110.43,
      wpAt(-7.45 + 100 / 111195, 110.43),
    );
    expect(north.meters, closeTo(100, 0.5));
    expect(north.bearing, closeTo(0, 0.5));

    // 100 m ke timur di lintang -7,45 = 100 / (111195 * cos 7,45) derajat bujur.
    final eastLon = 110.43 + 100 / (111195 * math.cos(7.45 * math.pi / 180));
    final east = distanceToWaypoint(-7.45, 110.43, wpAt(-7.45, eastLon));
    expect(east.meters, closeTo(100, 0.5));
    expect(east.bearing, closeTo(90, 0.5));
  });

  test('jarak 2 km hampir sama dengan Haversine', () {
    final result = distanceToWaypoint(-7.45, 110.43, wpAt(-7.437, 110.443));
    final expected = haversine(-7.45, 110.43, -7.437, 110.443);

    expect(expected, greaterThan(2000));
    expect((result.meters - expected).abs(), lessThan(1));
  });
}
