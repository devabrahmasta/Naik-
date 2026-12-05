import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geo_core/geo_core.dart';
import 'package:hikenav_mobile/core/platform/gnss_channel.dart';
import 'package:hikenav_mobile/features/gnss/gnss_service.dart';

import 'tracking_models.dart';
import 'tracking_storage.dart';

/// Mengelola perekaman jalur pendakian offline (US-04).
///
/// Aturan inti PRD:
/// - L0: menyimpan titik baru ke jalur setiap perpindahan >= 5 meter.
/// - L1: fix yang gagal [FixGating] tidak dihitung ke jarak, tetapi tetap
///   dicatat ke log ([LogRow]) untuk ekspor CSV (US-10).
/// - UX: memisahkan durasi bergerak dari durasi jeda, serta mendukung pemulihan
///   sesi apabila OS mematikan aplikasi di tengah pendakian.
class TrackingController extends ChangeNotifier {
  static const double minTrackPointSpacingMeters = 5.0;

  final GnssService _gnssService;
  final TrackingStorage _storage;
  final FixGating _gating;
  final DateTime Function() _now;
  final Future<List<GnssFix>> Function()? _customPendingNativeFixesDrainer;
  final Future<void> Function(Duration movingDuration, double distanceMeters)?
  _notificationUpdater;
  final bool _manageServiceLifecycle;

  StreamSubscription<GnssFix>? _fixSubscription;
  Timer? _ticker;

  TrackingSessionSnapshot? _session;
  TrackingSessionSnapshot? _pendingRecovery;
  final List<RecordedTrackPoint> _trackPoints = [];
  final List<LogRow> _fixLogs = [];
  GnssFix? _lastAcceptedFix;
  double? _elevationAnchorMeters;
  int _rejectedCount = 0;

  TrackingController({
    required this._gnssService,
    TrackingStorage? storage,
    FixGating? gating,
    DateTime Function()? now,
    Future<List<GnssFix>> Function()? pendingNativeFixesDrainer,
    this._notificationUpdater,
    this._manageServiceLifecycle = true,
  }) : _storage = storage ?? FileTrackingStorage(),
       _gating = gating ?? FixGating(),
       _now = now ?? DateTime.now,
       _customPendingNativeFixesDrainer = pendingNativeFixesDrainer;

  TrackingStatus get status => _session?.status ?? TrackingStatus.idle;
  bool get isRecording => status == TrackingStatus.recording;
  bool get isPaused => status == TrackingStatus.paused;
  bool get isActive => isRecording || isPaused;

  TrackingSessionSnapshot? get currentSession => _session;
  TrackingSessionSnapshot? get pendingRecoverySession => _pendingRecovery;

  List<RecordedTrackPoint> get trackPoints => List.unmodifiable(_trackPoints);
  List<LogRow> get fixLogs => List.unmodifiable(_fixLogs);

  TrackingMetrics get metrics {
    final s = _session;
    final now = _now();
    if (s == null) return const TrackingMetrics();
    return TrackingMetrics(
      distanceMeters: s.distanceMeters,
      movingDuration: s.movingDurationAt(now),
      totalDuration: s.totalDurationAt(now),
      totalAscentMeters: s.totalAscentMeters,
      totalDescentMeters: s.totalDescentMeters,
      currentElevationMeters:
          _lastAcceptedFix?.altitude ??
          (_trackPoints.isNotEmpty ? _trackPoints.last.point.ele : null),
      trackPointCount: _trackPoints.length,
      totalFixesLogged: _fixLogs.length,
      rejectedFixesCount: _rejectedCount,
    );
  }

  /// Memeriksa apakah ada sesi aktif yang terputus akibat aplikasi dimatikan OS.
  Future<TrackingSessionSnapshot?> checkRecoverableSession() async {
    final recovered = await _storage.loadActiveSession();
    _pendingRecovery = recovered;
    notifyListeners();
    return recovered;
  }

