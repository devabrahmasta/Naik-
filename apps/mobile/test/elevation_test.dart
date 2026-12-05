import 'dart:typed_data';
import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:geo_core/geo_core.dart';
import 'package:hikenav_mobile/features/elevation/elevation_screen.dart';
import 'package:hikenav_mobile/features/elevation/elevation_sources.dart';
import 'package:hikenav_mobile/features/map/offline_package.dart';
import 'package:hikenav_mobile/features/map/package_catalog.dart';
import 'package:hikenav_mobile/features/route/catalog.dart';
import 'package:hikenav_mobile/main.dart';

/// Jalur lurus ke utara sepanjang ±[km] km, naik [rise] m per titik (tiap ±111 m).
Trail straightTrail({double km = 2.5, double? rise = 10}) {
  final n = (km * 1000 / 111.2).round() + 1;
  return Trail(
    id: 1,
    name: 'Jalur Uji',
    mountainName: 'Gunung Uji',
    importedAt: DateTime(2026, 12, 1),
    points: [
      for (var i = 0; i < n; i++)
        GeoPoint(
          -7.5 + i * 0.001,
          110.4,
          rise == null ? null : 1500 + i * rise,
        ),
    ],
  );
}

/// Tile SRTM 1201×1201 berisi satu nilai ketinggian.
List<int> flatTile(int meters) {
  final data = ByteData(1201 * 1201 * 2);
  for (var i = 0; i < 1201 * 1201; i++) {
    data.setInt16(i * 2, meters); // SRTM big-endian
  }
  return data.buffer.asUint8List();
}

/// Ketinggian naik 100 m per 0,01° ke utara.
class SlopeProvider implements ElevationProvider {
  @override
  double? elevationAt(double latitude, double longitude) =>
      1000 + (latitude + 7.5) * 10000;
}

