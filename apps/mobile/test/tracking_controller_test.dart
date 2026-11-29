import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:geo_core/geo_core.dart';
import 'package:hikenav_mobile/features/gnss/gnss_service.dart';
import 'package:hikenav_mobile/features/tracking/tracking_controller.dart';
import 'package:hikenav_mobile/features/tracking/tracking_models.dart';
import 'package:hikenav_mobile/features/tracking/tracking_storage.dart';

GnssFix _makeFix({
  required double lat,
  required double lon,
  double alt = 1500.0,
  double accuracy = 8.0,
  required DateTime timestamp,
  bool isMock = false,
}) {
  return GnssFix(
    latitude: lat,
    longitude: lon,
    altitude: alt,
    accuracy: accuracy,
    speed: 1.2,
    bearing: 0.0,
    satellitesUsed: 9,
    satellitesVisible: 12,
    timestamp: timestamp,
    isMock: isMock,
  );
}

void main() {
  group('TrackingController', () {
    test('saves track points only when moved >= 5 meters (PRD L0)', () async {
      var now = DateTime(2026, 11, 29, 7, 0, 0);
      final service = GnssService(mode: GnssSourceMode.replay);
      final storage = InMemoryTrackingStorage();
      final controller = TrackingController(
        gnssService: service,
        storage: storage,
        now: () => now,
        manageServiceLifecycle: false,
      );

      await controller.startRecording(routeName: 'Merbabu Selo');

      // Titik 1: awal (-7.453200, 110.438500)
      await controller.processFix(
        _makeFix(lat: -7.453200, lon: 110.438500, timestamp: now),
      );
      expect(controller.trackPoints.length, 1);

      // Titik 2: bergeser ~2.2 m (0.00002 deg lat) -> belum cukup 5 m
      now = now.add(const Duration(seconds: 2));
      await controller.processFix(
        _makeFix(lat: -7.453180, lon: 110.438500, timestamp: now),
      );
      expect(controller.trackPoints.length, 1);
      expect(controller.metrics.distanceMeters, greaterThan(1.5));

      // Titik 3: bergeser ~6.7 m dari titik awal -> harus tersimpan sebagai titik ke-2
      now = now.add(const Duration(seconds: 4));
      await controller.processFix(
        _makeFix(lat: -7.453140, lon: 110.438500, timestamp: now),
      );
      expect(controller.trackPoints.length, 2);
      expect(controller.fixLogs.length, 3);

      await controller.stopRecording();
      await service.dispose();
    });

    test(
      'excludes failed gating fixes from distance while keeping them in log (US-04/US-10)',
      () async {
        var now = DateTime(2026, 11, 29, 7, 0, 0);
        final service = GnssService(mode: GnssSourceMode.replay);
        final storage = InMemoryTrackingStorage();
        final controller = TrackingController(
          gnssService: service,
          storage: storage,
          now: () => now,
          manageServiceLifecycle: false,
        );

        await controller.startRecording();

        await controller.processFix(
          _makeFix(lat: -7.453200, lon: 110.438500, timestamp: now),
        );
        now = now.add(const Duration(seconds: 6));
        await controller.processFix(
          _makeFix(lat: -7.453140, lon: 110.438500, timestamp: now),
        );
        final validDistance = controller.metrics.distanceMeters;

        // Fix akurasi buruk (> 30m) & mock: jarak tidak bertambah, tetapi log bertambah.
        now = now.add(const Duration(seconds: 2));
        final badAcc = await controller.processFix(
          _makeFix(
            lat: -7.450000,
            lon: 110.438500,
            accuracy: 48.0,
            timestamp: now,
          ),
        );
        expect(badAcc.isAccepted, isFalse);

        now = now.add(const Duration(seconds: 2));
        final mockRes = await controller.processFix(
          _makeFix(
            lat: -7.449000,
            lon: 110.438500,
            isMock: true,
            timestamp: now,
          ),
        );
        expect(mockRes.isAccepted, isFalse);

        expect(controller.metrics.distanceMeters, closeTo(validDistance, 1e-6));
        expect(controller.trackPoints.length, 2);
        expect(controller.fixLogs.length, 4);
        expect(controller.metrics.rejectedFixesCount, 2);
        expect(controller.fixLogs.where((r) => !r.passed).length, 2);

        final csv = fixLogToCsv(controller.fixLogs);
        expect(csv.split('\n').where((l) => l.isNotEmpty).length, 5);

        await service.dispose();
      },
    );

    test('separates moving duration from paused resting duration', () async {
      var now = DateTime(2026, 11, 29, 8, 0, 0);
      final service = GnssService(mode: GnssSourceMode.replay);
      final controller = TrackingController(
        gnssService: service,
        storage: InMemoryTrackingStorage(),
        now: () => now,
        manageServiceLifecycle: false,
      );

      await controller.startRecording();
      now = now.add(const Duration(minutes: 10));
      await controller.pauseRecording();

      // Istirahat 5 menit selama jeda -> movingDuration tetap 10 menit.
      now = now.add(const Duration(minutes: 5));
      expect(controller.metrics.movingDuration, const Duration(minutes: 10));
      expect(controller.metrics.totalDuration, const Duration(minutes: 15));

      await controller.resumeRecording();
      now = now.add(const Duration(minutes: 5));
      final completed = await controller.stopRecording();

      expect(completed?.status, TrackingStatus.completed);
      expect(controller.metrics.movingDuration, const Duration(minutes: 15));
      expect(controller.metrics.totalDuration, const Duration(minutes: 20));
      await service.dispose();
    });

    test(
      'persists to FileTrackingStorage and recovers active session + native buffer after OS kill',
      () async {
        final tempDir = Directory.systemTemp.createTempSync('hikenav_trk_test_');
        addTearDown(() {
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        });

        var now = DateTime(2026, 11, 29, 9, 0, 0);
        final service1 = GnssService(mode: GnssSourceMode.replay);
        final storage1 = FileTrackingStorage(
          directoryProvider: () async => tempDir,
        );
        final controller1 = TrackingController(
          gnssService: service1,
          storage: storage1,
          now: () => now,
          manageServiceLifecycle: false,
        );

        await controller1.startRecording(routeName: 'Prau Patak Banteng');
        await controller1.processFix(
          _makeFix(lat: -7.200000, lon: 109.900000, alt: 2000, timestamp: now),
        );
        now = now.add(const Duration(seconds: 6));
        await controller1.processFix(
          _makeFix(lat: -7.199900, lon: 109.900000, alt: 2012, timestamp: now),
        );
        final savedDistance = controller1.metrics.distanceMeters;
        await service1.dispose();

        // Simulasi app dibuka lagi setelah OS mematikan proses.
        now = now.add(const Duration(seconds: 12));
        final bufferedNativeFix = _makeFix(
          lat: -7.199800,
          lon: 109.900000,
          alt: 2020,
          timestamp: now,
        );
        final service2 = GnssService(mode: GnssSourceMode.replay);
        final storage2 = FileTrackingStorage(
          directoryProvider: () async => tempDir,
        );
        final controller2 = TrackingController(
          gnssService: service2,
          storage: storage2,
          now: () => now,
          pendingNativeFixesDrainer: () async => [bufferedNativeFix],
          manageServiceLifecycle: false,
        );

        final recoverable = await controller2.checkRecoverableSession();
        expect(recoverable, isNotNull);
        expect(recoverable!.routeName, 'Prau Patak Banteng');
        expect(recoverable.trackPoints.length, 2);
        expect(recoverable.fixLogs.length, 2);

        await controller2.resumeRecoveredSession();
        expect(controller2.isRecording, isTrue);
        expect(controller2.trackPoints.length, 3);
        expect(controller2.fixLogs.length, 3);
        expect(controller2.metrics.distanceMeters, greaterThan(savedDistance));

        await controller2.stopRecording();
        final completedSessions = await storage2.loadCompletedSessions();
        expect(completedSessions.length, 1);
        expect(await storage2.loadActiveSession(), isNull);
        await service2.dispose();
      },
    );
  });
}
