import 'package:flutter_test/flutter_test.dart';
import 'package:geo_core/geo_core.dart';
import 'package:hikenav_mobile/core/simulation/simulation.dart';

void main() {
  final route = [
    const GeoPoint(-7.4500, 110.4300, 1800),
    const GeoPoint(-7.4499, 110.4300, 1810),
  ];

  test('arah (0, 1) selama 3 tik menggerakkan posisi ke utara ~6 m', () async {
    final joystick = SimulatedJoystickGnss(
      route,
      interval: const Duration(milliseconds: 5),
      stepDuration: const Duration(seconds: 1),
    );
    joystick.setDirection(0, 1);

    // Fix ke-0 adalah posisi awal; fix ke-1..3 adalah 3 tik berjalan.
    final emitted = await joystick.fixes.take(4).toList();
    joystick.dispose();

    final plane = LocalPlane(
      originLat: route.first.lat,
      originLon: route.first.lon,
    );
    final moved = plane.project(joystick.position.lat, joystick.position.lon);

    expect(moved.y, closeTo(6.0, 0.2));
    expect(moved.x.abs(), lessThan(0.1));
    expect(emitted.length, 4);
    for (final fix in emitted) {
      expect(fix.speed, lessThanOrEqualTo(5.0));
    }
  });

  test('arah (0, 0) menahan posisi tetap tetapi fix tetap dikirim', () async {
    final joystick = SimulatedJoystickGnss(
      route,
      interval: const Duration(milliseconds: 5),
      stepDuration: const Duration(seconds: 1),
    );
    joystick.setDirection(0, 0);

    final emitted = await joystick.fixes.take(4).toList();
    joystick.dispose();

    expect(joystick.position.lat, route.first.lat);
    expect(joystick.position.lon, route.first.lon);
    expect(emitted.length, 4);
    for (final fix in emitted) {
      expect(fix.speed, 0.0);
      expect(fix.speed, lessThanOrEqualTo(5.0));
    }
  });

  test('speed selalu <= 5 m/s meski diberi input penuh diagonal', () async {
    final joystick = SimulatedJoystickGnss(
      route,
      interval: const Duration(milliseconds: 5),
      stepDuration: const Duration(seconds: 1),
    );
    joystick.setDirection(1, 1);

    final emitted = await joystick.fixes.take(3).toList();
    joystick.dispose();

    expect(emitted.length, 3);
    for (final fix in emitted) {
      expect(fix.speed, lessThanOrEqualTo(5.0));
    }
  });

  test('kecepatan dinamis dan createHikeGating(simulating: true) mendukung mode demo cepat', () async {
    final joystick = SimulatedJoystickGnss(
      route,
      interval: const Duration(milliseconds: 5),
      stepDuration: const Duration(seconds: 1),
      speedReader: () => 15.0,
    );
    joystick.setDirection(0, 1);

    final emitted = await joystick.fixes.take(3).toList();
    joystick.dispose();

    final gating = createHikeGating(simulating: true);
    for (final fix in emitted) {
      expect(gating.evaluate(fix).isAccepted, isTrue);
    }
    expect(emitted.last.speed, closeTo(15.0, 0.01));
  });

  test('ElevationProvider mengisi altitude meski GPX tanpa tag ele', () async {
    final flatRoute = [
      const GeoPoint(-7.4500, 110.4300),
      const GeoPoint(-7.4490, 110.4300),
    ];
    final joystick = SimulatedJoystickGnss(
      flatRoute,
      interval: const Duration(milliseconds: 5),
      stepDuration: const Duration(seconds: 1),
      speedReader: () => 10.0,
      elevationProvider: _SlopeElevation(originLat: flatRoute.first.lat),
    );
    joystick.setDirection(0, 1);

    final emitted = await joystick.fixes.take(4).toList();
    joystick.dispose();

    expect(emitted.first.altitude, closeTo(1800.0, 0.5));
    expect(emitted.last.altitude, greaterThan(emitted.first.altitude + 10));
  });
}

class _SlopeElevation implements ElevationProvider {
  final double originLat;
  const _SlopeElevation({required this.originLat});

  @override
  double? elevationAt(double latitude, double longitude) {
    // Naik 0,5 m setiap 1 m bergerak ke utara.
    final northMeters = (latitude - originLat) * 111000.0;
    return 1800.0 + northMeters * 0.5;
  }
}
