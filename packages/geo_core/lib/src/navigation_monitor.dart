import 'cross_track/off_route_detector.dart';
import 'cross_track/route_distance.dart';
import 'gating/fix_gating.dart';
import 'gpx.dart';
import 'log/fix_log.dart';
import 'models/gnss_fix.dart';

/// Keadaan navigasi setelah satu fix diproses. Dibaca oleh UI.
class NavigationState {
  final bool isOffRoute;
  final bool isWeakSignal;
  final bool shouldAlarm; // Bunyikan getar + notifikasi sekarang
  final RouteDistance? distance; // null bila fix ditolak gating

  const NavigationState(
    this.isOffRoute,
    this.isWeakSignal,
    this.shouldAlarm,
    this.distance,
  );
}

/// Menyambungkan semua langkah per fix:
/// gating (L1) -> jarak ke rute (L2) -> deteksi keluar jalur (L3) -> log (US-10).
class NavigationMonitor {
  final FixGating gating;
  final OffRouteDetector _detector = OffRouteDetector();
  final RouteDistanceCalculator _distance;
  final List<LogRow> log = [];

  NavigationMonitor(Route route, {FixGating? gating})
    : gating = gating ?? FixGating(),
      _distance = RouteDistanceCalculator(route);

  NavigationState onFix(GnssFix fix) {
    final g = gating.evaluate(fix);
    log.add(LogRow(fix, g.isAccepted));

    RouteDistance? distance;
    if (g.status == GatingStatus.rejectedAccuracy) {
      _detector.weakSignal();
    } else if (g.isAccepted) {
      distance = _distance.distanceTo(fix.latitude, fix.longitude);
      _detector.update(
        crossTrackDistance: distance.meters,
        accuracy: fix.accuracy,
        timestamp: fix.timestamp,
      );
    }
    // Ditolak karena kecepatan atau mock: tidak dikirim ke detector.

    return NavigationState(
      _detector.isOffRoute,
      _detector.isWeakSignal,
      _detector.shouldAlarm,
      distance,
    );
  }
}
