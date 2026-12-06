import 'package:flutter/foundation.dart';
import 'package:geo_core/geo_core.dart';

import '../route/catalog.dart';

/// Fase perjalanan pendakian untuk mendukung jalur naik dan jalur turun berbeda.
enum HikePhase { ascending, atSummit, descending }

/// Mengelola pemilihan jalur turun, deteksi puncak, serta penguncian otomatis
/// ketika progres jalur turun mencapai >= 10% (terbuka lagi bila kembali ke puncak).
class HikePlanController extends ChangeNotifier {
  static const double summitRadiusMeters = 50.0;
  static const double descentLockThreshold = 0.10;

  final List<GeoPoint> ascentPoints;
  final List<GpxCheckpoint> ascentCheckpoints;
  late final GeoPoint? summitPoint;

  Trail? _descentTrail; // null = Pulang-Pergi lewat jalur naik
  late List<GeoPoint> _descentPoints;
  late List<GpxCheckpoint> _descentCheckpoints;
  late RouteProgressCalculator _ascentCalc;
  late RouteProgressCalculator _descentCalc;

  HikePhase _phase = HikePhase.ascending;
  bool _descentLocked = false;
  double _ascentProgress = 0.0;
  double _descentProgress = 0.0;
  RouteProgress? _lastProgress;

  HikePlanController({
    required this.ascentPoints,
    this.ascentCheckpoints = const [],
    GeoPoint? summitPoint,
    Trail? descentTrail,
  }) {
    _descentTrail = descentTrail;
    this.summitPoint =
        summitPoint ?? (ascentPoints.isNotEmpty ? ascentPoints.last : null);
    _ascentCalc = RouteProgressCalculator(
      ascentPoints,
      checkpoints: ascentCheckpoints,
      targetEnd: this.summitPoint,
    );
    _rebuildDescent();
  }

  HikePhase get phase => _phase;
  Trail? get descentTrail => _descentTrail;
  bool get isSameRouteRoundTrip => _descentTrail == null;
  bool get canChangeDescentTrail => !_descentLocked;
  double get ascentProgress => _ascentProgress;
  double get descentProgress => _descentProgress;
  RouteProgress? get currentProgress => _lastProgress;
  List<GeoPoint> get descentPoints => _descentPoints;

  List<GeoPoint> get activeRoutePoints =>
      _phase == HikePhase.descending ? _descentPoints : ascentPoints;

  List<GpxCheckpoint> get activeCheckpoints =>
      _phase == HikePhase.descending ? _descentCheckpoints : ascentCheckpoints;

  void _rebuildDescent() {
    final trail = _descentTrail;
    if (trail == null) {
      _descentPoints = ascentPoints.reversed.toList(growable: false);
      _descentCheckpoints = ascentCheckpoints.reversed.toList(growable: false);
    } else {
      final oriented = orientDescentRoute(
        ascentPoints,
        trail.points,
        checkpoints: trail.checkpoints,
      );
      _descentPoints = oriented.points;
      _descentCheckpoints = oriented.checkpoints;
    }
    _descentCalc = RouteProgressCalculator(
      _descentPoints,
      checkpoints: _descentCheckpoints,
    );
  }

  /// Mengganti jalur turun (`null` = Pulang-Pergi). Mengembalikan `false` jika
  /// jalur turun sudah terkunci (>= 10%).
  bool setDescentTrail(Trail? next) {
    if (_descentLocked) return false;
    _descentTrail = next;
    _rebuildDescent();
    notifyListeners();
    return true;
  }

  /// Penanda manual bila pendaki sudah tiba di puncak (cadangan jika titik puncak GPS bergeser).
  void markAtSummitManually() {
    _phase = HikePhase.atSummit;
    _descentLocked = false;
    _descentProgress = 0.0;
    notifyListeners();
  }

  void onFix(GnssFix fix) {
    if (ascentPoints.length < 2) return;
    final ascentProg = _ascentCalc.progressAt(fix.latitude, fix.longitude);
    final descentProg = _descentCalc.progressAt(fix.latitude, fix.longitude);
    _ascentProgress = ascentProg.progressFraction;

    final summit = summitPoint;
    final distToSummit = summit == null
        ? double.infinity
        : ElevationProfileBuilder.distanceMeters(
            GeoPoint(fix.latitude, fix.longitude),
            summit,
          );

    if (distToSummit <= summitRadiusMeters) {
      // Kembali atau tiba di area puncak: buka kembali akses ubah jalur turun.
      _phase = HikePhase.atSummit;
      _descentLocked = false;
      _descentProgress = 0.0;
    } else if (_phase == HikePhase.ascending && _ascentProgress >= 0.95) {
      _phase = HikePhase.atSummit;
      _descentLocked = false;
      _descentProgress = 0.0;
    } else if (_phase == HikePhase.atSummit || _phase == HikePhase.descending) {
      if (descentProg.crossTrackMeters <= 100.0 &&
          descentProg.progressFraction > 0.01) {
        _phase = HikePhase.descending;
        _descentProgress = descentProg.progressFraction;
        if (_descentProgress >= descentLockThreshold) {
          _descentLocked = true;
        }
      }
    }

    _lastProgress = _phase == HikePhase.descending ? descentProg : ascentProg;
    notifyListeners();
  }
}
