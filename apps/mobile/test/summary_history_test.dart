import 'dart:io';
import 'dart:typed_data';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geo_core/geo_core.dart';
import 'package:hikenav_mobile/core/theme/app_theme.dart';
import 'package:hikenav_mobile/features/elevation/elevation_chart.dart';
import 'package:hikenav_mobile/features/tracking/history_screen.dart';
import 'package:hikenav_mobile/features/tracking/session_assets.dart';
import 'package:hikenav_mobile/features/tracking/summary_screen.dart';
import 'package:hikenav_mobile/features/tracking/tracking_models.dart';
import 'package:hikenav_mobile/features/waypoint/waypoint_store.dart';

class _SlopeSrtm implements ElevationProvider {
  @override
  double? elevationAt(double latitude, double longitude) =>
      2000 + (latitude + 7.49) * 10000;
}

List<int> _flatHgtTile(int meters) {
  final data = ByteData(1201 * 1201 * 2);
  for (var i = 0; i < 1201 * 1201; i++) {
    data.setInt16(i * 2, meters);
  }
  return data.buffer.asUint8List();
}

TrackingSessionSnapshot _sampleSession({bool withPoints = true}) {
  final start = DateTime(2026, 12, 1, 6, 0);
  final end = DateTime(2026, 12, 1, 10, 0);
  final points = withPoints
      ? [
          for (var i = 0; i < 6; i++)
            RecordedTrackPoint(
              point: GeoPoint(
                -7.49 + i * 0.001,
                110.44,
                1800.0 + i * 15,
                start.add(Duration(minutes: i * 10)),
              ),
              recordedAt: start.add(Duration(minutes: i * 10)),
            ),
        ]
      : const <RecordedTrackPoint>[];

  return TrackingSessionSnapshot(
    id: 'sesi-12',
    routeName: 'Merbabu via Selo',
    status: TrackingStatus.completed,
    startedAt: start,
    endedAt: end,
    accumulatedMovingMs: 3 * 3600 * 1000,
    distanceMeters: 4250,
    totalAscentMeters: 320,
    totalDescentMeters: 45,
    trackPoints: points,
    fixLogs: [
      if (withPoints)
        for (var i = 0; i < 6; i++)
          LogRow(
            GnssFix(
              latitude: -7.49 + i * 0.001,
              longitude: 110.44,
              altitude: 1800.0 + i * 15,
              accuracy: 8,
              speed: 1.1,
              bearing: 0,
              satellitesUsed: 9,
              satellitesVisible: 12,
              timestamp: start.add(Duration(minutes: i * 10)),
            ),
            true,
          ),
    ],
  );
}

Widget _app(Widget home) => MaterialApp(theme: AppTheme.light(), home: home);

