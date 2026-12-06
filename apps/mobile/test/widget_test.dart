import 'dart:async';
import 'dart:convert';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geo_core/geo_core.dart';
import 'package:hikenav_mobile/core/database/route_database.dart';
import 'package:hikenav_mobile/core/platform/gnss_channel.dart';
import 'package:hikenav_mobile/core/simulation/sim_joystick.dart';
import 'package:hikenav_mobile/core/simulation/simulation.dart';
import 'package:hikenav_mobile/core/theme/app_theme.dart';
import 'package:hikenav_mobile/features/route/catalog.dart';
import 'package:hikenav_mobile/features/explore/explore_screen.dart';
import 'package:hikenav_mobile/features/explore/mountain_detail_screen.dart';
import 'package:hikenav_mobile/features/explore/team_trails.dart';
import 'package:hikenav_mobile/features/explore/trail_detail_screen.dart';
import 'package:hikenav_mobile/features/gnss/gnss_service.dart';
import 'package:hikenav_mobile/features/map/package_catalog.dart';
import 'package:hikenav_mobile/features/tracking/history_screen.dart';
import 'package:hikenav_mobile/features/tracking/summary_screen.dart';
import 'package:hikenav_mobile/features/navigation/navigation_screen.dart';
import 'package:hikenav_mobile/features/navigation/prepare_screen.dart';
import 'package:hikenav_mobile/features/onboarding/location_permission_screen.dart';
import 'package:hikenav_mobile/features/settings/settings_screen.dart';
import 'package:hikenav_mobile/features/shell/app_shell.dart';
import 'package:hikenav_mobile/features/tracking/tracking_models.dart';
import 'package:hikenav_mobile/features/tracking/tracking_storage.dart';
import 'package:hikenav_mobile/main.dart';

GnssFix fixAt(int second, {double accuracy = 8}) => GnssFix(
  latitude: -7.4532 + second * 0.0001,
  longitude: 110.4385,
  altitude: 2600.0 + second,
  accuracy: accuracy,
  speed: 1,
  bearing: 0,
  satellitesUsed: 9,
  satellitesVisible: 12,
  timestamp: DateTime(2026, 11, 29, 8, 0, second),
);

TrackingSessionSnapshot sampleHike() => TrackingSessionSnapshot(
  id: 'tes-1',
  routeName: 'Merbabu via Jalur Selo',
  status: TrackingStatus.completed,
  startedAt: DateTime(2026, 11, 20, 6, 0),
  endedAt: DateTime(2026, 11, 20, 12, 0),
  accumulatedMovingMs: 5 * 3600 * 1000,
  distanceMeters: 9200,
  totalAscentMeters: 1300,
  totalDescentMeters: 40,
  fixLogs: [for (var i = 0; i < 3; i++) LogRow(fixAt(i * 2), true)],
);

/// GPX kecil: [n] titik ke utara dari ([lat], [lon]), naik 10 m tiap titik.
String sampleGpx(double lat, double lon, {int n = 5}) {
  final points = [
    for (var i = 0; i < n; i++)
      '<trkpt lat="${lat + i * 0.001}" lon="$lon"><ele>${1800 + i * 10}</ele></trkpt>',
  ].join();
  return '<?xml version="1.0"?><gpx version="1.1" creator="tes">'
      '<trk><trkseg>$points</trkseg></trk></gpx>';
}

/// catalog.json berisi paket Merbabu + satu jalur terverifikasi tim.
String merbabuCatalogJson() => jsonEncode({
  'packages': [
    {
      'packageId': 'merbabu',
      'routeId': 'merbabu',
      'areaName': 'Gunung Merbabu',
      'version': 1,
      'estimatedBytes': 44000000,
      'bounds': [110.38, -7.50, 110.48, -7.40],
      'files': [
        {
          'name': 'map.mbtiles',
          'type': 'mbtiles',
          'sizeBytes': 44000000,
          'url': 'https://github.com/tim/rilis/map.mbtiles',
        },
      ],
      'trails': [
        {
          'trailId': 'merbabu-suwanting',
          'mountainName': 'Gunung Merbabu',
          'name': 'Via Suwanting',
          'sizeBytes': 16574,
          'sha256': 'a' * 64,
          'url': 'https://github.com/tim/rilis/merbabu-suwanting.gpx',
        },
      ],
    },
  ],
});

