import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:geo_core/geo_core.dart';

import '../../features/gnss/gnss_service.dart';
import '../platform/gnss_channel.dart';

/// Sakelar "Mode simulasi" di Pengaturan. Saat menyala, GPS HP diganti
/// posisi buatan yang dikendalikan joystick di layar navigasi.
// shortcut: nilai hilang saat aplikasi ditutup; simpan ke SQLite bila perlu.
final ValueNotifier<bool> simulationMode = ValueNotifier(false);

/// Pilihan preset kecepatan gerak di Mode simulasi (m/s).
const List<double> simulationSpeedPresets = [2.0, 5.0, 15.0, 30.0];

/// Kecepatan maksimal joystick simulasi (m/s) agar demo presentasi bisa cepat.
final ValueNotifier<double> simulationSpeedMps = ValueNotifier(2.0);

/// Membuat [FixGating] dengan batas kecepatan lebih longgar saat simulasi demo.
FixGating createHikeGating({required bool simulating}) =>
    FixGating(vMax: simulating ? 100.0 : 5.0);

/// Sumber fix GNSS buatan yang digerakkan arah joystick `(dx, dy)` di [-1, 1].
/// Posisi awal dimulai dari titik pertama [route].
class SimulatedJoystickGnss {
  static const double maxSpeedMps = 2.0;

  final List<GeoPoint> route;
  final Duration interval;
  final double _stepSeconds;
  final double Function() _speedReader;

  late final LocalPlane _plane;
  late final List<LocalPoint> _projectedRoute;
  ElevationProvider? _elevationProvider;

  late GeoPoint position;
  double dx = 0.0;
  double dy = 0.0;
  double _lastBearing = 0.0;

  Timer? _timer;
  bool _disposed = false;
  late final StreamController<GnssFix> _controller;

  SimulatedJoystickGnss(
    this.route, {
    this.interval = const Duration(seconds: 1),
    Duration? stepDuration,
    double Function()? speedReader,
    ElevationProvider? elevationProvider,
  }) : _stepSeconds = (stepDuration ?? interval).inMilliseconds / 1000.0,
       _speedReader = speedReader ?? (() => simulationSpeedMps.value) {
    _elevationProvider = elevationProvider;
    final start = route.isEmpty ? const GeoPoint(0, 0, 0) : route.first;
    _plane = LocalPlane(originLat: start.lat, originLon: start.lon);
    _projectedRoute = [for (final p in route) _plane.project(p.lat, p.lon)];
    position = GeoPoint(
      start.lat,
      start.lon,
      _elevationAt(start.lat, start.lon, _plane.project(start.lat, start.lon)),
    );
    _controller = StreamController<GnssFix>.broadcast(
      onListen: _startTimer,
      onCancel: _stopTimer,
    );
  }

  /// Memasang sumber elevasi (mis. SRTM `.hgt` offline) agar ketinggian
  /// mengikuti kontur jalur meski berkas GPX tidak memiliki tag `<ele>`.
  void setElevationProvider(ElevationProvider? provider) {
    _elevationProvider = provider;
    final ele = _elevationAt(
      position.lat,
      position.lon,
      _plane.project(position.lat, position.lon),
    );
    position = GeoPoint(position.lat, position.lon, ele);
  }

  /// Mengatur arah gerak joystick dalam rentang -1..1 (y positif = utara).
  void setDirection(double x, double y) {
    dx = x.clamp(-1.0, 1.0);
    dy = y.clamp(-1.0, 1.0);
  }

  /// Aliran fix GNSS buatan yang dikirim setiap [interval].
  Stream<GnssFix> get fixes => _controller.stream;

  void _startTimer() {
    if (_disposed) return;
    _timer?.cancel();
    _emitFix(speed: 0.0, bearing: _lastBearing);
    _timer = Timer.periodic(interval, (_) => _tick());
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  void _tick() {
    if (_disposed) return;
    final mag = math.sqrt(dx * dx + dy * dy);
    final currentSpeed = _speedReader();
    if (mag > 0) {
      final step = currentSpeed * _stepSeconds;
      final cur = _plane.project(position.lat, position.lon);
      final next = LocalPoint(cur.x + dx * step, cur.y + dy * step);
      final (lat, lon) = _plane.unproject(next);
      position = GeoPoint(lat, lon, _elevationAt(lat, lon, next));
      final deg = math.atan2(dx, dy) * 180.0 / math.pi;
      _lastBearing = (deg + 360.0) % 360.0;
    }
    _emitFix(speed: mag * currentSpeed, bearing: _lastBearing);
  }

  double _elevationAt(double lat, double lon, LocalPoint point) {
    final provided = _elevationProvider?.elevationAt(lat, lon);
    if (provided != null && provided.isFinite) return provided;
    return _nearestElevation(point);
  }

  double _nearestElevation(LocalPoint point) {
    if (route.isEmpty) return 0.0;
    var bestIdx = 0;
    var bestDistSq = double.infinity;
    for (var i = 0; i < _projectedRoute.length; i++) {
      final p = _projectedRoute[i];
      final ddx = p.x - point.x;
      final ddy = p.y - point.y;
      final distSq = ddx * ddx + ddy * ddy;
      if (distSq < bestDistSq) {
        bestDistSq = distSq;
        bestIdx = i;
      }
    }
    return route[bestIdx].ele ?? 0.0;
  }

  void _emitFix({required double speed, required double bearing}) {
    if (_disposed || _controller.isClosed) return;
    _controller.add(
      GnssFix(
        latitude: position.lat,
        longitude: position.lon,
        altitude: position.ele ?? 0.0,
        accuracy: 6.0,
        speed: speed,
        bearing: bearing,
        satellitesUsed: 10,
        satellitesVisible: 12,
        timestamp: DateTime.now(),
      ),
    );
  }

  void dispose() {
    _disposed = true;
    _stopTimer();
    _controller.close();
  }
}

/// GnssService berisi fix buatan dari [joystick].
GnssService simulatedGnss(SimulatedJoystickGnss joystick) {
  return GnssService(
    mode: GnssSourceMode.replay,
    // fixes sudah berupa broadcast stream: peta, perekam, dan overlay bisa listen.
    customFixStream: joystick.fixes,
    // Kompas tetap memakai sensor HP sungguhan; sensornya dinyalakan oleh
    // startSimulationSensors().
    customCompassReadingStream: GnssChannel.compassReadingStream,
  );
}

/// Menyalakan sensor kompas HP saat simulasi (GPS buatan, kompas asli).
Future<void> startSimulationSensors() async {
  try {
    await GnssChannel.startGnssMonitoring();
  } catch (_) {} // tidak ada platform channel di tes
}

Future<void> stopSimulationSensors() async {
  try {
    await GnssChannel.stopGnssMonitoring();
  } catch (_) {}
}
