import 'package:flutter/foundation.dart';
import 'package:geo_core/geo_core.dart';

import '../../features/gnss/gnss_service.dart';
import '../platform/gnss_channel.dart';

/// Sakelar "Mode simulasi" di Pengaturan. Saat menyala, GPS HP diganti
/// posisi buatan yang berjalan di jalur lalu menyimpang (bisa dicoba di meja).
// shortcut: nilai hilang saat aplikasi ditutup; simpan ke SQLite bila perlu.
final ValueNotifier<bool> simulationMode = ValueNotifier(false);

/// GnssService berisi fix buatan dari [simulatedWalk] di atas [route].
GnssService simulatedGnss(List<GeoPoint> route) {
  final fixes = simulatedWalk(route, start: DateTime.now());
  return GnssService(
    mode: GnssSourceMode.replay,
    // asBroadcastStream: layar peta dan perekam sama-sama memanggil start().
    customFixStream: ReplayGnssSource.fromFixes(
      fixes,
      useRealTimings: true,
    ).asBroadcastStream(),
    // Kompas tetap memakai sensor HP sungguhan; sensornya dinyalakan oleh
    // startSimulationSensors().
    customCompassReadingStream: GnssChannel.compassReadingStream,
  );
}

/// Menyalakan sensor kompas HP saat simulasi (GPS buatan, kompas asli).
Future<void> startSimulationSensors() async {
  try {
    await GnssChannel.startGnssMonitoring();
  } catch (_) {} // tidak ada platform channel di tes
}

Future<void> stopSimulationSensors() async {
  try {
    await GnssChannel.stopGnssMonitoring();
  } catch (_) {}
}