/// Katalog lokal berisi dua gunung hasil "impor" (database di memori).
Future<void> seedCatalog() async {
  final db = MemoryRouteDatabase();
  await db.insertRoute(
    mountainName: 'Gunung Merbabu',
    name: 'Jalur Selo',
    gpx: sampleGpx(-7.49, 110.44),
    importedAt: DateTime(2026, 12, 1),
  );
  await db.insertRoute(
    mountainName: 'Gunung Sindoro',
    name: 'Jalur Kledung',
    gpx: sampleGpx(-7.30, 109.99),
    importedAt: DateTime(2026, 12, 2),
  );
  catalog.database = db;
  await catalog.load();
}

void main() {
  setUp(() async {
    await seedCatalog();
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = const Size(390 * 3, 844 * 3);
    view.devicePixelRatio = 3;
  });

  Widget app(Widget home) => HikeNavApp(home: home);

  testWidgets('tanpa izin lokasi, aplikasi dibuka di layar 01 Izin', (
    tester,
  ) async {
    final service = GnssService(
      mode: GnssSourceMode.hardware,
      nativeStateReader: () async =>
          const GnssNativeState(hasPermission: false, isGpsEnabled: true),
    );
    addTearDown(service.dispose);

    await tester.pumpWidget(
      app(StartGate(gnssService: service, checkNotification: () async => true)),
    );
    await tester.pumpAndSettle();

    expect(find.byType(LocationPermissionScreen), findsOneWidget);
  });

  testWidgets('dengan izin lokasi, aplikasi langsung ke Beranda', (
    tester,
  ) async {
    final service = GnssService(
      mode: GnssSourceMode.hardware,
      nativeStateReader: () async =>
          const GnssNativeState(hasPermission: true, isGpsEnabled: true),
    );
    addTearDown(service.dispose);

    await tester.pumpWidget(
      app(StartGate(gnssService: service, checkNotification: () async => true)),
    );
    // Riwayat (tab tersembunyi) memuat dari berkas, jadi spinner-nya tidak
    // pernah berhenti di tes; cukup beberapa frame, bukan pumpAndSettle.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(AppShell), findsOneWidget);
    expect(find.text('Halo, Pendaki'), findsOneWidget);
  });

  testWidgets('bottom nav 4 tab, Paket offline ada di Pengaturan', (
    tester,
  ) async {
    await tester.pumpWidget(app(AppShell(loadHistory: () async => [])));
    await tester.pumpAndSettle();

    expect(find.byType(NavigationDestination), findsNWidgets(4));
    expect(find.text('Unduhan'), findsNothing);
    expect(find.text('Halo, Pendaki'), findsOneWidget);

    await tester.tap(find.text('Jelajah'));
    await tester.pumpAndSettle();
    expect(find.text('Cari gunung atau jalur'), findsWidgets);

    await tester.tap(find.text('Riwayat'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Belum ada pendakian'), findsOneWidget);

    await tester.tap(find.text('Pengaturan'));
    await tester.pumpAndSettle();
    expect(find.text('Mode simulasi'), findsOneWidget);

    await tester.tap(find.text('Paket offline'));
    await tester.pumpAndSettle();
    expect(find.byType(DownloadsScreen), findsOneWidget);
    await tester.tap(find.text('Jalur Selo'));
    await tester.pumpAndSettle();
    expect(find.text('Paket belum tersedia'), findsOneWidget);
  });

  testWidgets('Beranda: tombol cari jalur lain, tanpa kolom cari', (
    tester,
  ) async {
    await tester.pumpWidget(app(AppShell(loadHistory: () async => [])));
    await tester.pumpAndSettle();

    expect(find.text('Cari jalur pendakian'), findsOneWidget);
    expect(find.text('Cari gunung atau jalur'), findsNothing);
  });

  testWidgets('Beranda -> Gunung Merbabu -> Jalur Selo', (tester) async {
    await tester.pumpWidget(app(AppShell(loadHistory: () async => [])));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Gunung Merbabu'));
    await tester.pumpAndSettle();
    expect(find.byType(MountainDetailScreen), findsOneWidget);
    expect(find.text('Pilih jalur'), findsOneWidget);

    await tester.tap(find.text('Jalur Selo'));
    await tester.pumpAndSettle();
    expect(find.byType(TrailDetailScreen), findsOneWidget);
    expect(find.text('Mulai'), findsOneWidget);
    // Belum ada paket untuk area ini: tidak ditawari unduhan.
    expect(find.text('Paket offline'), findsNothing);
    expect(
      find.textContaining('Peta offline untuk area ini belum tersedia'),
      findsOneWidget,
    );
  });

  testWidgets('Jelajah: hanya Jalur saya + kartu impor', (tester) async {
    packageCatalog.packages = parsePackageCatalog(merbabuCatalogJson());
    addTearDown(() => packageCatalog.packages = []);

    await tester.pumpWidget(app(AppShell(loadHistory: () async => [])));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Jelajah'));
    await tester.pumpAndSettle();

    expect(find.text('Jalur saya'), findsOneWidget);
    expect(find.text('Gunungnya belum ada?'), findsOneWidget);
    expect(find.text('Jalur terverifikasi'), findsNothing);
  });

  testWidgets('Jelajah: pencarian menyaring gunung', (tester) async {
    await tester.pumpWidget(app(AppShell(loadHistory: () async => [])));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Jelajah'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'sindoro');
    await tester.pumpAndSettle();

    expect(find.text('Gunung Sindoro'), findsOneWidget);
    expect(find.text('Gunung Sumbing'), findsNothing);
  });

  testWidgets('Beranda -> Cari jalur pendakian -> sheet unduh jalur', (
    tester,
  ) async {
    packageCatalog.packages = parsePackageCatalog(merbabuCatalogJson());
    addTearDown(() => packageCatalog.packages = []);

    await tester.pumpWidget(app(AppShell(loadHistory: () async => [])));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cari jalur pendakian'));
    await tester.pumpAndSettle();
    expect(find.byType(VerifiedTrailsScreen), findsOneWidget);

    expect(find.text('Jalur terverifikasi'), findsOneWidget);
    await tester.tap(find.text('Via Suwanting'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Unduh untuk offline'), findsOneWidget);
    expect(find.text('Batalkan'), findsNothing);
  });

  testWidgets(
    'Persiapan: Mulai baru aktif setelah semua butir termasuk peta tercentang',
    (tester) async {
      final fixes = StreamController<GnssFix>.broadcast();
      final service = GnssService(
        mode: GnssSourceMode.hardware,
        nativeStateReader: () async =>
            const GnssNativeState(hasPermission: true, isGpsEnabled: true),
        customFixStream: fixes.stream,
      );
      addTearDown(fixes.close);
      addTearDown(service.dispose);

      // Area punya paket tapi belum diunduh: Peta tidak tercentang, Mulai mati.
      packageCatalog.packages = parsePackageCatalog(merbabuCatalogJson());
      addTearDown(() => packageCatalog.packages = []);
      await tester.pumpWidget(
        app(
          PrepareScreen(
            trail: catalog.mountainNamed('Gunung Merbabu')!.trails.first,
            gnssService: service,
            findMap: (_) async => null,
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('Mencari satelit…'), findsOneWidget);
      expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
      expect(find.text('Lengkapi daftar periksa (0/4)'), findsOneWidget);

      fixes.add(fixAt(0));
      await tester.pump();
      await tester.ensureVisible(find.byType(Checkbox).first);
      await tester.tap(find.byType(Checkbox).first);
      await tester.ensureVisible(find.byType(Checkbox).last);
      await tester.tap(find.byType(Checkbox).last);
      await tester.pump();
      expect(find.text('Lengkapi daftar periksa (3/4)'), findsOneWidget);
      expect(find.text('Mulai pendakian'), findsNothing);

      // Dengan peta offline siap, keempat butir lengkap dan Mulai pendakian aktif.
      final fixes2 = StreamController<GnssFix>.broadcast();
      final service2 = GnssService(
        mode: GnssSourceMode.hardware,
        nativeStateReader: () async =>
            const GnssNativeState(hasPermission: true, isGpsEnabled: true),
        customFixStream: fixes2.stream,
      );
      addTearDown(fixes2.close);
      addTearDown(service2.dispose);

      await tester.pumpWidget(
        app(
          PrepareScreen(
            key: const ValueKey('with-map'),
            trail: catalog.mountainNamed('Gunung Merbabu')!.trails.first,
            gnssService: service2,
            findMap: (_) async => '/tmp/merbabu/map.mbtiles',
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      fixes2.add(fixAt(1));
      await tester.pump();
      await tester.ensureVisible(find.byType(Checkbox).first);
      await tester.tap(find.byType(Checkbox).first);
      await tester.ensureVisible(find.byType(Checkbox).last);
      await tester.tap(find.byType(Checkbox).last);
      await tester.pump();
      expect(find.text('Mulai pendakian'), findsOneWidget);
    },
  );

  testWidgets('Navigasi: rekaman mulai otomatis, Akhiri lewat sheet merah', (
    tester,
  ) async {
    final service = GnssService(mode: GnssSourceMode.replay);
    addTearDown(service.dispose);

    await tester.pumpWidget(
      app(
        NavigationScreen(
          routeName: 'Merbabu via Jalur Selo',
          gnssService: service,
          storage: InMemoryTrackingStorage(),
          manageService: false,
          recordLog: false,
          findMap: (_) async => null,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    // Sheet kecil: 3 angka + [Jeda][Tandai titik]; Akhiri belum tampil.
    expect(find.text('Jeda'), findsOneWidget);
    expect(find.text('Tandai titik'), findsOneWidget);
    expect(find.text('Akhiri'), findsNothing);
    expect(find.text('Waktu bergerak'), findsOneWidget);
    expect(find.text('Kompas'), findsOneWidget); // di bagian sheet yang ditarik
    expect(find.text('Titik tersimpan'), findsOneWidget);
    expect(find.text('Impor rute GPX'), findsNothing); // impor di Beranda

    await tester.tap(find.text('Jeda'));
    await tester.pump();
    await tester.pump();
    await tester.ensureVisible(find.text('Akhiri'));
    await tester.tap(find.text('Akhiri'));
    await tester.pumpAndSettle();
    expect(find.text('Akhiri rekaman jalur?'), findsOneWidget);
    final confirm = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.widgetWithText(FilledButton, 'Akhiri'),
    );
    expect(
      tester.widget<FilledButton>(confirm).style!.backgroundColor!.resolve({}),
      AppColors.danger,
    );
    await tester.tap(confirm);
    await tester.pumpAndSettle();

    expect(find.byType(SummaryScreen), findsOneWidget);
    expect(find.text('Pendakian selesai'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('Riwayat -> Ringkasan', (tester) async {
    await tester.pumpWidget(
      app(Scaffold(body: HistoryScreen(load: () async => [sampleHike()]))),
    );
    await tester.pumpAndSettle();

    expect(find.text('Merbabu via Jalur Selo'), findsOneWidget);
    await tester.tap(find.text('Merbabu via Jalur Selo'));
    await tester.pumpAndSettle();

    expect(find.text('Pendakian selesai'), findsOneWidget);
    expect(find.text('9.20 km'), findsOneWidget);
    expect(find.byType(CustomPaint), findsWidgets);
  });

  testWidgets('Ringkasan mengekspor CSV yang bisa dibaca lagi', (tester) async {
    String? savedName;
    String? savedText;
    await tester.pumpWidget(
      app(
        SummaryScreen(
          session: sampleHike(),
          save: (name, text) async {
            savedName = name;
            savedText = text;
            return true;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Ekspor CSV'));
    await tester.pumpAndSettle();

    expect(savedName, 'hikenav-tes-1.csv');
    expect(parseFixLogCsv(savedText!).length, 3);
    expect(find.text('Berkas tersimpan.'), findsOneWidget);
  });

  testWidgets('Pengaturan menampilkan atribusi foto', (tester) async {
    await tester.pumpWidget(app(const Scaffold(body: SettingsScreen())));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Foto'));
    await tester.pumpAndSettle();
    expect(find.text('Atribusi foto'), findsOneWidget);
    expect(find.byType(BottomSheet), findsOneWidget);
  });

  testWidgets(
    'SimJoystick menggeser ke atas memberi y > 0 dan lepas kembali (0, 0)',
    (tester) async {
      final calls = <(double, double)>[];
      await tester.pumpWidget(
        app(
          Scaffold(
            body: Center(
              child: SimJoystick(onChanged: (x, y) => calls.add((x, y))),
            ),
          ),
        ),
      );

      await tester.drag(find.byType(SimJoystick), const Offset(0, -30));
      await tester.pumpAndSettle();

      expect(calls.any((c) => c.$2 > 0), isTrue);
      expect(calls.last, (0.0, 0.0));
    },
  );

  testWidgets(
    'SimJoystick menggeser ke atas memberi y > 0 dan lepas kembali (0, 0)',
    (tester) async {
      final calls = <(double, double)>[];
      await tester.pumpWidget(
        app(
          Scaffold(
            body: Center(
              child: SimJoystick(onChanged: (x, y) => calls.add((x, y))),
            ),
          ),
        ),
      );

      await tester.drag(find.byType(SimJoystick), const Offset(0, -30));
      await tester.pumpAndSettle();

      expect(calls.any((c) => c.$2 > 0), isTrue);
      expect(calls.last, (0.0, 0.0));
    },
  );

  testWidgets(
    'PrepareScreen menampilkan pemilih jalur turun (PP / jalur lain)',
    (tester) async {
      final db = MemoryRouteDatabase();
      catalog.database = db;
      await db.insertRoute(
        mountainName: 'Merbabu',
        name: 'Via Selo',
        gpx: sampleGpx(-7.48, 110.45),
        importedAt: DateTime(2026, 12, 1),
      );
      await db.insertRoute(
        mountainName: 'Merbabu',
        name: 'Via Suwanting',
        gpx: sampleGpx(-7.47, 110.40),
        importedAt: DateTime(2026, 12, 2),
      );
      await catalog.load();

      final selo = catalog.allTrails.firstWhere((t) => t.name == 'Via Selo');
      final fixes = StreamController<GnssFix>.broadcast();
      final service = GnssService(
        mode: GnssSourceMode.replay,
        customFixStream: fixes.stream,
      );
      addTearDown(service.dispose);
      addTearDown(fixes.close);

      await tester.pumpWidget(
        app(
          PrepareScreen(
            trail: selo,
            gnssService: service,
            findMap: (_) async => null,
          ),
        ),
      );
      await tester.pump();
      fixes.add(fixAt(1));
      await tester.pumpAndSettle();

      expect(find.text('Jalur turun'), findsOneWidget);
      expect(
        find.text('Sama dengan jalur naik (Pulang-Pergi)'),
        findsOneWidget,
      );

      await tester.tap(find.text('Sama dengan jalur naik (Pulang-Pergi)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Via Suwanting'));
      await tester.pumpAndSettle();

      expect(find.text('Turun lewat Via Suwanting'), findsOneWidget);
    },
  );

  testWidgets(
    'NavigationScreen menampilkan jarak Pos/Puncak dan menyembunyikan ubah jalur saat turun >= 10%',
    (tester) async {
      final p0 = const GeoPoint(-7.4800, 110.4600, 1800);
      final plane = LocalPlane(originLat: p0.lat, originLon: p0.lon);
      final (latPos1, lonPos1) = plane.unproject(const LocalPoint(0, 400));
      final (latPeak, lonPeak) = plane.unproject(const LocalPoint(0, 1000));
      final (latDown15, lonDown15) = plane.unproject(const LocalPoint(0, 850));

      final trail = Trail(
        id: 1,
        name: 'Via Selo',
        mountainName: 'Merbabu',
        points: [p0, GeoPoint(latPeak, lonPeak, 3100)],
        checkpoints: [
          GpxCheckpoint(name: 'Pos 1', point: GeoPoint(latPos1, lonPos1, 2200)),
          GpxCheckpoint(
            name: 'Puncak',
            point: GeoPoint(latPeak, lonPeak, 3100),
          ),
        ],
        importedAt: DateTime(2026, 12, 6),
      );

      final fixes = StreamController<GnssFix>.broadcast();
      final service = GnssService(
        mode: GnssSourceMode.replay,
        customFixStream: fixes.stream,
      );
      addTearDown(service.dispose);
      addTearDown(fixes.close);

      await tester.pumpWidget(
        app(
          NavigationScreen(
            routeName: 'Merbabu via Selo',
            routePoints: trail.points,
            trail: trail,
            gnssService: service,
            storage: InMemoryTrackingStorage(),
            manageService: false,
            recordLog: false,
            findMap: (_) async => null,
          ),
        ),
      );
      await tester.pump();

      // Awal naik: target Pos 1 & Puncak tampil, tombol Turun: PP tampil.
      fixes.add(
        GnssFix(
          latitude: p0.lat,
          longitude: p0.lon,
          altitude: 1800,
          accuracy: 6,
          speed: 2,
          bearing: 0,
          satellitesUsed: 10,
          timestamp: DateTime(2026, 12, 6, 8, 0, 1),
        ),
      );
      await tester.pump();
      expect(find.textContaining('Pos 1'), findsOneWidget);
      expect(find.textContaining('Puncak'), findsWidgets);
      expect(find.text('Turun: PP'), findsOneWidget);

      // Tiba di puncak, lalu turun 15% (150 m dari puncak).
      fixes.add(
        GnssFix(
          latitude: latPeak,
          longitude: lonPeak,
          altitude: 3100,
          accuracy: 6,
          speed: 2,
          bearing: 0,
          satellitesUsed: 10,
          timestamp: DateTime(2026, 12, 6, 8, 0, 2),
        ),
      );
      await tester.pump();
      fixes.add(
        GnssFix(
          latitude: latDown15,
          longitude: lonDown15,
          altitude: 2900,
          accuracy: 6,
          speed: 2,
          bearing: 180,
          satellitesUsed: 10,
          timestamp: DateTime(2026, 12, 6, 8, 0, 3),
        ),
      );
      await tester.pump();

      // Tombol ubah jalur turun hilang saat progres >= 10%.
      expect(find.text('Turun: PP'), findsNothing);
    },
  );

  testWidgets('SimSpeedPill bisa expand jadi slider dan shrink lagi', (
    tester,
  ) async {
    simulationSpeedMps.value = 2.0;
    await tester.pumpWidget(
      app(const Scaffold(body: Center(child: SimSpeedPill()))),
    );

    expect(find.text('2 m/s'), findsOneWidget);
    expect(find.byType(Slider), findsNothing);

    await tester.tap(find.text('2 m/s'));
    await tester.pumpAndSettle();
    expect(find.byType(Slider), findsOneWidget);

    await tester.drag(find.byType(Slider), const Offset(100, 0));
    await tester.pumpAndSettle();
    expect(simulationSpeedMps.value, greaterThan(2.0));

    await tester.tap(find.byIcon(Icons.keyboard_arrow_down_rounded));
    await tester.pumpAndSettle();
    expect(find.byType(Slider), findsNothing);
    simulationSpeedMps.value = 2.0;
  });
}
