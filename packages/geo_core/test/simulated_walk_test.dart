import 'package:geo_core/geo_core.dart';
import 'package:test/test.dart';

void main() {
  final route = syntheticTrail(
    GeoPoint(-7.4925, 110.4430),
    GeoPoint(-7.4549, 110.4400),
  );
  final start = DateTime(2026, 11, 30, 7);

  test('garis jalur simulasi mulai dan berakhir di titik yang diminta', () {
    expect(route.first.lat, closeTo(-7.4925, 1e-9));
    expect(route.last.lat, closeTo(-7.4549, 1e-9));
    expect(route.length, 13);
  });

  test('bagian awal berjalan di atas jalur tanpa keluar jalur', () {
    final monitor = NavigationMonitor(Route('Simulasi', [route]));
    final fixes = simulatedWalk(route, start: start);
    for (final fix in fixes.take(40)) {
      final state = monitor.onFix(fix);
      expect(state.isOffRoute, isFalse);
      expect(state.distance!.meters, lessThan(5));
    }
  });

  test('bagian akhir menyimpang dan memicu alarm keluar jalur', () {
    final monitor = NavigationMonitor(Route('Simulasi', [route]));
    var alarms = 0;
    for (final fix in simulatedWalk(route, start: start)) {
      if (monitor.onFix(fix).shouldAlarm) alarms++;
    }
    expect(alarms, 1);
  });

  test('semua fix lolos gating (kecepatan wajar, akurasi baik)', () {
    final gating = FixGating();
    final fixes = simulatedWalk(route, start: start);
    expect(fixes.every((f) => gating.evaluate(f).isAccepted), isTrue);
  });
}
