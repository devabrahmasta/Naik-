import 'package:geo_core/geo_core.dart';

/// Status siklus hidup sesi perekaman jalur (US-04).
enum TrackingStatus {
  idle,
  recording,
  paused,
  completed,
}

/// Ringkasan metrik pendakian yang sedang berjalan atau selesai (US-04).
class TrackingMetrics {
  final double distanceMeters;
  final Duration movingDuration;
  final Duration totalDuration;
  final double totalAscentMeters;
  final double totalDescentMeters;
  final double? currentElevationMeters;
  final int trackPointCount;
  final int totalFixesLogged;
  final int rejectedFixesCount;

  const TrackingMetrics({
    this.distanceMeters = 0.0,
    this.movingDuration = Duration.zero,
    this.totalDuration = Duration.zero,
    this.totalAscentMeters = 0.0,
    this.totalDescentMeters = 0.0,
    this.currentElevationMeters,
    this.trackPointCount = 0,
    this.totalFixesLogged = 0,
    this.rejectedFixesCount = 0,
  });
}

/// Satu titik terekam pada jejak pendakian beserta waktu pencatatannya.
class RecordedTrackPoint {
  final GeoPoint point;
  final DateTime recordedAt;

  const RecordedTrackPoint({
    required this.point,
    required this.recordedAt,
  });

  Map<String, dynamic> toJson() {
    return {
      'lat': point.lat,
      'lon': point.lon,
      'ele': point.ele,
      'recordedAtMs': recordedAt.millisecondsSinceEpoch,
    };
  }

  factory RecordedTrackPoint.fromJson(Map<String, dynamic> json) {
    return RecordedTrackPoint(
      point: GeoPoint(
        (json['lat'] as num).toDouble(),
        (json['lon'] as num).toDouble(),
        (json['ele'] as num?)?.toDouble(),
      ),
      recordedAt: DateTime.fromMillisecondsSinceEpoch(
        (json['recordedAtMs'] as num).toInt(),
      ),
    );
  }
}

/// Snapshot sesi rekaman yang persisten agar data tidak hilang jika OS mematikan app (US-04).
class TrackingSessionSnapshot {
  final String id;
  final String? routeName;
  final TrackingStatus status;
  final DateTime startedAt;
  final DateTime? endedAt;
  final DateTime? activeSegmentStartedAt;
  final int accumulatedMovingMs;
  final double distanceMeters;
  final double totalAscentMeters;
  final double totalDescentMeters;
  final double? elevationAnchorMeters;
  final List<RecordedTrackPoint> trackPoints;
  final List<LogRow> fixLogs;

  const TrackingSessionSnapshot({
    required this.id,
    this.routeName,
    required this.status,
    required this.startedAt,
    this.endedAt,
    this.activeSegmentStartedAt,
    this.accumulatedMovingMs = 0,
    this.distanceMeters = 0.0,
    this.totalAscentMeters = 0.0,
    this.totalDescentMeters = 0.0,
    this.elevationAnchorMeters,
    this.trackPoints = const [],
    this.fixLogs = const [],
  });

  bool get isRecoverable =>
      status == TrackingStatus.recording || status == TrackingStatus.paused;

  Duration movingDurationAt(DateTime now) {
    var ms = accumulatedMovingMs;
    if (status == TrackingStatus.recording && activeSegmentStartedAt != null) {
      final extra = now.difference(activeSegmentStartedAt!).inMilliseconds;
      if (extra > 0) ms += extra;
    }
    return Duration(milliseconds: ms);
  }

  Duration totalDurationAt(DateTime now) {
    final end = endedAt ?? now;
    final ms = end.difference(startedAt).inMilliseconds;
    return Duration(milliseconds: ms < 0 ? 0 : ms);
  }