  /// Memulai sesi perekaman baru dengan Foreground Service (US-04).
  Future<void> startRecording({String? routeName}) async {
    final now = _now();
    _gating.reset();
    _trackPoints.clear();
    _fixLogs.clear();
    _lastAcceptedFix = null;
    _elevationAnchorMeters = null;
    _rejectedCount = 0;
    _pendingRecovery = null;

    _session = TrackingSessionSnapshot(
      id: 'trk_${now.millisecondsSinceEpoch}',
      routeName: routeName,
      status: TrackingStatus.recording,
      startedAt: now,
      activeSegmentStartedAt: now,
    );

    await _storage.saveSessionHeader(_session!);
    await _attachLiveTracking();
    notifyListeners();
  }

  /// Melanjutkan sesi yang dipulihkan dari penyimpanan persisten setelah OS kill.
  Future<void> resumeRecoveredSession() async {
    final recovered = _pendingRecovery ?? await _storage.loadActiveSession();
    if (recovered == null) return;

    _pendingRecovery = null;
    _gating.reset();
    _trackPoints
      ..clear()
      ..addAll(recovered.trackPoints);
    _fixLogs
      ..clear()
      ..addAll(recovered.fixLogs);
    _rejectedCount = _fixLogs.where((row) => !row.passed).length;
    _lastAcceptedFix = _fixLogs.reversed
        .where((row) => row.passed)
        .map((row) => row.fix)
        .firstOrNull;
    _elevationAnchorMeters = recovered.elevationAnchorMeters;

    final now = _now();
    _session = recovered.copyWith(
      status: TrackingStatus.recording,
      activeSegmentStartedAt: now,
    );

    await _storage.saveSessionHeader(_session!);
    await _attachLiveTracking();
    await _drainPendingNativeFixes();
    notifyListeners();
  }

  /// Menghapus sesi tertinggal apabila pendaki memilih memulai ulang dari awal.
  Future<void> discardRecoveredSession() async {
    final target = _pendingRecovery;
    _pendingRecovery = null;
    if (target != null) {
      await _storage.markSessionDiscarded(target.id);
    }
    notifyListeners();
  }

  /// Menjeda perekaman: durasi bergerak berhenti sementara waktu jeda berjalan terpisah.
  Future<void> pauseRecording() async {
    final current = _session;
    if (current == null || current.status != TrackingStatus.recording) return;

    final now = _now();
    final updatedMovingMs = current.movingDurationAt(now).inMilliseconds;
    _session = current.copyWith(
      status: TrackingStatus.paused,
      accumulatedMovingMs: updatedMovingMs,
      clearActiveSegmentStartedAt: true,
    );

    await _storage.saveSessionHeader(_session!);
    notifyListeners();
  }

  /// Melanjutkan perekaman dari status jeda.
  Future<void> resumeRecording() async {
    final current = _session;
    if (current == null || current.status != TrackingStatus.paused) return;

    final now = _now();
    _session = current.copyWith(
      status: TrackingStatus.recording,
      activeSegmentStartedAt: now,
    );

    await _storage.saveSessionHeader(_session!);
    notifyListeners();
  }

  /// Mengakhiri perekaman dan mengembalikan snapshot lengkap untuk Ringkasan & ekspor.
  Future<TrackingSessionSnapshot?> stopRecording() async {
    final current = _session;
    if (current == null) return null;

    await _drainPendingNativeFixes();

    final now = _now();
    final finalMovingMs = current.movingDurationAt(now).inMilliseconds;
    final completed = current.copyWith(
      status: TrackingStatus.completed,
      endedAt: now,
      accumulatedMovingMs: finalMovingMs,
      clearActiveSegmentStartedAt: true,
      elevationAnchorMeters: _elevationAnchorMeters,
      trackPoints: List.unmodifiable(_trackPoints),
      fixLogs: List.unmodifiable(_fixLogs),
    );

    _session = completed;
    await _storage.saveSessionHeader(completed);
    await _detachLiveTracking(stopForegroundService: true);
    notifyListeners();
    return completed;
  }

