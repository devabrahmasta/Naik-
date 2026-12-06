import 'dart:math' as math;

import '../geo_point.dart';
import '../gpx.dart';
import '../models/local_point.dart';
import '../projection/local_plane.dart';

/// Status jarak ke satu penanda Pos berikutnya di sepanjang rute.
class CheckpointProgress {
  final String name;
  final GeoPoint point;
  final double remainingMeters;
  final bool reached;

  const CheckpointProgress({
    required this.name,
    required this.point,
    required this.remainingMeters,
    required this.reached,
  });
}

/// Hasil proyeksi posisi pendaki terhadap rute aktif (progres, sisa ke puncak & pos).
class RouteProgress {
  final double alongRouteMeters;
  final double totalLengthMeters;
  final double progressFraction;
  final double crossTrackMeters;
  final double remainingToSummitMeters;
  final CheckpointProgress? nextCheckpoint;

  const RouteProgress({
    required this.alongRouteMeters,
    required this.totalLengthMeters,
    required this.progressFraction,
    required this.crossTrackMeters,
    required this.remainingToSummitMeters,
    this.nextCheckpoint,
  });
}

class _ProjectedCheckpoint {
  final GpxCheckpoint checkpoint;
  final double alongMeters;
  final LocalPoint local;

  const _ProjectedCheckpoint({
    required this.checkpoint,
    required this.alongMeters,
    required this.local,
  });
}

/// Menghitung progres sepanjang polyline rute (meter dari awal, sisa ke puncak,
/// dan sisa ke Pos `<wpt>` berikutnya) memakai proyeksi [LocalPlane] L2.
class RouteProgressCalculator {
  static const double checkpointReachedRadiusMeters = 25.0;

  final List<GeoPoint> route;
  late final LocalPlane _plane;
  late final List<LocalPoint> _projected;
  late final List<double> _cumMeters;
  late final double totalLengthMeters;
  late final double _targetAlongMeters;
  late final List<_ProjectedCheckpoint> _checkpoints;

  RouteProgressCalculator(
    this.route, {
    List<GpxCheckpoint> checkpoints = const [],
    GeoPoint? targetEnd,
  }) {
    if (route.isEmpty) {
      _plane = LocalPlane(originLat: 0, originLon: 0);
      _projected = const [];
      _cumMeters = const [];
      totalLengthMeters = 0;
      _targetAlongMeters = 0;
      _checkpoints = const [];
      return;
    }

    _plane = LocalPlane(originLat: route.first.lat, originLon: route.first.lon);
    _projected = [for (final p in route) _plane.project(p.lat, p.lon)];
    _cumMeters = List<double>.filled(route.length, 0.0);
    for (var i = 1; i < _projected.length; i++) {
      final segLen = LocalPlane.distance(_projected[i - 1], _projected[i]);
      _cumMeters[i] = _cumMeters[i - 1] + segLen;
    }
    totalLengthMeters = _cumMeters.last;

    if (targetEnd != null && _projected.length >= 2) {
      final p = _plane.project(targetEnd.lat, targetEnd.lon);
      _targetAlongMeters = _projectOntoRoute(p).alongMeters;
    } else {
      _targetAlongMeters = totalLengthMeters;
    }

    final projectedCps = <_ProjectedCheckpoint>[];
    for (final cp in checkpoints) {
      final local = _plane.project(cp.point.lat, cp.point.lon);
      final proj = _projectOntoRoute(local);
      projectedCps.add(
        _ProjectedCheckpoint(
          checkpoint: cp,
          alongMeters: proj.alongMeters,
          local: local,
        ),
      );
    }
    projectedCps.sort((a, b) => a.alongMeters.compareTo(b.alongMeters));
    _checkpoints = projectedCps;
  }

