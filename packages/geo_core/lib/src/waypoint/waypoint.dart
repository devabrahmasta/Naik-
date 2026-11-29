import 'dart:math' as math;

import '../gating/fix_gating.dart';
import '../projection/local_plane.dart';

/// Titik penting yang ditandai pendaki (US-07).
class Waypoint {
  final String name;
  final double lat;
  final double lon;
  final double altitude;
  final DateTime time;

  const Waypoint(this.name, this.lat, this.lon, this.altitude, this.time);
}

/// Menandai waypoint dari fix terakhir yang lolos gating.
/// Mengembalikan null bila belum ada fix yang lolos (UI menampilkan pesan).
Waypoint? markWaypoint(FixGating gating, String name) {
  final fix = gating.lastAcceptedFix;
  if (fix == null) return null;
  return Waypoint(
    name,
    fix.latitude,
    fix.longitude,
    fix.altitude,
    fix.timestamp,
  );
}

/// Jarak dan arah dari posisi sekarang ke sebuah waypoint.
class WaypointDistance {
  final double meters;
  final double bearing; // Derajat 0-360, 0 = utara, 90 = timur

  const WaypointDistance(this.meters, this.bearing);
}

WaypointDistance distanceToWaypoint(double lat, double lon, Waypoint wp) {
  // Titik acuan L2 = posisi sekarang, jadi waypoint langsung jadi x (timur), y (utara).
  final plane = LocalPlane(originLat: lat, originLon: lon);
  final p = plane.project(wp.lat, wp.lon);

  final meters = math.sqrt(p.x * p.x + p.y * p.y);
  final bearing = (math.atan2(p.x, p.y) * 180.0 / math.pi + 360.0) % 360.0;
  return WaypointDistance(meters, bearing);
}