  TrackingSessionSnapshot copyWith({
    String? routeName,
    TrackingStatus? status,
    DateTime? endedAt,
    bool clearEndedAt = false,
    DateTime? activeSegmentStartedAt,
    bool clearActiveSegmentStartedAt = false,
    int? accumulatedMovingMs,
    double? distanceMeters,
    double? totalAscentMeters,
    double? totalDescentMeters,
    double? elevationAnchorMeters,
    List<RecordedTrackPoint>? trackPoints,
    List<LogRow>? fixLogs,
  }) {
    return TrackingSessionSnapshot(
      id: id,
      routeName: routeName ?? this.routeName,
      status: status ?? this.status,
      startedAt: startedAt,
      endedAt: clearEndedAt ? null : (endedAt ?? this.endedAt),
      activeSegmentStartedAt: clearActiveSegmentStartedAt
          ? null
          : (activeSegmentStartedAt ?? this.activeSegmentStartedAt),
      accumulatedMovingMs: accumulatedMovingMs ?? this.accumulatedMovingMs,
      distanceMeters: distanceMeters ?? this.distanceMeters,
      totalAscentMeters: totalAscentMeters ?? this.totalAscentMeters,
      totalDescentMeters: totalDescentMeters ?? this.totalDescentMeters,
      elevationAnchorMeters:
          elevationAnchorMeters ?? this.elevationAnchorMeters,
      trackPoints: trackPoints ?? this.trackPoints,
      fixLogs: fixLogs ?? this.fixLogs,
    );
  }

  Map<String, dynamic> toHeaderJson() {
    return {
      'id': id,
      'routeName': routeName,
      'status': status.name,
      'startedAtMs': startedAt.millisecondsSinceEpoch,
      'endedAtMs': endedAt?.millisecondsSinceEpoch,
      'activeSegmentStartedAtMs':
          activeSegmentStartedAt?.millisecondsSinceEpoch,
      'accumulatedMovingMs': accumulatedMovingMs,
      'distanceMeters': distanceMeters,
      'totalAscentMeters': totalAscentMeters,
      'totalDescentMeters': totalDescentMeters,
      'elevationAnchorMeters': elevationAnchorMeters,
    };
  }

  factory TrackingSessionSnapshot.fromHeaderJson(
    Map<String, dynamic> json, {
    List<RecordedTrackPoint> trackPoints = const [],
    List<LogRow> fixLogs = const [],
  }) {
    final statusName = json['status'] as String? ?? TrackingStatus.idle.name;
    final parsedStatus = TrackingStatus.values.firstWhere(
      (s) => s.name == statusName,
      orElse: () => TrackingStatus.idle,
    );

    final endedAtMs = (json['endedAtMs'] as num?)?.toInt();
    final activeSegMs = (json['activeSegmentStartedAtMs'] as num?)?.toInt();

    return TrackingSessionSnapshot(
      id: json['id'] as String,
      routeName: json['routeName'] as String?,
      status: parsedStatus,
      startedAt: DateTime.fromMillisecondsSinceEpoch(
        (json['startedAtMs'] as num).toInt(),
      ),
      endedAt: endedAtMs != null
          ? DateTime.fromMillisecondsSinceEpoch(endedAtMs)
          : null,
      activeSegmentStartedAt: activeSegMs != null
          ? DateTime.fromMillisecondsSinceEpoch(activeSegMs)
          : null,
      accumulatedMovingMs: (json['accumulatedMovingMs'] as num?)?.toInt() ?? 0,
      distanceMeters: (json['distanceMeters'] as num?)?.toDouble() ?? 0.0,
      totalAscentMeters:
          (json['totalAscentMeters'] as num?)?.toDouble() ?? 0.0,
      totalDescentMeters:
          (json['totalDescentMeters'] as num?)?.toDouble() ?? 0.0,
      elevationAnchorMeters:
          (json['elevationAnchorMeters'] as num?)?.toDouble(),
      trackPoints: trackPoints,
      fixLogs: fixLogs,
    );
  }
}
