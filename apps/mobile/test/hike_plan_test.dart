import 'package:flutter_test/flutter_test.dart';
import 'package:geo_core/geo_core.dart';
import 'package:hikenav_mobile/features/navigation/hike_route_plan.dart';
import 'package:hikenav_mobile/features/route/catalog.dart';

void main() {
  final origin = const GeoPoint(-7.4800, 110.4600, 1800);
  final plane = LocalPlane(originLat: origin.lat, originLon: origin.lon);
  GeoPoint pt(double eastM, double northM, [double ele = 2000]) {
    final (lat, lon) = plane.unproject(LocalPoint(eastM, northM));
    return GeoPoint(lat, lon, ele);
  }

  GnssFix fixAt(double eastM, double northM, int sec) {
    final p = pt(eastM, northM);
    return GnssFix(
      latitude: p.lat,
      longitude: p.lon,
      altitude: 2000,
      accuracy: 6,
      speed: 2,
      bearing: 0,
      satellitesUsed: 10,
      timestamp: DateTime(2026, 12, 6, 8, 0, sec),
    );
  }

  // Jalur naik ke utara 1000 m, puncak di (0, 1000).
  final ascentPoints = [pt(0, 0, 1800), pt(0, 1000, 3100)];
  final ascentTrail = Trail(
    id: 1,
    name: 'Via Selo',
    mountainName: 'Merbabu',
    points: ascentPoints,
    importedAt: DateTime(2026, 12, 6),
  );
  // Jalur turun berbeda ke timur: Basecamp Suwanting (-1000, 1000) -> Puncak (0, 1000).
  final descentTrail = Trail(
    id: 2,
    name: 'Via Suwanting',
    mountainName: 'Merbabu',
    points: [pt(-1000, 1000, 1600), pt(0, 1000, 3100)],
    importedAt: DateTime(2026, 12, 6),
  );
  final altDescentTrail = Trail(
    id: 3,
    name: 'Via Wekas',
    mountainName: 'Merbabu',
    points: [pt(0, 2000, 1700), pt(0, 1000, 3100)],
    importedAt: DateTime(2026, 12, 6),
  );

  test('ubah jalur turun diizinkan saat naik/puncak/<10%, terkunci saat >=10%, dan terbuka lagi saat kembali ke puncak', () {
    final plan = HikePlanController(
      ascentPoints: ascentTrail.points,
      summitPoint: ascentTrail.summitPoint,
      descentTrail: descentTrail,
    );

    // 1. Fase ascending: bebas ubah jalur turun (PP atau jalur lain).
    expect(plan.phase, HikePhase.ascending);
    expect(plan.canChangeDescentTrail, isTrue);
    expect(plan.setDescentTrail(null), isTrue); // ganti ke Pulang-Pergi
    expect(plan.isSameRouteRoundTrip, isTrue);
    expect(plan.setDescentTrail(descentTrail), isTrue); // ganti ke jalur lain

    // 2. Tiba di puncak (<= 50 m dari (0, 1000)).
    plan.onFix(fixAt(0, 990, 1));
    expect(plan.phase, HikePhase.atSummit);
    expect(plan.canChangeDescentTrail, isTrue);

    // 3. Mulai turun ke barat di Suwanting sejauh 60 m (6% < 10%): masih bisa ubah.
    plan.onFix(fixAt(-60, 1000, 2));
    expect(plan.phase, HikePhase.descending);
    expect(plan.descentProgress, closeTo(0.06, 0.01));
    expect(plan.canChangeDescentTrail, isTrue);
    expect(plan.setDescentTrail(altDescentTrail), isTrue);
    expect(plan.setDescentTrail(descentTrail), isTrue);

    // 4. Lanjut turun hingga 150 m (15% >= 10%): jalur turun terkunci!
    plan.onFix(fixAt(-150, 1000, 3));
    expect(plan.descentProgress, closeTo(0.15, 0.01));
    expect(plan.canChangeDescentTrail, isFalse);
    expect(plan.setDescentTrail(altDescentTrail), isFalse);

    // 5. Kembali lagi ke area puncak (<= 50 m dari (0, 1000)): kunci terbuka lagi!
    plan.onFix(fixAt(-20, 1000, 4));
    expect(plan.phase, HikePhase.atSummit);
    expect(plan.canChangeDescentTrail, isTrue);
    expect(plan.setDescentTrail(altDescentTrail), isTrue);
  });
}
