import 'package:flutter/services.dart';
import 'package:geo_core/geo_core.dart';

/// Tingkat akurasi sensor magnetometer Android (US-11).
enum CompassAccuracy { high, medium, low, unreliable, unavailable }

/// Data pembacaan kompas beserta metadata sensor & akurasinya (US-11).
class CompassReading {
  final double? azimuthDegrees;
  final CompassAccuracy accuracy;
  final bool hasMagnetometer;
  final DateTime timestamp;

  const CompassReading({
    required this.azimuthDegrees,
    required this.accuracy,
    this.hasMagnetometer = true,
    required this.timestamp,
  });

  bool get needsCalibration =>
      hasMagnetometer &&
      (accuracy == CompassAccuracy.low ||
          accuracy == CompassAccuracy.unreliable);

  factory CompassReading.fromMap(Map<dynamic, dynamic> map) {
    final rawAzimuth = map['azimuthDegrees'];
    final hasSensor = map['hasMagnetometer'] as bool? ?? true;
    final rawAcc = (map['accuracy'] as num?)?.toInt();
    final tsMs = (map['timestamp'] as num?)?.toInt();

    return CompassReading(
      azimuthDegrees: rawAzimuth is num ? rawAzimuth.toDouble() : null,
      accuracy: hasSensor
          ? _parseAccuracy(rawAcc)
          : CompassAccuracy.unavailable,
      hasMagnetometer: hasSensor,
      timestamp: tsMs != null
          ? DateTime.fromMillisecondsSinceEpoch(tsMs)
          : DateTime.now(),
    );
  }

  static CompassAccuracy _parseAccuracy(int? code) {
    return switch (code) {
      3 => CompassAccuracy.high,
      2 => CompassAccuracy.medium,
      1 => CompassAccuracy.low,
      0 => CompassAccuracy.unreliable,
      _ => CompassAccuracy.unavailable,
    };
  }
}

/// State kesiapan GNSS dari sistem Android.
class GnssNativeState {
  final bool hasPermission;
  final bool hasNotificationPermission;
  final bool isGpsEnabled;
  final bool isTracking;
  final bool isMonitoring;
  final bool hasMagnetometer;

  const GnssNativeState({
    required this.hasPermission,
    this.hasNotificationPermission = true,
    required this.isGpsEnabled,
    this.isTracking = false,
    this.isMonitoring = false,
    this.hasMagnetometer = true,
  });

  factory GnssNativeState.fromMap(Map<dynamic, dynamic> map) {
    return GnssNativeState(
      hasPermission: map['hasPermission'] as bool? ?? false,
      hasNotificationPermission:
          map['hasNotificationPermission'] as bool? ?? true,
      isGpsEnabled: map['isGpsEnabled'] as bool? ?? false,
      isTracking: map['isTracking'] as bool? ?? false,
      isMonitoring: map['isMonitoring'] as bool? ?? false,
      hasMagnetometer: map['hasMagnetometer'] as bool? ?? true,
    );
  }
}

/// Status baterai perangkat untuk pengingat hemat daya saat perekaman (US-04).
class BatteryState {
  static const int lowBatteryThresholdPercent = 15;

  final int levelPercent;
  final bool isCharging;

  const BatteryState({required this.levelPercent, required this.isCharging});

  bool get isLow => !isCharging && levelPercent <= lowBatteryThresholdPercent;

