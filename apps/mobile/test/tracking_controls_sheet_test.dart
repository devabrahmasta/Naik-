import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hikenav_mobile/core/platform/gnss_channel.dart';
import 'package:hikenav_mobile/features/gnss/gnss_service.dart';
import 'package:hikenav_mobile/features/tracking/low_battery_banner.dart';
import 'package:hikenav_mobile/features/tracking/tracking_controller.dart';
import 'package:hikenav_mobile/features/tracking/tracking_controls_sheet.dart';
import 'package:hikenav_mobile/features/tracking/tracking_models.dart';
import 'package:hikenav_mobile/features/tracking/tracking_storage.dart';

void main() {
  testWidgets(
    'TrackingControlsSheet transitions Start -> Pause -> Resume -> Confirm Stop',
    (tester) async {
      final service = GnssService(mode: GnssSourceMode.replay);
      final controller = TrackingController(
        gnssService: service,
        storage: InMemoryTrackingStorage(),
        manageServiceLifecycle: false,
      );
      addTearDown(() async {
        controller.dispose();
        await service.dispose();
      });
      TrackingSessionSnapshot? completedSession;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: TrackingControlsSheet(
                controller: controller,
                routeName: 'Merbabu via Selo',
                onCompleted: (session) async {
                  completedSession = session;
                },
              ),
            ),
          ),
        ),
      );

      expect(find.text('Mulai rekam jalur'), findsOneWidget);

      await tester.tap(find.text('Mulai rekam jalur'));
      await tester.pump();
      await tester.pump();

      expect(controller.isRecording, isTrue);
      expect(find.text('Jeda'), findsOneWidget);
      expect(find.text('Akhiri'), findsOneWidget);

      await tester.tap(find.text('Jeda'));
      await tester.pump();
      await tester.pump();
      expect(controller.isPaused, isTrue);
      expect(find.text('Lanjut'), findsOneWidget);

      await tester.tap(find.text('Lanjut'));
      await tester.pump();
      await tester.pump();
      expect(controller.isRecording, isTrue);

      await tester.tap(find.text('Akhiri'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Akhiri rekaman jalur?'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Akhiri'),
        ),
      );
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      expect(controller.status, TrackingStatus.completed);
      expect(completedSession?.status, TrackingStatus.completed);
    },
  );

  testWidgets('TrackingControlsSheet offers resume for recovered session',
      (tester) async {
    final storage = InMemoryTrackingStorage();
    await storage.saveSessionHeader(
      TrackingSessionSnapshot(
        id: 'trk_recovered',
        routeName: 'Sindoro',
        status: TrackingStatus.recording,
        startedAt: DateTime(2026, 11, 29, 6, 0, 0),
        activeSegmentStartedAt: DateTime(2026, 11, 29, 6, 0, 0),
        distanceMeters: 420,
      ),
    );

    final service = GnssService(mode: GnssSourceMode.replay);
    final controller = TrackingController(
      gnssService: service,
      storage: storage,
      pendingNativeFixesDrainer: () async => const [],
      manageServiceLifecycle: false,
    );
    addTearDown(() {
      controller.dispose();
    });
    await controller.checkRecoverableSession();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TrackingControlsSheet(controller: controller),
        ),
      ),
    );

    expect(find.text('Rekaman sebelumnya masih tersimpan'), findsOneWidget);
    await controller.resumeRecoveredSession();
    await tester.pump();

    expect(controller.isRecording, isTrue);
    expect(controller.currentSession?.id, 'trk_recovered');
    await controller.stopRecording();
  });

  testWidgets(
      'TrackingBackGuard prompts confirmation instead of popping while active',
      (tester) async {
    final service = GnssService(mode: GnssSourceMode.replay);
    final controller = TrackingController(
      gnssService: service,
      storage: InMemoryTrackingStorage(),
      manageServiceLifecycle: false,
    );
    addTearDown(() async {
      controller.dispose();
      await service.dispose();
    });
    await controller.startRecording();

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => TrackingBackGuard(
                      controller: controller,
                      child: Scaffold(
                        appBar: AppBar(title: const Text('Navigasi')),
                        body: const Text('Aktif'),
                      ),
                    ),
                  ),
                );
              },
              child: const Text('Buka'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Buka'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    await tester.tap(find.byTooltip('Back'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    expect(find.text('Akhiri rekaman?'), findsOneWidget);
    await tester.tap(find.text('Lanjut mendaki'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    expect(find.text('Aktif'), findsOneWidget);
    expect(controller.isRecording, isTrue);
    await controller.stopRecording();
  });

  testWidgets(
    'LowBatteryBanner hides at 16%, shows at <= 15% when active, dismisses, and clears on charging',
    (tester) async {
      final service = GnssService(mode: GnssSourceMode.replay);
      final controller = TrackingController(
        gnssService: service,
        storage: InMemoryTrackingStorage(),
        manageServiceLifecycle: false,
      );
      final batteryController = StreamController<BatteryState>.broadcast();
      addTearDown(() async {
        await batteryController.close();
        controller.dispose();
        await service.dispose();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: TrackingControlsSheet(
                controller: controller,
                routeName: 'Merbabu via Selo',
                batteryReader: () async =>
                    const BatteryState(levelPercent: 16, isCharging: false),
                batteryStream: batteryController.stream,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      // Idle + 16%: banner tidak tampil.
      expect(find.byType(LowBatteryBanner), findsNothing);

      // Mulai rekam pada 16%: banner tetap tidak tampil.
      await controller.startRecording(routeName: 'Merbabu via Selo');
      await tester.pump();
      expect(controller.isRecording, isTrue);
      expect(find.byType(LowBatteryBanner), findsNothing);

      // Meskipun idle pada 14%, tidak tampil sebelum perekaman aktif.
      await controller.pauseRecording();
      await controller.stopRecording();
      batteryController.add(
        const BatteryState(levelPercent: 14, isCharging: false),
      );
      await tester.pump();
      expect(find.byType(LowBatteryBanner), findsNothing);

      // Mulai rekam lagi pada 15%: banner tampil, perekaman tetap aktif.
      await controller.startRecording(routeName: 'Merbabu via Selo');
      batteryController.add(
        const BatteryState(levelPercent: 15, isCharging: false),
      );
      await tester.pump();
      expect(find.byType(LowBatteryBanner), findsOneWidget);
      expect(find.text('Baterai tersisa 15%'), findsOneWidget);
      expect(controller.isRecording, isTrue);

      // Tetap tampil saat dijeda (isActive = true).
      await controller.pauseRecording();
      await tester.pump();
      expect(find.byType(LowBatteryBanner), findsOneWidget);

      // Saat charging (walau <= 15%), banner menghilang otomatis.
      batteryController.add(
        const BatteryState(levelPercent: 15, isCharging: true),
      );
      await tester.pump();
      expect(find.byType(LowBatteryBanner), findsNothing);

      // Saat charger dilepas di 14%, banner muncul lagi.
      batteryController.add(
        const BatteryState(levelPercent: 14, isCharging: false),
      );
      await tester.pump();
      expect(find.byType(LowBatteryBanner), findsOneWidget);
      expect(find.text('Baterai tersisa 14%'), findsOneWidget);

      // Tutup sementara (dismiss): banner hilang namun sesi tetap aktif.
      final closeBtn = find.byTooltip('Tutup pengingat');
      expect(tester.getSize(closeBtn).width, greaterThanOrEqualTo(48));
      expect(tester.getSize(closeBtn).height, greaterThanOrEqualTo(48));
      await tester.tap(closeBtn);
      await tester.pump();
      expect(find.byType(LowBatteryBanner), findsNothing);
      expect(controller.isActive, isTrue);

      // Jika kemudian dicas lalu dilepas lagi di <= 15%, pengingat aktif kembali.
      batteryController.add(
        const BatteryState(levelPercent: 14, isCharging: true),
      );
      await tester.pump();
      batteryController.add(
        const BatteryState(levelPercent: 13, isCharging: false),
      );
      await tester.pump();
      expect(find.byType(LowBatteryBanner), findsOneWidget);

      await controller.stopRecording();
    },
  );

  testWidgets(
    'LowBatteryBanner holds layout on narrow 375px screen at 2x text scale',
    (tester) async {
      final service = GnssService(mode: GnssSourceMode.replay);
      final controller = TrackingController(
        gnssService: service,
        storage: InMemoryTrackingStorage(),
        manageServiceLifecycle: false,
      );
      addTearDown(() async {
        controller.dispose();
        await service.dispose();
      });
      await controller.startRecording(routeName: 'Merbabu');

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(375, 812),
              textScaler: TextScaler.linear(2.0),
            ),
            child: Scaffold(
              body: SingleChildScrollView(
                child: TrackingControlsSheet(
                  controller: controller,
                  batteryReader: () async =>
                      const BatteryState(levelPercent: 12, isCharging: false),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(LowBatteryBanner), findsOneWidget);
      expect(find.text('Baterai tersisa 12%'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await controller.stopRecording();
    },
  );
}
