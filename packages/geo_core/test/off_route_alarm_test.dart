import 'dart:math' as math;

import 'package:geo_core/geo_core.dart';
import 'package:test/test.dart';

import 'data_file.dart';

final start = DateTime(2026, 1, 1, 8, 0, 0);

/// Kirim satu fix bagus pada detik ke-[second]. Akurasi 5 m, jadi T = 30 m.
void fix(OffRouteDetector d, int second, double distance) {
  d.update(
    crossTrackDistance: distance,
    accuracy: 5,
    timestamp: start.add(Duration(seconds: second)),
  );
}

/// 5 fix di luar jalur (100 m) tiap 4 detik, terkonfirmasi di detik ke-16.
void goOffRoute(OffRouteDetector d, int fromSecond) {
  for (var i = 0; i < 5; i++) {
    fix(d, fromSecond + i * 4, 100);
  }
}

List<LogRow> readLog(String name) =>
    parseFixLogCsv(dataFile('logs/$name').readAsStringSync());

GeoPoint pointOf(LogRow row) => GeoPoint(row.fix.latitude, row.fix.longitude);

String syntheticFiveKmOnRouteCsv() {
  const earthRadiusMeters = 6371000.0;
  const stepMeters = 2.8;
  const fixCount = 1800;
  final origin = DateTime.utc(2026, 1, 1).millisecondsSinceEpoch;
  final lines = <String>[csvHeader];

  for (var i = 0; i < fixCount; i++) {
    var crossTrackMeters = 0.0;
    for (var burst = 0; burst < 8; burst++) {
      final offset = i - (100 + burst * 220);
      if (offset >= 0 && offset <= 8) {
        crossTrackMeters = const [
          0,
          8,
          16,
          24,
          32,
          40,
          40,
          40,
          32,
        ][offset].toDouble();
        break;
      } else if (offset == 9) {
        crossTrackMeters = 24;
        break;
      } else if (offset == 10) {
        crossTrackMeters = 16;
        break;
      } else if (offset == 11) {
        crossTrackMeters = 8;
        break;
      }
    }

    final latitude = crossTrackMeters / earthRadiusMeters * 180 / math.pi;
    final longitude = i * stepMeters / earthRadiusMeters * 180 / math.pi;
    final timestamp = origin + i * 2000;
    lines.add('$timestamp,$latitude,$longitude,2600,15,1.4,90,9,12,1');
  }

  return lines.join('\n');
}