  /// Memproses satu fix GNSS masuk ke pipeline gating, jarak, titik >= 5m, dan log.
  Future<GatingResult> processFix(GnssFix fix) async {
    final current = _session;
    if (current == null ||
        (current.status != TrackingStatus.recording &&
            current.status != TrackingStatus.paused)) {
      return _gating.evaluate(fix);
    }

    final result = _gating.evaluate(fix);
    final logRow = LogRow(fix, result.isAccepted);
    _fixLogs.add(logRow);
    if (!result.isAccepted) {
      _rejectedCount++;
    }
    await _storage.appendFixLog(current.id, logRow);

    if (!result.isAccepted || current.status != TrackingStatus.recording) {
      notifyListeners();
      return result;
    }

    var nextDistance = current.distanceMeters;
    final prevAccepted = _lastAcceptedFix;
    if (prevAccepted != null) {
      nextDistance += ElevationProfileBuilder.distanceMeters(
        GeoPoint(prevAccepted.latitude, prevAccepted.longitude),
        GeoPoint(fix.latitude, fix.longitude),
      );
    }
    _lastAcceptedFix = fix;

    var nextAscent = current.totalAscentMeters;
    var nextDescent = current.totalDescentMeters;
    final anchor = _elevationAnchorMeters;
    if (anchor == null) {
      _elevationAnchorMeters = fix.altitude;
    } else {
      final deltaEle = fix.altitude - anchor;
      if (deltaEle >= ElevationProfileBuilder.ascentDescentHysteresisMeters) {
        nextAscent += deltaEle;
        _elevationAnchorMeters = fix.altitude;
      } else if (-deltaEle >=
          ElevationProfileBuilder.ascentDescentHysteresisMeters) {
        nextDescent += -deltaEle;
        _elevationAnchorMeters = fix.altitude;
      }
    }

    final candidatePoint = GeoPoint(fix.latitude, fix.longitude, fix.altitude);
    final shouldAddTrackPoint =
        _trackPoints.isEmpty ||
        ElevationProfileBuilder.distanceMeters(
              _trackPoints.last.point,
              candidatePoint,
            ) >=
            minTrackPointSpacingMeters;

    if (shouldAddTrackPoint) {
      final recorded = RecordedTrackPoint(
        point: candidatePoint,
        recordedAt: fix.timestamp,
      );
      _trackPoints.add(recorded);
      await _storage.appendTrackPoint(current.id, recorded);
    }

    _session = current.copyWith(
      distanceMeters: nextDistance,
      totalAscentMeters: nextAscent,
      totalDescentMeters: nextDescent,
      elevationAnchorMeters: _elevationAnchorMeters,
    );
    await _storage.saveSessionHeader(_session!);
    notifyListeners();
    return result;
  }

  /// Menarik fix yang terekam secara native saat UI sempat mati/di-background.
  Future<int> syncPendingNativeFixes() => _drainPendingNativeFixes();

  Future<int> _drainPendingNativeFixes() async {
    if (!isActive) return 0;
    final drainer =
        _customPendingNativeFixesDrainer ??
        (_manageServiceLifecycle
            ? GnssChannel.drainPendingTrackingFixes
            : null);
    if (drainer == null) return 0;
    final pending = await drainer();
    for (final fix in pending) {
      await processFix(fix);
    }
    return pending.length;
  }

  Future<void> _attachLiveTracking() async {
    final oldSub = _fixSubscription;
    _fixSubscription = null;
    if (oldSub != null) {
      unawaited(oldSub.cancel());
    }
    _fixSubscription = _gnssService.fixStream.listen((fix) {
      unawaited(processFix(fix));
    });

    if (_manageServiceLifecycle) {
      await _gnssService.start(startForegroundTracking: true);
    }

    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_session == null || _session!.status == TrackingStatus.completed) {
        return;
      }
      notifyListeners();
      final m = metrics;
      if (_manageServiceLifecycle) {
        unawaited(
          (_notificationUpdater ?? GnssChannel.updateTrackingNotification)(
            m.movingDuration,
            m.distanceMeters,
          ),
        );
      }
    });
  }

  Future<void> _detachLiveTracking({bool stopForegroundService = false}) async {
    _ticker?.cancel();
    _ticker = null;
    final sub = _fixSubscription;
    _fixSubscription = null;
    if (sub != null) {
      unawaited(sub.cancel());
    }
    if (_manageServiceLifecycle && stopForegroundService) {
      await _gnssService.stop(stopForegroundTracking: true);
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    unawaited(_fixSubscription?.cancel());
    super.dispose();
  }
}
