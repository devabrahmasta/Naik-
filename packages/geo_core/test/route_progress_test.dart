import 'package:geo_core/geo_core.dart';
import 'package:test/test.dart';

void main() {
  test('RouteProgressCalculator menghitung jarak sepanjang jalur ke Pos dan Puncak', () {
    // Rute lurus ke utara: 0 m -> 500 m -> 1000 m.
    final p0 = const GeoPoint(-7.4500, 110.4300, 1800);
    final plane = LocalPlane(originLat: p0.lat, originLon: p0.lon);
    final (lat500, lon500) = plane.unproject(const LocalPoint(0, 500));
    final (lat1000, lon1000) = plane.unproject(const LocalPoint(0, 1000));
    final (lat200, lon200) = plane.unproject(const LocalPoint(0, 200));

    final route = [
      p0,
      GeoPoint(lat500, lon500, 2000),
      GeoPoint(lat1000, lon1000, 2300),
    ];
    final checkpoints = [
      GpxCheckpoint(name: 'Pos 1', point: GeoPoint(lat500, lon500, 2000)),
      GpxCheckpoint(name: 'Puncak', point: GeoPoint(lat1000, lon1000, 2300)),
    ];

    final calc = RouteProgressCalculator(route, checkpoints: checkpoints);

    final at200 = calc.progressAt(lat200, lon200);
    expect(at200.alongRouteMeters, closeTo(200, 1.0));
    expect(at200.remainingToSummitMeters, closeTo(800, 1.0));
    expect(at200.nextCheckpoint?.name, 'Pos 1');
    expect(at200.nextCheckpoint?.remainingMeters, closeTo(300, 1.0));
    expect(at200.nextCheckpoint?.reached, isFalse);

    // Dalam radius <= 25 m dari Pos 1: ditandai tiba di Pos 1.
    final at500 = calc.progressAt(lat500, lon500);
    expect(at500.nextCheckpoint?.name, 'Pos 1');
    expect(at500.nextCheckpoint?.reached, isTrue);

    // Setelah melewati Pos 1 (> 25 m), target berikutnya menjadi Puncak.
    final (lat600, lon600) = plane.unproject(const LocalPoint(0, 600));
    final at600 = calc.progressAt(lat600, lon600);
    expect(at600.nextCheckpoint?.name, 'Puncak');
    expect(at600.nextCheckpoint?.remainingMeters, closeTo(400, 1.0));
  });

  test('orientDescentRoute membalik jalur turun Basecamp -> Puncak menjadi Puncak -> Basecamp', () {
    final ascent = [
      const GeoPoint(-7.48, 110.46),
      const GeoPoint(-7.45, 110.44), // puncak
    ];
    final descentRaw = [
      const GeoPoint(-7.47, 110.40), // basecamp suwanting
      const GeoPoint(-7.45, 110.44), // puncak
    ];
    final checkpoints = [
      const GpxCheckpoint(name: 'Pos 1', point: GeoPoint(-7.46, 110.42)),
      const GpxCheckpoint(name: 'Puncak', point: GeoPoint(-7.45, 110.44)),
    ];

    final oriented = orientDescentRoute(
      ascent,
      descentRaw,
      checkpoints: checkpoints,
    );
    expect(oriented.points.first.lat, closeTo(-7.45, 1e-6));
    expect(oriented.points.last.lat, closeTo(-7.47, 1e-6));
    expect(oriented.checkpoints.first.name, 'Puncak');
    expect(oriented.checkpoints.last.name, 'Pos 1');
  });
}