void main() {
  test('D5 replay Merbabu: rute contoh tidak memicu alarm palsu', () {
    final rows = readLog('merbabu_selo_sample.csv');
    final route = Route('Merbabu Selo sample', [rows.map(pointOf).toList()]);
    final monitor = NavigationMonitor(route);

    for (final row in rows) {
      expect(monitor.onFix(row.fix).shouldAlarm, isFalse);
    }

    expect(monitor.log, hasLength(rows.length));
    expect(
      monitor.log.map((row) => row.passed).toList(),
      rows.map((row) => row.passed).toList(),
    );
  });

  test('D5 replay sintetis: K1 terpenuhi pada deviasi yang diketahui', () {
    final rows = readLog('contoh-sintetis-keluar-jalur.csv');
    final route = Route('Jalur rencana', [rows.take(30).map(pointOf).toList()]);
    final monitor = NavigationMonitor(route);

    DateTime? firstOverThreshold;
    DateTime? alarmTime;
    var onRouteAlarms = 0;

    for (var i = 0; i < rows.length; i++) {
      final row = rows[i];
      final state = monitor.onFix(row.fix);
      expect(monitor.log.last.passed, row.passed, reason: 'fix ${i + 1}');
      final threshold = math.max(30.0, 2.0 * row.fix.accuracy);

      if (state.distance != null &&
          firstOverThreshold == null &&
          state.distance!.meters > threshold) {
        firstOverThreshold = row.fix.timestamp;
      }
      if (state.shouldAlarm) {
        alarmTime ??= row.fix.timestamp;
        if (i < 30) onRouteAlarms++;
      }
    }

    expect(onRouteAlarms, 0);
    expect(firstOverThreshold, isNotNull);
    expect(alarmTime, isNotNull);
    expect(
      alarmTime!.difference(firstOverThreshold!),
      lessThanOrEqualTo(const Duration(seconds: 20)),
    );
    expect(
      alarmTime.difference(firstOverThreshold),
      const Duration(seconds: 16),
    );
  });

  test('D5 threshold mengikuti akurasi di atas T_min', () {
    final d = OffRouteDetector(
      minConsecutiveFixes: 1,
      minDuration: Duration.zero,
    );
    final timestamp = DateTime(2026, 1, 1);

    expect(
      d.update(crossTrackDistance: 40, accuracy: 20, timestamp: timestamp),
      isFalse,
    );
    expect(
      d.update(crossTrackDistance: 40.1, accuracy: 20, timestamp: timestamp),
      isTrue,
    );
  });

  test('D5 K2 sintetis: alarm palsu maksimal 1 per 5 km', () {
    final rows = parseFixLogCsv(syntheticFiveKmOnRouteCsv());
    final route = Route('Jalur sintetis 5 km', [
      [pointOf(rows.first), pointOf(rows.last)],
    ]);
    final monitor = NavigationMonitor(route);
    var alarms = 0;
    var aboveThresholdFixes = 0;

    for (final row in rows) {
      final state = monitor.onFix(row.fix);
      if (state.shouldAlarm) alarms++;

      final threshold = math.max(30.0, 2.0 * row.fix.accuracy);
      if (state.distance != null && state.distance!.meters > threshold) {
        aboveThresholdFixes++;
      }
    }

    final routeDistance =
        (rows.last.fix.longitude - rows.first.fix.longitude) *
        math.pi /
        180 *
        6371000;
    final falseAlarmsPerFiveKm = alarms / (routeDistance / 1000) * 5;

    expect(routeDistance, greaterThanOrEqualTo(5000));
    expect(aboveThresholdFixes, greaterThanOrEqualTo(40));
    expect(falseAlarmsPerFiveKm, lessThanOrEqualTo(1));
  });

  test('alarm bunyi di fix ke-5 saja, tidak di fix ke-6', () {
    final d = OffRouteDetector();
    for (var i = 0; i < 4; i++) {
      fix(d, i * 4, 100);
      expect(d.shouldAlarm, isFalse);
    }

    fix(d, 16, 100); // fix ke-5
    expect(d.isOffRoute, isTrue);
    expect(d.shouldAlarm, isTrue);

    fix(d, 20, 100); // fix ke-6
    expect(d.shouldAlarm, isFalse);
  });

  test('alarm diulang setelah 60 detik, tidak di detik ke-30', () {
    final d = OffRouteDetector();
    goOffRoute(d, 0); // alarm pertama di detik 16

    fix(d, 46, 100);
    expect(d.shouldAlarm, isFalse);

    fix(d, 76, 100);
    expect(d.shouldAlarm, isTrue);
  });

  test('sinyal lemah tidak membunyikan alarm dan tidak mereset hitungan', () {
    final d = OffRouteDetector();
    for (var i = 0; i < 4; i++) {
      fix(d, i * 4, 100);
    }

    d.weakSignal();
    expect(d.isWeakSignal, isTrue);
    expect(d.shouldAlarm, isFalse);
    expect(d.isOffRoute, isFalse);

    fix(d, 16, 100); // tetap dihitung fix ke-5
    expect(d.isWeakSignal, isFalse);
    expect(d.isOffRoute, isTrue);
    expect(d.shouldAlarm, isTrue);
  });

  test('jatah alarm saat sinyal lemah ditunda ke fix bagus berikutnya', () {
    final d = OffRouteDetector();
    goOffRoute(d, 0); // alarm pertama di detik 16

    d.weakSignal(); // sekitar detik 76, jatah alarm kedua
    expect(d.shouldAlarm, isFalse);

    fix(d, 80, 100);
    expect(d.shouldAlarm, isTrue);
  });

  test('kembali ke jalur lalu keluar lagi: alarm langsung bunyi', () {
    final d = OffRouteDetector();
    goOffRoute(d, 0); // alarm pertama di detik 16

    for (var s = 20; s <= 24; s += 2) {
      fix(d, s, 0);
    }
    expect(d.isOffRoute, isFalse);

    // Terkonfirmasi lagi di detik 46, baru 30 dtk dari alarm pertama.
    goOffRoute(d, 30);
    expect(d.isOffRoute, isTrue);
    expect(d.shouldAlarm, isTrue);
  });
}
