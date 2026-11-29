import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geo_core/geo_core.dart' as geo;
import 'package:hikenav_mobile/core/notifications/alert_service.dart';
import 'package:hikenav_mobile/features/route/off_route_banner.dart';
import 'package:hikenav_mobile/features/route/off_route_overlay.dart';

/// AlertService palsu: hanya menghitung, tidak getar atau notifikasi.
class FakeAlerts implements AlertService {
  int triggered = 0;
  int dismissed = 0;

  @override
  Future<void> triggerOffRouteAlert({
    required double distanceMeters,
    required double bearingDegrees,
  }) async => triggered++;

  @override
  Future<void> dismissOffRouteAlert() async => dismissed++;
}

final start = DateTime(2026, 1, 1, 8, 0, 0);
const lat0 = -7.4532, lon0 = 110.4385;
const stepLat = 2.5 / 111195; // 2,5 m ke utara
const stepLon = 2.4 / 110256; // 2,4 m ke timur

/// Sama dengan log sintetis kriteria 4: 30 fix ke utara, lalu belok ke timur.
/// Fix 45 sinyal lemah (akurasi 40 m).
geo.GnssFix fixNumber(int i) {
  final north = i <= 29 ? i : 29;
  final east = i <= 29 ? 0 : i - 29;
  return geo.GnssFix(
    latitude: lat0 + north * stepLat,
    longitude: lon0 + east * stepLon,
    altitude: 2600,
    accuracy: i == 45 ? 40 : 8,
    speed: 1.2,
    bearing: 0,
    satellitesUsed: 9,
    timestamp: start.add(Duration(seconds: i * 2)),
  );
}

final northRoute = [
  geo.GeoPoint(lat0, lon0),
  geo.GeoPoint(lat0 + 29 * stepLat, lon0),
];

Widget wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

/// Pasang overlay, lalu kirim fix 0 sampai [lastFix].
Future<FakeAlerts> runOverlay(WidgetTester tester, int lastFix) async {
  final alerts = FakeAlerts();
  final fixes = StreamController<geo.GnssFix>();
  await tester.pumpWidget(
    wrap(
      OffRouteOverlay(
        fixes: fixes.stream,
        routePoints: northRoute,
        alerts: alerts,
      ),
    ),
  );
  for (var i = 0; i <= lastFix; i++) {
    fixes.add(fixNumber(i));
    await tester.pump();
  }
  await tester.pumpAndSettle();
  return alerts;
}

void main() {
  testWidgets('banner keluar jalur sesuai Figma layar 08', (tester) async {
    await tester.pumpWidget(wrap(OffRouteBanner.offRoute(42)));
    expect(find.text('Anda keluar jalur'), findsOneWidget);
    expect(find.text('42 m dari jalur. Ikuti panah kompas.'), findsOneWidget);
  });

  testWidgets('jarak dibulatkan: 42,6 m tampil 43 m', (tester) async {
    await tester.pumpWidget(wrap(OffRouteBanner.offRoute(42.6)));
    expect(find.text('43 m dari jalur. Ikuti panah kompas.'), findsOneWidget);
  });

  testWidgets('banner sinyal lemah tanpa pil Mengerti', (tester) async {
    await runOverlay(tester, 45); // fix 45 = sinyal lemah, belum keluar jalur
    expect(find.text('Sinyal GPS lemah'), findsOneWidget);
    expect(find.text('Mengerti'), findsNothing);
  });

  testWidgets('masih di jalur: tidak ada banner', (tester) async {
    final alerts = await runOverlay(tester, 29);
    expect(find.byType(OffRouteBanner), findsNothing);
    expect(alerts.triggered, 0);
  });

  testWidgets('salah belok: alarm sekali, banner dan pil tampil', (
    tester,
  ) async {
    final alerts = await runOverlay(tester, 59);
    expect(alerts.triggered, 1); // di fix 50, sama dengan tes replay geo_core
    expect(find.text('Anda keluar jalur'), findsOneWidget);
    expect(find.text('Mengerti'), findsOneWidget);
  });

  testWidgets('tekan Mengerti: banner tertutup, getar dihentikan', (
    tester,
  ) async {
    final alerts = await runOverlay(tester, 59);
    await tester.tap(find.text('Mengerti'));
    await tester.pumpAndSettle();

    expect(find.text('Anda keluar jalur'), findsNothing);
    expect(alerts.dismissed, 1);
  });
}