void main() {
  test('nama berkas SRTM jadi sudut tile', () {
    expect(hgtTileCorner('S08E110.hgt'), (south: -8.0, west: 110.0));
    expect(hgtTileCorner('n07w001.HGT'), (south: 7.0, west: -1.0));
    expect(hgtTileCorner('elevation.hgt'), isNull);
  });

  test('SrtmTiles membaca tile yang cocok, melewati yang salah', () {
    final tiles = SrtmTiles.fromFiles({
      'S08E110.hgt': flatTile(2000),
      'S09E110.hgt': [1, 2, 3], // ukuran salah
    })!;
    expect(tiles.tiles.length, 1);
    expect(tiles.elevationAt(-7.5, 110.4), 2000);
    expect(tiles.elevationAt(-6.5, 110.4), isNull); // di luar tile
  });

  test('GpxElevation interpolasi lurus di antara titik GPX', () {
    final gpx = GpxElevation(const [
      GeoPoint(0, 0, 100),
      GeoPoint(0.01, 0, 200),
      GeoPoint(0.02, 0, 150),
    ]);
    expect(gpx.elevationAt(0.002, 0), closeTo(120, 0.01));
    expect(gpx.elevationAt(0.015, 0), closeTo(175, 0.01));
    expect(gpx.elevationAt(-0.01, 0), 100); // sebelum awal: tinggi awal
    expect(GpxElevation(const [GeoPoint(0, 0)]).isEmpty, isTrue);
  });

  test('ETA dibagi per kilometer, total sama dengan estimasi profil', () {
    final result = buildProfile(straightTrail(), SlopeProvider());
    expect(result.fromSrtm, isTrue);
    final profile = result.profile!;
    final sections = etaSections(profile);

    expect(sections.length, 3); // 1 km + 1 km + sisa ±0,5 km
    expect(sections.first.startKm, 0);
    expect(sections.first.endKm, closeTo(1.0, 0.04));
    final total = sections.fold<double>(0, (sum, s) => sum + s.seconds);
    expect(total, closeTo(profile.estimatedTimeSeconds, 1));
    // Rute terus naik: tidak ada turunan.
    expect(sections.every((s) => s.descentMeters == 0), isTrue);
  });

  test('tanpa SRTM: profil dari GPX; GPX tanpa ele: tidak ada profil', () {
    final withEle = buildProfile(straightTrail(), null);
    expect(withEle.fromSrtm, isFalse);
    expect(withEle.profile, isNotNull);

    final noEle = buildProfile(straightTrail(rise: null), null);
    expect(noEle.profile, isNull);
  });

  test('format ETA', () {
    expect(formatEta(900), '15 mnt');
    expect(formatEta(7200), '2 j');
    expect(formatEta(8100), '2 j 15 mnt');
  });

  group('Layar profil elevasi', () {
    setUp(() {
      // Layar tinggi supaya seluruh isi ListView ikut dibangun.
      final view =
          TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
      view.physicalSize = const Size(400 * 3, 2400 * 3);
      view.devicePixelRatio = 3;
    });
    tearDown(() => packageCatalog.packages = []);

    Future<void> show(
      WidgetTester tester,
      Trail trail,
      ElevationProvider? srtm,
    ) async {
      await tester.pumpWidget(
        HikeNavApp(
          home: ElevationScreen(trail: trail, loadSrtm: (_) async => srtm),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('belum ada paket: tanpa tawaran unduh, profil dari GPX', (
      tester,
    ) async {
      await show(tester, straightTrail(), null);
      expect(find.text('Data ketinggian SRTM belum diunduh'), findsNothing);
      expect(find.text('Unduh paket'), findsNothing);
      expect(find.text('Sumber: ketinggian di berkas GPX'), findsOneWidget);
      expect(find.text('Estimasi waktu (Tobler)'), findsOneWidget);
    });

    testWidgets('paket area tersedia: kartu SRTM menawarkan unduh', (
      tester,
    ) async {
      packageCatalog.packages = [
        AreaPackage(
          manifest: const OfflinePackageManifest(
            packageId: 'uji',
            routeId: 'uji',
            areaName: 'Area uji',
            version: 1,
            estimatedBytes: 1000,
            files: [
              OfflinePackageFile(
                name: 'map.mbtiles',
                type: 'mbtiles',
                sizeBytes: 1000,
                url: 'https://contoh.test/map.mbtiles',
              ),
            ],
          ),
          west: -180,
          south: -90,
          east: 180,
          north: 90,
        ),
      ];
      await show(tester, straightTrail(), null);
      expect(find.text('Data ketinggian SRTM belum diunduh'), findsOneWidget);
      expect(find.text('Unduh paket'), findsOneWidget);
    });

    testWidgets('GPX tanpa ketinggian dan tanpa SRTM: profil tidak tampil', (
      tester,
    ) async {
      await show(tester, straightTrail(rise: null), null);
      expect(find.textContaining('tidak berisi ketinggian'), findsOneWidget);
      expect(find.text('Estimasi waktu (Tobler)'), findsNothing);
    });

    testWidgets('dengan SRTM: tanpa peringatan, naik/turun/min/max tampil', (
      tester,
    ) async {
      await show(tester, straightTrail(), SlopeProvider());
      expect(find.text('Data ketinggian SRTM belum diunduh'), findsNothing);
      expect(find.text('Sumber: SRTM 1″'), findsOneWidget);
      expect(find.text('Total naik'), findsOneWidget);
      expect(find.text('Total turun'), findsOneWidget);
      expect(find.text('Terendah'), findsOneWidget);
      expect(find.text('Tertinggi'), findsOneWidget);
      expect(find.text('Estimasi per kilometer'), findsOneWidget);
    });
  });

  test('GPX menanjak rata: ETA Tobler sesuai lereng, tidak bertangga', () {
    // 3 km ke utara, naik 13,3 m tiap 50 m (lereng ±0,266).
    final points = [
      for (var i = 0; i <= 60; i++)
        GeoPoint(-7.48 + i * 0.00045, 110.43, 1500 + i * 13.3),
    ];
    final trail = Trail(
      id: 1,
      name: 'Uji',
      mountainName: 'Gunung Uji',
      importedAt: DateTime(2026, 12, 5),
      points: points,
    );
    final sections = etaSections(buildProfile(trail, null).profile!);
    // Tobler: 6·e^(-3,5·|0,266+0,05|) ≈ 1,99 km/jam -> ±30 menit per km.
    expect(sections.first.seconds / 60, closeTo(30, 2));
  });
}
