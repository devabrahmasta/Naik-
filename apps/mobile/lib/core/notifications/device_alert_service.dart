import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:vibration/vibration.dart';

import 'alert_service.dart';

/// Isi nyata [AlertService]: getar 3 x 400 ms dan notifikasi lokal (US-06).
class DeviceAlertService implements AlertService {
  static const _notificationId = 6; // US-06
  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();
  bool _ready = false;

  Future<void> _init() async {
    if (_ready) return;
    await _notifications.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );
    // Android 13+ meminta izin notifikasi saat pertama kali dibutuhkan.
    await _notifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.requestNotificationsPermission();
    _ready = true;
  }

  @override
  Future<void> triggerOffRouteAlert({
    required double distanceMeters,
    required double bearingDegrees,
  }) async {
    // Jeda 0, getar 400, jeda 200, getar 400, jeda 200, getar 400.
    try {
      await Vibration.vibrate(pattern: [0, 400, 200, 400, 200, 400]);
    } catch (e) {
      debugPrint('Getar gagal: $e');
    }

    // PRD US-06: izin notifikasi ditolak, banner dan getar tetap bekerja.
    try {
      await _init();
      await _notifications.show(
        id: _notificationId,
        title: 'Anda keluar jalur',
        body: offRouteSentence(distanceMeters),
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'off_route',
            'Peringatan keluar jalur',
            importance: Importance.high,
            priority: Priority.high,
          ),
        ),
      );
    } catch (e) {
      debugPrint('Notifikasi gagal: $e');
    }
  }

  @override
  Future<void> dismissOffRouteAlert() async {
    try {
      await Vibration.cancel();
      if (_ready) await _notifications.cancel(id: _notificationId);
    } catch (e) {
      debugPrint('Menutup peringatan gagal: $e');
    }
  }
}

/// Kalimat peringatan, sama di banner dan notifikasi (Figma layar 08).
String offRouteSentence(double meters) {
  return '${meters.round()} m dari jalur. Ikuti panah kompas.';
}
