import 'dart:math' as math;

import '../geo_point.dart';
import '../models/gnss_fix.dart';
import '../models/local_point.dart';
import '../projection/local_plane.dart';

/// Garis jalur buatan dari [start] ke [end] yang sedikit berkelok.
/// Hanya untuk mode simulasi, bukan jalur pendakian asli.
List<GeoPoint> syntheticTrail(GeoPoint start, GeoPoint end, {int points = 12}) {
  final plane = LocalPlane(originLat: start.lat, originLon: start.lon);
  final target = plane.project(end.lat, end.lon);
  final length = math.sqrt(target.x * target.x + target.y * target.y);
  // Arah tegak lurus terhadap garis lurus start-end, untuk kelokan.
  final nx = length == 0 ? 0.0 : -target.y / length;
  final ny = length == 0 ? 0.0 : target.x / length;

  return [
    for (var i = 0; i <= points; i++)
      () {
        final t = i / points;
        final bend = math.sin(t * math.pi * 3) * length * 0.04;
        final (lat, lon) = plane.unproject(
          LocalPoint(target.x * t + nx * bend, target.y * t + ny * bend),
        );
        return GeoPoint(lat, lon);
      }(),
  ];
}

/// Fix GNSS buatan: berjalan menyusuri [route] sejauh [alongFixes] langkah,
/// lalu menyimpang tegak lurus dari jalur sejauh [offFixes] langkah.
/// Dipakai untuk mencoba banner keluar jalur tanpa keluar rumah.
List<GnssFix> simulatedWalk(
  List<GeoPoint> route, {
  required DateTime start,
  int alongFixes = 40,
  int offFixes = 25,
  double stepMeters = 8,
  double offStepMeters = 4,
  Duration interval = const Duration(seconds: 2),
}) {
  final plane = LocalPlane(
    originLat: route.first.lat,
    originLon: route.first.lon,
  );
  final pts = [for (final p in route) plane.project(p.lat, p.lon)];

  final fixes = <GnssFix>[];
  var segment = 0;
  var along = 0.0; // jarak dari awal segmen sekarang
  var pos = pts.first;
  var dirX = 0.0, dirY = 1.0;

  GnssFix fixAt(LocalPoint p, int i) {
    final (lat, lon) = plane.unproject(p);
    return GnssFix(
      latitude: lat,
      longitude: lon,
      altitude: 1800 + i * 1.5,
      accuracy: 6 + (i % 3).toDouble(),
      speed: stepMeters / interval.inSeconds,
      bearing: 0,
      satellitesUsed: 10,
      satellitesVisible: 14,
      timestamp: start.add(interval * i),
    );
  }

  for (var i = 0; i < alongFixes && segment < pts.length - 1; i++) {
    fixes.add(fixAt(pos, i));
    var left = stepMeters;
    while (left > 0 && segment < pts.length - 1) {
      final a = pts[segment], b = pts[segment + 1];
      final segLen = LocalPlane.distance(a, b);
      if (segLen == 0) {
        segment++;
        continue;
      }
      dirX = (b.x - a.x) / segLen;
      dirY = (b.y - a.y) / segLen;
      final room = segLen - along;
      final move = math.min(left, room);
      along += move;
      left -= move;
      if (along >= segLen) {
        segment++;
        along = 0;
      }
    }
    final a = pts[math.min(segment, pts.length - 1)];
    pos = LocalPoint(a.x + dirX * along, a.y + dirY * along);
  }

  // Menyimpang ke kanan arah jalan, tegak lurus jalur.
  for (var j = 1; j <= offFixes; j++) {
    final p = LocalPoint(
      pos.x + dirY * offStepMeters * j,
      pos.y - dirX * offStepMeters * j,
    );
    fixes.add(fixAt(p, fixes.length));
  }
  return fixes;
}
