import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geo_core/geo_core.dart';
import 'package:hikenav_mobile/core/platform/gnss_channel.dart';
import 'package:hikenav_mobile/features/explore/catalog.dart';
import 'package:hikenav_mobile/features/explore/mountain_detail_screen.dart';
import 'package:hikenav_mobile/features/explore/trail_detail_screen.dart';
import 'package:hikenav_mobile/features/gnss/gnss_service.dart';
import 'package:hikenav_mobile/features/history/history_screen.dart';
import 'package:hikenav_mobile/features/history/summary_screen.dart';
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

void main() {
  setUp(() {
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

    await tester.pumpWidget(app(StartGate(gnssService: service)));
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

    await tester.pumpWidget(app(StartGate(gnssService: service)));
    await tester.pumpAndSettle();

    expect(find.byType(AppShell), findsOneWidget);
    expect(find.text('Halo, Pendaki'), findsOneWidget);
  });

  testWidgets('bottom nav membuka kelima tab', (tester) async {
    await tester.pumpWidget(app(AppShell(loadHistory: () async => [])));
    await tester.pumpAndSettle();

    expect(find.text('Halo, Pendaki'), findsOneWidget);

    await tester.tap(find.text('Unduhan'));
    await tester.pumpAndSettle();
    expect(
      find.text('Paket peta dan elevasi per jalur untuk dipakai offline.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Jelajah'));
    await tester.pumpAndSettle();
    expect(find.text('Cari gunung atau jalur'), findsWidgets);

    await tester.tap(find.text('Riwayat'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Belum ada pendakian'), findsOneWidget);

    await tester.tap(find.text('Pengaturan'));
    await tester.pumpAndSettle();
    expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
  });

  testWidgets('Beranda -> Gunung Merbabu -> Jalur Selo', (tester) async {
    await tester.pumpWidget(app(AppShell(loadHistory: () async => [])));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Lihat jalur'));
    await tester.pumpAndSettle();
    expect(find.byType(MountainDetailScreen), findsOneWidget);
    expect(find.text('Pilih jalur'), findsOneWidget);

    await tester.tap(find.text('Jalur Selo'));
    await tester.pumpAndSettle();
    expect(find.byType(TrailDetailScreen), findsOneWidget);
    expect(find.text('Mulai'), findsOneWidget);
    expect(find.textContaining('Unduh paket'), findsOneWidget);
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

  testWidgets('Persiapan: tanpa fix akurat, Mulai meminta konfirmasi', (
    tester,
  ) async {
    final fixes = StreamController<GnssFix>.broadcast();
    final service = GnssService(
      mode: GnssSourceMode.hardware,
      nativeStateReader: () async =>
          const GnssNativeState(hasPermission: true, isGpsEnabled: true),
      customFixStream: fixes.stream,
    );
    addTearDown(fixes.close);
    addTearDown(service.dispose);

    await tester.pumpWidget(
      app(
        PrepareScreen(
          trail: mountains.first.trails.first,
          gnssService: service,
          packageReady: () async => true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Mencari satelit'), findsOneWidget);
    expect(find.text('Siap offline'), findsOneWidget);

    await tester.tap(find.text('Mulai pendakian'));
    await tester.pumpAndSettle();
    expect(find.text('GPS belum akurat'), findsOneWidget);
    await tester.tap(find.text('Tunggu'));
    await tester.pumpAndSettle();

    fixes.add(fixAt(0));
    await tester.pumpAndSettle();
    expect(find.text('GPS siap'), findsOneWidget);
  });

  testWidgets('Navigasi: rekaman mulai otomatis, Akhiri membuka Ringkasan', (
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
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Jeda'), findsOneWidget);
    expect(find.text('Kompas'), findsOneWidget);
    expect(find.text('Tandai titik'), findsOneWidget);

    await tester.tap(find.text('Akhiri'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Akhiri'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(SummaryScreen), findsOneWidget);
    expect(find.text('Pendakian selesai'), findsOneWidget);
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
  });
}
