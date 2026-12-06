// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hikenav_mobile/core/platform/gnss_channel.dart';
import 'package:hikenav_mobile/core/theme/app_theme.dart';
import 'package:hikenav_mobile/features/gnss/gnss_service.dart';
import 'package:hikenav_mobile/features/onboarding/location_permission_screen.dart';
import 'package:hikenav_mobile/features/onboarding/notification_permission_screen.dart';
import 'package:hikenav_mobile/main.dart';

void main() {
  Widget wrap(Widget child) =>
      MaterialApp(theme: AppTheme.light(), home: child);

  testWidgets('langkah 1: progres 1 dari 2, tombol izinkan di bawah', (
    tester,
  ) async {
    var granted = false;
    await tester.pumpWidget(
      wrap(
        NotificationPermissionScreen(
          onGranted: () => granted = true,
          requestPermission: () async => true,
        ),
      ),
    );
    expect(find.text('Langkah 1 dari 2'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);

    // Tombol berada di separuh bawah layar.
    final y = tester.getCenter(find.text('Izinkan Notifikasi').last).dy;
    expect(y, greaterThan(tester.view.physicalSize.height / 3 / 2));

    await tester.tap(find.text('Izinkan Notifikasi').last);
    await tester.pumpAndSettle();
    expect(granted, isTrue);
  });

  testWidgets('ditolak: tawarkan Pengaturan Aplikasi, tidak lanjut', (
    tester,
  ) async {
    var granted = false;
    await tester.pumpWidget(
      wrap(
        NotificationPermissionScreen(
          onGranted: () => granted = true,
          requestPermission: () async => false,
        ),
      ),
    );
    await tester.tap(find.text('Izinkan Notifikasi').last);
    await tester.pumpAndSettle();
    expect(granted, isFalse);
    expect(find.text('Notifikasi diperlukan'), findsOneWidget);
    expect(find.text('Buka Pengaturan Aplikasi'), findsOneWidget);
  });

  testWidgets('urutan: notifikasi dulu, lalu lokasi', (tester) async {
    final service = GnssService(
      mode: GnssSourceMode.hardware,
      nativeStateReader: () async =>
          const GnssNativeState(hasPermission: false, isGpsEnabled: true),
    );
    addTearDown(service.dispose);
    var notificationOk = false;

    await tester.pumpWidget(
      wrap(
        StartGate(
          gnssService: service,
          checkNotification: () async => notificationOk,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(NotificationPermissionScreen), findsOneWidget);
    expect(find.byType(LocationPermissionScreen), findsNothing);
  });

  testWidgets('notifikasi sudah ada: langsung langkah lokasi 2 dari 2', (
    tester,
  ) async {
    final service = GnssService(
      mode: GnssSourceMode.hardware,
      nativeStateReader: () async =>
          const GnssNativeState(hasPermission: false, isGpsEnabled: true),
    );
    addTearDown(service.dispose);

    await tester.pumpWidget(
      wrap(
        StartGate(gnssService: service, checkNotification: () async => true),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(LocationPermissionScreen), findsOneWidget);
    expect(find.text('Langkah 2 dari 2'), findsOneWidget);
  });
}
