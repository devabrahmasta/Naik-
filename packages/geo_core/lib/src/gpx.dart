import 'dart:math' as math;

import 'package:xml/xml.dart';

import 'geo_point.dart';

/// Penanda titik penting dari tag `<wpt>` di berkas GPX (mis. Pos 1, Puncak).
class GpxCheckpoint {
  final String name;
  final GeoPoint point;

  const GpxCheckpoint({required this.name, required this.point});
}

/// A reference route. Segments are kept apart: joining them would draw a
/// false line across the gap and L3 would treat the gap as "on route".
class Route {
  final String? name;
  final List<List<GeoPoint>> segments;
  final List<GpxCheckpoint> waypoints;

  const Route(this.name, this.segments, {this.waypoints = const []});
}

/// Ringkasan route GPX yang aman dipakai untuk katalog lokal.
class RouteSummary {
  final int pointCount;
  final int segmentCount;
  final double distanceMeters;
  final double? minElevation;
  final double? maxElevation;
  final DateTime? startTime;
  final DateTime? endTime;

  const RouteSummary({
    required this.pointCount,
    required this.segmentCount,
    required this.distanceMeters,
    this.minElevation,
    this.maxElevation,
    this.startTime,
    this.endTime,
  });
}

/// Builds a route summary without throwing for routes without time/elevation.
RouteSummary buildRouteSummary(Route route) {
  var pointCount = 0;
  var distanceMeters = 0.0;
  double? minElevation;
  double? maxElevation;
  DateTime? startTime;
  DateTime? endTime;

  for (final segment in route.segments) {
    pointCount += segment.length;
    for (var i = 0; i < segment.length; i++) {
      final point = segment[i];

      if (point.ele != null) {
        minElevation = minElevation == null
            ? point.ele
            : math.min(minElevation, point.ele!);
        maxElevation = maxElevation == null
            ? point.ele
            : math.max(maxElevation, point.ele!);
      }

      if (point.time != null) {
        if (startTime == null || point.time!.isBefore(startTime)) {
          startTime = point.time;
        }
        if (endTime == null || point.time!.isAfter(endTime)) {
          endTime = point.time;
        }
      }

      if (i > 0) {
        distanceMeters += _haversineMeters(
          segment[i - 1].lat,
          segment[i - 1].lon,
          point.lat,
          point.lon,
        );
      }
    }
  }

  return RouteSummary(
    pointCount: pointCount,
    segmentCount: route.segments.length,
    distanceMeters: distanceMeters,
    minElevation: minElevation,
    maxElevation: maxElevation,
    startTime: startTime,
    endTime: endTime,
  );
}

double _haversineMeters(double lat1, double lon1, double lat2, double lon2) {
  const earthRadiusMeters = 6371000.0;
  final phi1 = lat1 * math.pi / 180;
  final phi2 = lat2 * math.pi / 180;
  final deltaPhi = (lat2 - lat1) * math.pi / 180;
  final deltaLambda = (lon2 - lon1) * math.pi / 180;
  final haversine =
      math.sin(deltaPhi / 2) * math.sin(deltaPhi / 2) +
      math.cos(phi1) *
          math.cos(phi2) *
          math.sin(deltaLambda / 2) *
          math.sin(deltaLambda / 2);
  final distance =
      2 *
      earthRadiusMeters *
      math.atan2(math.sqrt(haversine), math.sqrt(1 - haversine));
  return distance;
}

sealed class GpxResult {
  const GpxResult();
}

final class GpxOk extends GpxResult {
  final Route route;
  const GpxOk(this.route);
}

/// [message] is Indonesian and ready to show to the user.
final class GpxError extends GpxResult {
  final String message;
  const GpxError(this.message);

  @override
  String toString() => 'GpxError($message)';
}

