import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geo_core/geo_core.dart';
import 'package:hikenav_mobile/features/route/gpx_import.dart';
import 'package:hikenav_mobile/features/waypoint/mark_waypoint_button.dart';
import 'package:hikenav_mobile/features/waypoint/waypoint_list_screen.dart';
import 'package:hikenav_mobile/features/waypoint/waypoint_store.dart';

final start = DateTime(2026, 1, 1, 8, 0, 0);

GnssFix fixAt(double lat, double lon, {double accuracy = 8}) {
  return GnssFix(
    latitude: lat,
    longitude: lon,
    altitude: 2600,
    accuracy: accuracy,
    speed: 1,
    bearing: 0,
    satellitesUsed: 9,
    timestamp: start,
  );
}

Widget wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  test('nama otomatis Titik 1, Titik 2', () {
    final store = WaypointStore();
    expect(store.nextName(), 'Titik 1');
    store.add(Waypoint(store.nextName(), -7.45, 110.43, 2600, start));
    expect(store.nextName(), 'Titik 2');
  });

  testWidgets('tandai titik tanpa fix: pesan, tidak ada titik', (tester) async {
    final store = WaypointStore();
    await tester.pumpWidget(
      wrap(MarkWaypointButton(gating: FixGating(), store: store)),
    );
    await tester.tap(find.text('Tandai titik'));
    await tester.pump();

    expect(find.text('Belum ada posisi GPS yang akurat.'), findsOneWidget);
    expect(store.waypoints.value, isEmpty);
  });

  testWidgets('tandai titik dengan fix: sheet berisi koordinat', (
    tester,
  ) async {
    final gating = FixGating()..evaluate(fixAt(-7.45, 110.43));
    final store = WaypointStore();
    await tester.pumpWidget(
      wrap(MarkWaypointButton(gating: gating, store: store)),
    );
    await tester.tap(find.text('Tandai titik'));
    await tester.pumpAndSettle();

    expect(store.waypoints.value.length, 1);
    expect(find.text('Titik ditandai'), findsOneWidget);
    expect(find.textContaining('-7.45000, 110.43000'), findsOneWidget);
  });

  testWidgets('ubah nama di sheet lalu Simpan', (tester) async {
    final gating = FixGating()..evaluate(fixAt(-7.45, 110.43));
    final store = WaypointStore();
    await tester.pumpWidget(
      wrap(MarkWaypointButton(gating: gating, store: store)),
    );
    await tester.tap(find.text('Tandai titik'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Pos 1');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(store.waypoints.value.single.name, 'Pos 1');
    expect(find.text('Titik ditandai'), findsNothing);
  });

  testWidgets('daftar titik: 100 m ke utara dari posisi', (tester) async {
    final store = WaypointStore()
      ..add(Waypoint('Pos 1', -7.45, 110.43, 2600, start));
    final fixes = StreamController<GnssFix>();
    await tester.pumpWidget(
      MaterialApp(
        home: WaypointListScreen(fixes: fixes.stream, store: store),
      ),
    );
    expect(find.text('Menunggu posisi GPS'), findsOneWidget);

    // Posisi 100 m di selatan titik, jadi titiknya ada di utara (0°).
    fixes.add(fixAt(-7.45 - 100 / 111195, 110.43));
    await tester.pump();
    expect(find.text('100 m · 0°'), findsOneWidget);
  });

  testWidgets('GPX rusak: pesan galat tampil', (tester) async {
    var opened = false;
    await tester.pumpWidget(
      wrap(
        Builder(
          builder: (context) => TextButton(
            onPressed: () =>
                openGpxText(context, '<gpx><trk>', (_) => opened = true),
            child: const Text('Impor'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Impor'));
    await tester.pump();

    expect(find.text('Berkas GPX rusak atau tidak lengkap.'), findsOneWidget);
    expect(opened, isFalse);
  });
}
