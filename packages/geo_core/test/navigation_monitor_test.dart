import 'package:geo_core/geo_core.dart';
import 'package:test/test.dart';

import 'data_file.dart';

final start = DateTime(2026, 1, 1, 8, 0, 0);

// Rute lurus utara-selatan di bujur 110.43.
final straightRoute = Route('Lurus', [
  [GeoPoint(-7.450, 110.43), GeoPoint(-7.440, 110.43)],
]);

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

void main() {
  test('fix lolos di atas rute: tidak keluar jalur, jarak 0', () {
    final monitor = NavigationMonitor(straightRoute);
    final state = monitor.onFix(fixAt(-7.445, 110.43, 8, 0));

    expect(state.isOffRoute, isFalse);
    expect(state.isWeakSignal, isFalse);
    expect(state.distance!.meters, closeTo(0, 0.01));
    expect(monitor.log.length, 1);
    expect(monitor.log.first.passed, isTrue);
  });

  test('fix akurasi 40 m: sinyal lemah, tanpa jarak, tercatat gagal', () {
    final monitor = NavigationMonitor(straightRoute);
    final state = monitor.onFix(fixAt(-7.445, 110.43, 40, 0));

    expect(state.isWeakSignal, isTrue);
    expect(state.shouldAlarm, isFalse);
    expect(state.distance, isNull);
    expect(monitor.log.first.passed, isFalse);
  });

  test('replay log sintetis: alarm di baris 50 seperti tes replay lama', () {
    final rows = parseFixLogCsv(
      dataFile('logs/contoh-sintetis-keluar-jalur.csv').readAsStringSync(),
    );
    final route = Route('Ke utara', [
      [
        GeoPoint(rows[0].fix.latitude, rows[0].fix.longitude),
        GeoPoint(rows[29].fix.latitude, rows[29].fix.longitude),
      ],
    ]);
    final monitor = NavigationMonitor(route);

    final alarmAt = <int>[];
    for (var i = 0; i < rows.length; i++) {
      if (monitor.onFix(rows[i].fix).shouldAlarm) alarmAt.add(i);
    }
    expect(alarmAt, [50]);
  });

  test('waypoint diambil dari fix terakhir yang lolos di monitor', () {
    final monitor = NavigationMonitor(straightRoute);
    monitor.onFix(fixAt(-7.445, 110.43, 8, 0));
    monitor.onFix(fixAt(-7.444, 110.43, 40, 2)); // ditolak

    final wp = markWaypoint(monitor.gating, 'Pos 1');
    expect(wp!.lat, -7.445);
  });

  test('K1: alarm paling lambat 20 dtk setelah melewati ambang', () {
    final rows = parseFixLogCsv(
      dataFile('logs/contoh-sintetis-keluar-jalur.csv').readAsStringSync(),
    );
    final route = Route('Ke utara', [
      [
        GeoPoint(rows[0].fix.latitude, rows[0].fix.longitude),
        GeoPoint(rows[29].fix.latitude, rows[29].fix.longitude),
      ],
    ]);
    final monitor = NavigationMonitor(route);

    DateTime? firstOverThreshold; // fix pertama yang jaraknya > T (30 m)
    DateTime? alarmTime;
    for (final row in rows) {
      final state = monitor.onFix(row.fix);
      final d = state.distance;
      if (firstOverThreshold == null && d != null && d.meters > 30) {
        firstOverThreshold = row.fix.timestamp;
      }
      if (alarmTime == null && state.shouldAlarm) alarmTime = row.fix.timestamp;
    }

    final latency = alarmTime!.difference(firstOverThreshold!);
    expect(latency, lessThanOrEqualTo(const Duration(seconds: 20)));
  });

  test('log bisa diekspor ke CSV dan dibaca lagi', () {
    final monitor = NavigationMonitor(straightRoute);
    monitor.onFix(fixAt(-7.445, 110.43, 8, 0));
    monitor.onFix(fixAt(-7.4449, 110.43, 40, 2));
    monitor.onFix(fixAt(-7.4448, 110.43, 8, 4));

    final again = parseFixLogCsv(fixLogToCsv(monitor.log));
    expect(again.length, 3);
    expect(again[1].passed, isFalse);
  });
}
