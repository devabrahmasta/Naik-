import 'package:flutter/foundation.dart';
import 'package:geo_core/geo_core.dart';

/// Daftar titik yang ditandai (US-07). Disimpan di memori dulu;
/// penyimpanan permanen ke SQLite menyusul di kriteria 6d.
class WaypointStore {
  final ValueNotifier<List<Waypoint>> waypoints = ValueNotifier([]);

  /// Nama otomatis: "Titik 1", "Titik 2", ...
  String nextName() => 'Titik ${waypoints.value.length + 1}';

  void add(Waypoint wp) {
    waypoints.value = [...waypoints.value, wp];
  }

  void rename(int index, String name) {
    final list = [...waypoints.value];
    final old = list[index];
    list[index] = Waypoint(name, old.lat, old.lon, old.altitude, old.time);
    waypoints.value = list;
  }
}

/// Satu daftar untuk seluruh aplikasi.
final waypointStore = WaypointStore();