/// Parses GPX 1.0/1.1 text. Never throws: bad input returns [GpxError].
/// Reads `trk/trkseg/trkpt`; falls back to `rte/rtept` when there is no track.
GpxResult parseGpx(String text) {
  if (text.trim().isEmpty) return const GpxError('Berkas GPX kosong.');

  final XmlDocument doc;
  try {
    doc = XmlDocument.parse(text);
  } on XmlException {
    return const GpxError('Berkas GPX rusak atau tidak lengkap.');
  }

  final root = doc.childElements.firstOrNull;
  if (root == null || root.localName != 'gpx') {
    return const GpxError('Berkas ini bukan GPX.');
  }

  var owner = root.findAllElements('trk', namespaceUri: '*').firstOrNull;
  var raw = [
    for (final seg in root.findAllElements('trkseg', namespaceUri: '*'))
      seg.findElements('trkpt', namespaceUri: '*').toList(),
  ];
  if (raw.every((s) => s.isEmpty)) {
    owner = root.findAllElements('rte', namespaceUri: '*').firstOrNull;
    raw = [
      for (final rte in root.findAllElements('rte', namespaceUri: '*'))
        rte.findElements('rtept', namespaceUri: '*').toList(),
    ];
  }
  if (raw.every((s) => s.isEmpty)) {
    return const GpxError('Berkas GPX tidak berisi titik jalur.');
  }

  final segments = <List<GeoPoint>>[];
  var n = 0;
  for (final seg in raw) {
    final points = <GeoPoint>[];
    for (final el in seg) {
      n++;
      final lat = double.tryParse(el.getAttribute('lat') ?? '');
      final lon = double.tryParse(el.getAttribute('lon') ?? '');
      // One bad point rejects the file: a route with silent holes is worse
      // for off-route alarms than a clear error.
      if (lat == null ||
          lon == null ||
          !lat.isFinite ||
          !lon.isFinite ||
          lat.abs() > 90 ||
          lon.abs() > 180) {
        return GpxError('Koordinat titik ke-$n tidak valid.');
      }
      final ele = double.tryParse(
        el.getElement('ele', namespaceUri: '*')?.innerText.trim() ?? '',
      );
      final timeText = el
          .getElement('time', namespaceUri: '*')
          ?.innerText
          .trim();
      final time = timeText == null || timeText.isEmpty
          ? null
          : DateTime.tryParse(timeText)?.toUtc();
      points.add(
        GeoPoint(lat, lon, ele != null && ele.isFinite ? ele : null, time),
      );
    }
    // A segment with < 2 points cannot form a line, so it adds nothing to L3.
    if (points.length >= 2) segments.add(points);
  }
  if (segments.isEmpty) {
    return const GpxError('Rute butuh minimal 2 titik berurutan.');
  }

  final waypoints = <GpxCheckpoint>[];
  var wptIdx = 0;
  for (final el in root.findElements('wpt', namespaceUri: '*')) {
    wptIdx++;
    final lat = double.tryParse(el.getAttribute('lat') ?? '');
    final lon = double.tryParse(el.getAttribute('lon') ?? '');
    if (lat == null ||
        lon == null ||
        !lat.isFinite ||
        !lon.isFinite ||
        lat.abs() > 90 ||
        lon.abs() > 180) {
      return GpxError('Koordinat waypoint ke-$wptIdx tidak valid.');
    }
    final ele = double.tryParse(
      el.getElement('ele', namespaceUri: '*')?.innerText.trim() ?? '',
    );
    final wpName = el.getElement('name', namespaceUri: '*')?.innerText.trim();
    waypoints.add(
      GpxCheckpoint(
        name: (wpName == null || wpName.isEmpty) ? 'Pos $wptIdx' : wpName,
        point: GeoPoint(lat, lon, ele != null && ele.isFinite ? ele : null),
      ),
    );
  }

  final name = owner?.getElement('name', namespaceUri: '*')?.innerText.trim();
  return GpxOk(
    Route(
      name == null || name.isEmpty ? null : name,
      segments,
      waypoints: waypoints,
    ),
  );
}