  RouteProgress progressAt(double lat, double lon) {
    if (_projected.isEmpty) {
      return const RouteProgress(
        alongRouteMeters: 0,
        totalLengthMeters: 0,
        progressFraction: 0,
        crossTrackMeters: 0,
        remainingToSummitMeters: 0,
      );
    }
    final pos = _plane.project(lat, lon);
    if (_projected.length == 1) {
      final d = LocalPlane.distance(pos, _projected.first);
      return RouteProgress(
        alongRouteMeters: 0,
        totalLengthMeters: 0,
        progressFraction: 0,
        crossTrackMeters: d,
        remainingToSummitMeters: d,
      );
    }

    final proj = _projectOntoRoute(pos);
    final fraction = totalLengthMeters > 0
        ? (proj.alongMeters / totalLengthMeters).clamp(0.0, 1.0)
        : 0.0;
    final remainingTarget = math.max(
      0.0,
      _targetAlongMeters - proj.alongMeters,
    );

    CheckpointProgress? nextCp;
    for (final cp in _checkpoints) {
      final directDist = LocalPlane.distance(pos, cp.local);
      if (directDist <= checkpointReachedRadiusMeters) {
        nextCp = CheckpointProgress(
          name: cp.checkpoint.name,
          point: cp.checkpoint.point,
          remainingMeters: 0,
          reached: true,
        );
        break;
      }
      if (cp.alongMeters >= proj.alongMeters) {
        nextCp = CheckpointProgress(
          name: cp.checkpoint.name,
          point: cp.checkpoint.point,
          remainingMeters: math.max(0.0, cp.alongMeters - proj.alongMeters),
          reached: false,
        );
        break;
      }
    }

    return RouteProgress(
      alongRouteMeters: proj.alongMeters,
      totalLengthMeters: totalLengthMeters,
      progressFraction: fraction,
      crossTrackMeters: proj.crossTrackMeters,
      remainingToSummitMeters: remainingTarget,
      nextCheckpoint: nextCp,
    );
  }

  ({double alongMeters, double crossTrackMeters}) _projectOntoRoute(
    LocalPoint p,
  ) {
    var bestDistSq = double.infinity;
    var bestAlong = 0.0;

    for (var i = 0; i < _projected.length - 1; i++) {
      final a = _projected[i];
      final b = _projected[i + 1];
      final abx = b.x - a.x;
      final aby = b.y - a.y;
      final lenSq = abx * abx + aby * aby;
      var t = 0.0;
      if (lenSq > 0) {
        t = ((p.x - a.x) * abx + (p.y - a.y) * aby) / lenSq;
        t = t.clamp(0.0, 1.0);
      }
      final projX = a.x + t * abx;
      final projY = a.y + t * aby;
      final dx = p.x - projX;
      final dy = p.y - projY;
      final distSq = dx * dx + dy * dy;
      if (distSq < bestDistSq) {
        bestDistSq = distSq;
        final segLen = math.sqrt(lenSq);
        bestAlong = _cumMeters[i] + t * segLen;
      }
    }
    return (alongMeters: bestAlong, crossTrackMeters: math.sqrt(bestDistSq));
  }
}

/// Memastikan urutan titik jalur turun dimulai dari sisi yang paling dekat
/// ke titik akhir (puncak) [ascent], sehingga progres 0%..100% selalu Puncak -> Basecamp.
({List<GeoPoint> points, List<GpxCheckpoint> checkpoints}) orientDescentRoute(
  List<GeoPoint> ascent,
  List<GeoPoint> descent, {
  List<GpxCheckpoint> checkpoints = const [],
}) {
  if (ascent.isEmpty || descent.length < 2) {
    return (points: descent, checkpoints: checkpoints);
  }
  final summit = ascent.last;
  final plane = LocalPlane(originLat: summit.lat, originLon: summit.lon);
  final summitLocal = plane.project(summit.lat, summit.lon);
  final firstDist = LocalPlane.distance(
    summitLocal,
    plane.project(descent.first.lat, descent.first.lon),
  );
  final lastDist = LocalPlane.distance(
    summitLocal,
    plane.project(descent.last.lat, descent.last.lon),
  );

  if (lastDist < firstDist) {
    return (
      points: descent.reversed.toList(growable: false),
      checkpoints: checkpoints.reversed.toList(growable: false),
    );
  }
  return (points: descent, checkpoints: checkpoints);
}
