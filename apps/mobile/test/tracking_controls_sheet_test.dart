// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hikenav_mobile/features/gnss/gnss_service.dart';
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
          of: find.byType(AlertDialog),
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

    expect(find.text('Perekaman jalur aktif'), findsOneWidget);
    await tester.tap(find.text('Lanjut mendaki'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    expect(find.text('Aktif'), findsOneWidget);
    expect(controller.isRecording, isTrue);
    await controller.stopRecording();
  });
}