void main() {
  test('filterSessionWaypoints hanya mengambil waypoint dalam rentang sesi', () {
    final session = _sampleSession();
    final inside = Waypoint(
      'Pos 2',
      -7.488,
      110.44,
      1950,
      DateTime(2026, 12, 1, 7, 15),
    );
    final tooEarly = Waypoint(
      'Sesi Lama',
      -7.490,
      110.44,
      1800,
      DateTime(2026, 11, 30, 12, 0),
    );
    final tooLate = Waypoint(
      'Sesi Baru',
      -7.485,
      110.44,
      2100,
      DateTime(2026, 12, 2, 8, 0),
    );

    final filtered = filterSessionWaypoints(session, [
      tooEarly,
      inside,
      tooLate,
    ]);
    expect(filtered.map((w) => w.name), ['Pos 2']);
  });

  test('loadSessionAssets membaca .hgt lokal dan menyaring waypoint', () async {
    final temp = await Directory.systemTemp.createTemp('hikenav_us12_');
    addTearDown(() => temp.delete(recursive: true));

    final pkgDir = Directory('${temp.path}/packages/merbabu-v1/v1');
    await pkgDir.create(recursive: true);
    await File('${pkgDir.path}/S08E110.hgt').writeAsBytes(_flatHgtTile(2450));

    final store = WaypointStore();
    store.add(
      Waypoint('Pos 1', -7.489, 110.44, 1820, DateTime(2026, 12, 1, 6, 30)),
    );
    store.add(
      Waypoint('Luar Sesi', -7.480, 110.44, 2200, DateTime(2026, 12, 3, 9, 0)),
    );

    final assets = await loadSessionAssets(
      _sampleSession(),
      store: store,
      documentsDirectory: temp,
    );

    expect(assets.elevation.fromSrtm, isTrue);
    expect(assets.elevation.profile?.minimumElevationMeters, 2450);
    expect(assets.waypoints.map((w) => w.name), ['Pos 1']);
  });

  testWidgets(
    'SummaryScreen menampilkan peta jejak, profil SRTM, dan waypoint sesi',
    (tester) async {
      final session = _sampleSession();
      final points = sessionTrackGeoPoints(session);
      final profile = buildSessionProfile(
        session.routeName!,
        points,
        _SlopeSrtm(),
      );
      final wp = Waypoint(
        'Pos 2 Banyuanyar',
        -7.487,
        110.44,
        2050,
        DateTime(2026, 12, 1, 7, 30),
      );

      await tester.pumpWidget(
        _app(
          SummaryScreen(
            session: session,
            loadAssets: (_) async => SummarySessionAssets(
              mbtilesPath: null,
              elevation: profile,
              waypoints: [wp],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Peta jejak aktual'), findsOneWidget);
      expect(find.byType(FlutterMap), findsOneWidget);
      expect(find.byType(PolylineLayer), findsOneWidget);
      expect(find.text('Peta offline belum diunduh'), findsOneWidget);
      expect(find.byType(TileLayer), findsNothing);

      expect(find.byType(ElevationChart), findsOneWidget);
      expect(find.textContaining('Sumber: SRTM 1″'), findsOneWidget);

      expect(find.text('Titik ditandai (1)'), findsOneWidget);
      expect(find.text('Pos 2 Banyuanyar'), findsOneWidget);
      expect(find.textContaining('2050 mdpl'), findsOneWidget);
    },
  );

  testWidgets(
    'SummaryScreen fallback ke elevasi GNSS saat SRTM belum tersedia dan tampilkan status kosong waypoint/peta',
    (tester) async {
      final session = _sampleSession();
      final points = sessionTrackGeoPoints(session);
      final gnssProfile = buildSessionProfile(session.routeName!, points, null);

      await tester.pumpWidget(
        _app(
          SummaryScreen(
            session: session,
            loadAssets: (_) async => SummarySessionAssets(
              mbtilesPath: null,
              elevation: gnssProfile,
              waypoints: const [],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(ElevationChart), findsOneWidget);
      expect(
        find.textContaining('Sumber: elevasi GNSS (paket SRTM belum diunduh)'),
        findsOneWidget,
      );
      expect(find.text('320 m'), findsOneWidget);
      expect(find.text('45 m'), findsOneWidget);
      expect(
        find.text('Belum ada titik yang ditandai pada pendakian ini.'),
        findsOneWidget,
      );

      // Sesi kosong tanpa titik GPS menampilkan empty state peta.
      final emptySession = _sampleSession(withPoints: false);
      await tester.pumpWidget(
        _app(
          SummaryScreen(
            session: emptySession,
            loadAssets: (_) async => SummarySessionAssets(
              elevation: buildSessionProfile('Kosong', const [], null),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Belum cukup titik jejak untuk menampilkan peta.'),
        findsOneWidget,
      );
    },
  );

  testWidgets('HistoryScreen membuka SummaryScreen dengan peta & waypoint', (
    tester,
  ) async {
    final session = _sampleSession();
    await tester.pumpWidget(
      _app(Scaffold(body: HistoryScreen(load: () async => [session]))),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Merbabu via Selo'));
    await tester.pumpAndSettle();

    expect(find.byType(SummaryScreen), findsOneWidget);
    expect(find.text('Peta jejak aktual'), findsOneWidget);
    expect(find.text('Profil elevasi'), findsOneWidget);
    expect(find.text('Titik ditandai'), findsOneWidget);
  });
}
