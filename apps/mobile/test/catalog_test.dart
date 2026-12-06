import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geo_core/geo_core.dart';
import 'package:hikenav_mobile/core/database/route_database.dart';
import 'package:hikenav_mobile/core/database/sqlite_app_database.dart';
import 'package:hikenav_mobile/features/explore/home_screen.dart';
import 'package:hikenav_mobile/features/route/catalog.dart';
import 'package:hikenav_mobile/features/route/gpx_import.dart';
import 'package:hikenav_mobile/main.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// GPX dengan titik [points] (lat, lon, ele).
String gpxOf(List<(double, double, double?)> points) {
  final body = [
    for (final (lat, lon, ele) in points)
      ele == null
          ? '<trkpt lat="$lat" lon="$lon"></trkpt>'
          : '<trkpt lat="$lat" lon="$lon"><ele>$ele</ele></trkpt>',
  ].join();
  return '<?xml version="1.0"?><gpx version="1.1" creator="tes">'
      '<trk><trkseg>$body</trkseg></trk></gpx>';
}

final simpleGpx = gpxOf([(-7.0, 110.0, 1000), (-7.001, 110.0, 1010)]);

void main() {
  group('SQLite katalog gunung (US-05)', () {
    late SqliteAppDatabase db;

    setUpAll(sqfliteFfiInit);
    setUp(() {
      final dir = Directory.systemTemp.createTempSync('hikenav_catalog');
      db = SqliteAppDatabase(
        factory: databaseFactoryFfi,
        fileName: '${dir.path}${Platform.pathSeparator}test.db',
      );
    });
    tearDown(() => db.close());

    test('nama gunung sama (beda huruf besar) jadi satu gunung', () async {
      await db.insertRoute(
        mountainName: 'Gunung Merbabu',
        name: 'Jalur Selo',
        gpx: simpleGpx,
        importedAt: DateTime(2026, 12, 1),
      );
      await db.insertRoute(
        mountainName: 'gunung merbabu',
        name: 'Jalur Selo v2',
        gpx: simpleGpx,
        importedAt: DateTime(2026, 12, 2),
      );

      final routes = await db.loadRoutes();
      expect(routes.length, 2);
      expect(routes.first.name, 'Jalur Selo v2'); // terbaru di atas
      // Ejaan nama gunung mengikuti yang pertama disimpan.
      expect(routes.map((r) => r.mountainName).toSet(), {'Gunung Merbabu'});
    });

    test(
      'database versi 1 di HP naik ke versi 2, waypoint tetap ada',
      () async {
        final dir = Directory.systemTemp.createTempSync('hikenav_upgrade');
        final path = '${dir.path}${Platform.pathSeparator}old.db';
        // Buat database lama: versi 1 hanya punya tabel waypoints.
        final old = await databaseFactoryFfi.openDatabase(
          path,
          options: OpenDatabaseOptions(
            version: 1,
            onCreate: (d, _) async {
              await d.execute(
                'CREATE TABLE waypoints (id INTEGER PRIMARY KEY AUTOINCREMENT, '
                'name TEXT NOT NULL, lat REAL NOT NULL, lon REAL NOT NULL, '
                'altitude REAL NOT NULL, time INTEGER NOT NULL)',
              );
              await d.insert('waypoints', {
                'name': 'Pos 1',
                'lat': -7.0,
                'lon': 110.0,
                'altitude': 2000.0,
                'time': 0,
              });
            },
          ),
        );
        await old.close();

        final upgraded = SqliteAppDatabase(
          factory: databaseFactoryFfi,
          fileName: path,
        );
        await upgraded.insertRoute(
          mountainName: 'Gunung Merbabu',
          name: 'Jalur Selo',
          gpx: simpleGpx,
          importedAt: DateTime(2026, 12, 1),
        );
        expect((await upgraded.loadRoutes()).length, 1);
        expect((await upgraded.loadWaypoints()).length, 1);
        await upgraded.close();
      },
    );

    test('hapus jalur terakhir: gunung ikut hilang', () async {
      final id = await db.insertRoute(
        mountainName: 'Gunung Sindoro',
        name: 'Jalur Kledung',
        gpx: simpleGpx,
        importedAt: DateTime(2026, 12, 1),
      );
      await db.deleteRoute(id);

      expect(await db.loadRoutes(), isEmpty);
      final store = CatalogStore(db);
      await store.load();
      expect(store.mountains, isEmpty);
    });
  });

  group('Trail dari GPX', () {
    test('jarak, titik, total naik dengan histeresis 3 m', () {
      final trail = Trail(
        id: 1,
        name: 'Uji',
        mountainName: 'Gunung Uji',
        importedAt: DateTime(2026, 12, 1),
        // Naik 100, getar 2 m (diabaikan), turun 50, naik 20.
        points: const [
          GeoPoint(0, 0, 1000),
          GeoPoint(0.001, 0, 1100),
          GeoPoint(0.002, 0, 1098),
          GeoPoint(0.003, 0, 1100),
          GeoPoint(0.004, 0, 1050),
          GeoPoint(0.005, 0, 1070),
        ],
      );
      expect(trail.pointCount, 6);
      // 5 × 0,001° lintang ≈ 5 × 111,2 m.
      expect(trail.distanceKm, closeTo(0.556, 0.002));
      expect(trail.ascentMeters, 120);
      expect(trail.startMeters, 1000);
      expect(trail.highestMeters, 1100);
    });

    test('GPX tanpa elevasi: angka ketinggian kosong', () {
      final trail = Trail(
        id: 1,
        name: 'Uji',
        mountainName: 'Gunung Uji',
        importedAt: DateTime(2026, 12, 1),
        points: const [GeoPoint(0, 0), GeoPoint(0.001, 0)],
      );
      expect(trail.hasElevation, isFalse);
      expect(trail.ascentMeters, isNull);
      expect(trail.highestMeters, isNull);
    });
  });

  test('CatalogStore.save menyimpan ke gunung yang sudah ada', () async {
    final store = CatalogStore(MemoryRouteDatabase());
    await store.save(
      mountainName: 'Gunung Lawu',
      routeName: 'Cemoro Sewu',
      gpx: simpleGpx,
    );
    final trail = await store.save(
      mountainName: ' gunung lawu ',
      routeName: 'Cemoro Kandang',
      gpx: simpleGpx,
    );

    expect(store.mountains.length, 1);
    expect(store.mountains.first.name, 'Gunung Lawu');
    expect(store.mountains.first.trails.length, 2);
    expect(trail!.name, 'Cemoro Kandang');
  });

  group('Sheet "Simpan jalur"', () {
    Future<void> openSheet(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showModalBottomSheet<RouteChoice>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => const ImportRouteSheet(
                    mountainNames: ['Gunung Merbabu'],
                    initialRouteName: 'Jalur Selo',
                  ),
                ),
                child: const Text('buka'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('buka'));
      await tester.pumpAndSettle();
    }

    FilledButton saveButton(WidgetTester tester) => tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Simpan'),
    );

    testWidgets('gunung baru: Simpan aktif setelah nama diketik', (
      tester,
    ) async {
      await openSheet(tester);
      expect(find.text('Gunung baru'), findsOneWidget);
      expect(saveButton(tester).onPressed, isNull);

      await tester.enterText(
        find.widgetWithText(TextField, 'Nama gunung baru'),
        'Gunung Sumbing',
      );
      await tester.pump();
      expect(saveButton(tester).onPressed, isNotNull);
    });

    testWidgets('pilih gunung yang sudah ada', (tester) async {
      RouteChoice? choice;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  choice = await showModalBottomSheet<RouteChoice>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => const ImportRouteSheet(
                      mountainNames: ['Gunung Merbabu'],
                      initialMountain: 'Gunung Merbabu',
                      initialRouteName: 'Jalur Selo',
                    ),
                  );
                },
                child: const Text('buka'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('buka'));
      await tester.pumpAndSettle();

      // Gunung sudah terpilih, kolom gunung baru tidak tampil.
      expect(find.widgetWithText(TextField, 'Nama gunung baru'), findsNothing);
      await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
      await tester.pumpAndSettle();

      expect(choice!.mountainName, 'Gunung Merbabu');
      expect(choice!.routeName, 'Jalur Selo');
    });
  });

  testWidgets('Beranda tanpa jalur: ajakan impor GPX', (tester) async {
    catalog.database = MemoryRouteDatabase();
    await catalog.load();

    await tester.pumpWidget(
      HikeNavApp(
        home: Scaffold(body: HomeScreen(onFindTrail: () {})),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Belum ada jalur'), findsOneWidget);
    expect(find.text('Impor GPX'), findsWidgets);
    expect(find.text('Cari jalur'), findsOneWidget);
  });
}