  factory BatteryState.fromMap(Map<dynamic, dynamic> map) {
    final rawLevel = (map['levelPercent'] as num?)?.toInt() ?? 100;
    return BatteryState(
      levelPercent: rawLevel.clamp(0, 100),
      isCharging: map['isCharging'] as bool? ?? false,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BatteryState &&
          levelPercent == other.levelPercent &&
          isCharging == other.isCharging;

  @override
  int get hashCode => Object.hash(levelPercent, isCharging);
}

/// Kontrak komunikasi native Android (Kotlin) <-> Flutter Dart.
/// Satu sumber definisi channel untuk seluruh fitur agar tidak duplikat.
class GnssChannel {
  static const MethodChannel _methodChannel = MethodChannel(
    'com.hikenav/gnss_control',
  );
  static const EventChannel _fixEventChannel = EventChannel(
    'com.hikenav/gnss_fix_stream',
  );
  static const EventChannel _statusEventChannel = EventChannel(
    'com.hikenav/gnss_status_stream',
  );
  static const EventChannel _compassEventChannel = EventChannel(
    'com.hikenav/compass_stream',
  );
  static const EventChannel _compassReadingEventChannel = EventChannel(
    'com.hikenav/compass_reading_stream',
  );
  static const EventChannel _batteryEventChannel = EventChannel(
    'com.hikenav/battery_stream',
  );

  static Future<GnssNativeState?> getGnssState() async {
    try {
      final result = await _methodChannel.invokeMethod<Map<dynamic, dynamic>>(
        'getGnssState',
      );
      if (result == null) return null;
      return GnssNativeState.fromMap(result);
    } on MissingPluginException {
      return null;
    }
  }

  static Future<bool> requestLocationPermission() async {
    try {
      return await _methodChannel.invokeMethod<bool>(
            'requestLocationPermission',
          ) ??
          false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<bool> openLocationSettings() async {
    try {
      return await _methodChannel.invokeMethod<bool>('openLocationSettings') ??
          false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<bool> openAppSettings() async {
    try {
      return await _methodChannel.invokeMethod<bool>('openAppSettings') ??
          false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<bool> startGnssMonitoring() async {
    try {
      return await _methodChannel.invokeMethod<bool>('startGnssMonitoring') ??
          false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<bool> stopGnssMonitoring() async {
    try {
      return await _methodChannel.invokeMethod<bool>('stopGnssMonitoring') ??
          false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Memulai layanan pelacakan lokasi di latar belakang (Foreground Service)
  static Future<bool> startTrackingService() async {
    try {
      return await _methodChannel.invokeMethod<bool>('startTrackingService') ??
          false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Menghentikan foreground service
  static Future<bool> stopTrackingService() async {
    try {
      return await _methodChannel.invokeMethod<bool>('stopTrackingService') ??
          false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Meminta izin notifikasi runtime (Android 13+) agar notifikasi perekaman tampil.
  static Future<bool> requestNotificationPermission() async {
    try {
      return await _methodChannel.invokeMethod<bool>(
            'requestNotificationPermission',
          ) ??
          true;
    } on MissingPluginException {
      return true;
    }
  }

  /// Memperbarui teks ringkasan pada notifikasi foreground service US-04.
  static Future<void> updateTrackingNotification(
    Duration movingDuration,
    double distanceMeters,
  ) async {
    final mins = movingDuration.inMinutes;
    final secs = (movingDuration.inSeconds % 60).toString().padLeft(2, '0');
    final distText = distanceMeters >= 1000
        ? '${(distanceMeters / 1000).toStringAsFixed(2)} km'
        : '${distanceMeters.round()} m';
    try {
      await _methodChannel.invokeMethod<bool>('updateTrackingNotification', {
        'text': 'Merekam $mins:$secs • $distText',
      });
    } on MissingPluginException {
      // Abaikan di luar perangkat Android (unit/widget test).
    }
  }

  /// Mengambil dan mengosongkan buffer fix yang terekam native saat UI mati.
  static Future<List<GnssFix>> drainPendingTrackingFixes() async {
    try {
      final raw = await _methodChannel.invokeMethod<List<dynamic>>(
        'drainPendingTrackingFixes',
      );
      if (raw == null || raw.isEmpty) return const [];
      return raw
          .map(
            (item) => GnssFix.fromMap(Map<String, dynamic>.from(item as Map)),
          )
          .toList(growable: false);
    } on MissingPluginException {
      return const [];
    }
  }

  /// Membaca status level & pengisian baterai saat ini (US-04).
  static Future<BatteryState?> getBatteryState() async {
    try {
      final result = await _methodChannel.invokeMethod<Map<dynamic, dynamic>>(
        'getBatteryState',
      );
      if (result == null) return null;
      return BatteryState.fromMap(result);
    } on MissingPluginException {
      return null;
    }
  }

  /// Aliran data raw GNSS Fix langsung dari GPS_PROVIDER Kotlin
  static Stream<GnssFix> get fixStream {
    return _fixEventChannel.receiveBroadcastStream().map((dynamic event) {
      final map = Map<String, dynamic>.from(event as Map);
      return GnssFix.fromMap(map);
    });
  }

  /// Aliran data status satelit langsung dari GnssStatus Kotlin (US-01)
  static Stream<GnssStatusSnapshot> get statusStream {
    return _statusEventChannel.receiveBroadcastStream().map((dynamic event) {
      final map = Map<String, dynamic>.from(event as Map);
      return GnssStatusSnapshot.fromMap(map);
    });
  }

  /// Aliran data sensor kompas (derajat azimuth 0-360)
  static Stream<double> get compassStream {
    return _compassEventChannel.receiveBroadcastStream().map((dynamic event) {
      return (event as num).toDouble();
    });
  }

  /// Aliran data kompas lengkap dengan akurasi & ketersediaan magnetometer (US-11)
  static Stream<CompassReading> get compassReadingStream {
    return _compassReadingEventChannel.receiveBroadcastStream().map((
      dynamic event,
    ) {
      final map = Map<dynamic, dynamic>.from(event as Map);
      return CompassReading.fromMap(map);
    });
  }

  /// Aliran status level & pengisian baterai perangkat (US-04).
  static Stream<BatteryState> get batteryStream {
    return _batteryEventChannel.receiveBroadcastStream().map((dynamic event) {
      final map = Map<dynamic, dynamic>.from(event as Map);
      return BatteryState.fromMap(map);
    });
  }
}
