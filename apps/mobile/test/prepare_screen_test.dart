import 'dart:async';
import 'dart:convert';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geo_core/geo_core.dart';
import 'package:hikenav_mobile/core/platform/gnss_channel.dart';
import 'package:hikenav_mobile/core/simulation/simulation.dart';
import 'package:hikenav_mobile/core/theme/app_theme.dart';
import 'package:hikenav_mobile/features/gnss/gnss_service.dart';
import 'package:hikenav_mobile/features/map/package_catalog.dart';
import 'package:hikenav_mobile/features/navigation/prepare_screen.dart';
import 'package:hikenav_mobile/features/onboarding/safety_disclaimer.dart';
import 'package:hikenav_mobile/features/route/catalog.dart';

Trail _sampleTrail() => Trail(
  id: 1,
  name: 'Jalur Selo',
  mountainName: 'Gunung Merbabu',
  importedAt: DateTime(2026, 12, 1),
  points: const [GeoPoint(-7.49, 110.44, 1800), GeoPoint(-7.45, 110.44, 3142)],
);

GnssFix _goodFix() => GnssFix(
  latitude: -7.49,
  longitude: 110.44,
  altitude: 1800,
  accuracy: 8,
  speed: 1,
  bearing: 0,
  satellitesUsed: 9,
  satellitesVisible: 12,
  timestamp: DateTime(2026, 12, 1, 6, 0),
);

Widget _app(Widget home) => MaterialApp(theme: AppTheme.light(), home: home);

/// Paket area Merbabu yang menutupi [_sampleTrail] (belum diunduh).
void _useMerbabuPackage() {
  packageCatalog.packages = parsePackageCatalog(
    jsonEncode({
      'packages': [
        {
          'packageId': 'merbabu',
          'routeId': 'merbabu',
          'areaName': 'Gunung Merbabu',
          'version': 1,
          'estimatedBytes': 1000,
          'bounds': [110.38, -7.50, 110.48, -7.40],
          'files': [
            {
              'name': 'map.mbtiles',
              'type': 'mbtiles',
              'sizeBytes': 1000,
              'url': 'https://github.com/tim/rilis/map.mbtiles',
            },
          ],
        },
      ],
    }),
  );
}

void main() {
  tearDown(() {
    simulationMode.value = false;
    packageCatalog.packages = [];
  });

  testWidgets(
    'PrepareScreen tidak mencentang Peta dan memblokir Mulai saat peta belum diunduh',
    (tester) async {
      _useMerbabuPackage();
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
        _app(
          PrepareScreen(
            trail: _sampleTrail(),
            gnssService: service,
            findMap: (_) async => null,
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(
        find.text('Peta offline belum diunduh. Unduh paket sebelum mulai.'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_rounded), findsNothing);
      expect(find.text('Lengkapi daftar periksa (0/4)'), findsOneWidget);

      fixes.add(_goodFix());
      await tester.pump();
      await tester.pumpAndSettle();
      expect(find.text('Lengkapi daftar periksa (1/4)'), findsOneWidget);

      await tester.ensureVisible(find.byType(Checkbox).first);
      await tester.tap(find.byType(Checkbox).first);
      await tester.ensureVisible(find.byType(Checkbox).last);
      await tester.tap(find.byType(Checkbox).last);
      await tester.pumpAndSettle();

      expect(find.text('Lengkapi daftar periksa (3/4)'), findsOneWidget);
      expect(find.text('Mulai pendakian'), findsNothing);

      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Lengkapi daftar periksa (3/4)'),
      );
      expect(button.onPressed, isNull);
    },
  );

  testWidgets(
    'PrepareScreen tetap memblokir Mulai saat Mode simulasi jika peta offline belum ada',
    (tester) async {
      _useMerbabuPackage();
      simulationMode.value = true;

      await tester.pumpWidget(
        _app(PrepareScreen(trail: _sampleTrail(), findMap: (_) async => null)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Mode simulasi'), findsOneWidget);
      expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
      expect(find.text('Lengkapi daftar periksa (1/4)'), findsOneWidget);

      await tester.ensureVisible(find.byType(Checkbox).first);
      await tester.tap(find.byType(Checkbox).first);
      await tester.ensureVisible(find.byType(Checkbox).last);
      await tester.tap(find.byType(Checkbox).last);
      await tester.pumpAndSettle();

      expect(find.text('Lengkapi daftar periksa (3/4)'), findsOneWidget);
      expect(find.text('Mulai pendakian'), findsNothing);
    },
  );

  testWidgets(
    'PrepareScreen mengaktifkan Mulai pendakian setelah peta offline siap dan semua tercentang',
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

      await tester.pumpWidget(
        _app(
          PrepareScreen(
            trail: _sampleTrail(),
            gnssService: service,
            findMap: (_) async => '/tmp/merbabu/map.mbtiles',
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('Paket offline siap'), findsOneWidget);
      expect(find.byIcon(Icons.warning_amber_rounded), findsNothing);
      expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
      expect(find.text('Lengkapi daftar periksa (1/4)'), findsOneWidget);

      fixes.add(_goodFix());
      await tester.pump();
      await tester.pump();
      await tester.ensureVisible(find.byType(Checkbox).first);
      await tester.tap(find.byType(Checkbox).first);
      await tester.ensureVisible(find.byType(Checkbox).last);
      await tester.tap(find.byType(Checkbox).last);
      await tester.pumpAndSettle();

      expect(find.text('Mulai pendakian'), findsOneWidget);
      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Mulai pendakian'),
      );
      expect(button.onPressed, isNotNull);
    },
  );

  testWidgets(
    'PrepareScreen: area tanpa paket offline tetap bisa mulai di kanvas polos',
    (tester) async {
      simulationMode.value = true;

      await tester.pumpWidget(
        _app(PrepareScreen(trail: _sampleTrail(), findMap: (_) async => null)),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Tanpa peta offline: navigasi di kanvas polos'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.warning_amber_rounded), findsNothing);

      await tester.ensureVisible(find.byType(Checkbox).first);
      await tester.tap(find.byType(Checkbox).first);
      await tester.ensureVisible(find.byType(Checkbox).last);
      await tester.tap(find.byType(Checkbox).last);
      await tester.pumpAndSettle();

      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Mulai pendakian'),
      );
      expect(button.onPressed, isNotNull);
    },
  );

  test('FileDisclaimerStorage menyimpan penanda sudah dibaca', () async {
    final temp = await Directory.systemTemp.createTemp('hikenav_disclaimer_');
    addTearDown(() => temp.delete(recursive: true));
    final storage = FileDisclaimerStorage(directoryProvider: () async => temp);

    expect(await storage.hasSeen(), isFalse);
    await storage.markSeen();
    expect(await storage.hasSeen(), isTrue);
  });

  testWidgets('showSafetyDisclaimerIfNeeded tampil sekali saat belum dibaca', (
    tester,
  ) async {
    var seen = false;

    await tester.pumpWidget(
      _app(
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showSafetyDisclaimerIfNeeded(
                context,
                hasSeen: () async => seen,
                markSeen: () async {
                  seen = true;
                },
              ),
              child: const Text('Buka'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Buka'));
    await tester.pumpAndSettle();
    expect(find.text('Alat bantu navigasi'), findsOneWidget);

    await tester.tap(find.text('Mengerti'));
    await tester.pumpAndSettle();
    expect(seen, isTrue);

    await tester.tap(find.text('Buka'));
    await tester.pumpAndSettle();
    expect(find.text('Alat bantu navigasi'), findsNothing);
  });
}
