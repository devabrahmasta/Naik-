import 'package:flutter/foundation.dart';
import 'package:geo_core/geo_core.dart';

import '../../core/database/sqlite_app_database.dart';

/// Daftar titik yang ditandai (US-07). Kalau [db] diisi, setiap perubahan
/// langsung disimpan ke SQLite sehingga tidak hilang saat aplikasi ditutup.
class WaypointStore {
  final SqliteAppDatabase? db;
  final ValueNotifier<List<Waypoint>> waypoints = ValueNotifier([]);
  final List<int?> _ids = []; // id baris SQLite, urutan sama dengan waypoints
  bool _loaded = false;

  WaypointStore({this.db});

  /// Memuat titik dari database. Aman dipanggil berkali-kali.
  Future<void> load() async {
    if (_loaded || db == null) return;
    _loaded = true;
    final List<(int, Waypoint)> saved;
    try {
      saved = await db!.loadWaypoints();
    } catch (e) {
      debugPrint('Titik gagal dimuat: $e');
      return;
    }
    _ids
      ..clear()
      ..addAll([for (final (id, _) in saved) id]);
    waypoints.value = [for (final (_, wp) in saved) wp];
  }

  /// Nama otomatis: "Titik 1", "Titik 2", ...
  String nextName() => 'Titik ${waypoints.value.length + 1}';

  void add(Waypoint wp) {
    waypoints.value = [...waypoints.value, wp];
    _ids.add(null);
    _saveNew(_ids.length - 1, wp);
  }

  Future<void> _saveNew(int index, Waypoint wp) async {
    if (db == null) return;
    try {
      _ids[index] = await db!.insertWaypoint(wp);
    } catch (e) {
      debugPrint('Titik gagal disimpan: $e');
    }
  }

  void rename(int index, String name) {
    final list = [...waypoints.value];
    final old = list[index];
    list[index] = Waypoint(name, old.lat, old.lon, old.altitude, old.time);
    waypoints.value = list;

    _saveName(_ids[index], name);
  }

  Future<void> _saveName(int? id, String name) async {
    if (db == null || id == null) return;
    try {
      await db!.renameWaypoint(id, name);
    } catch (e) {
      debugPrint('Nama titik gagal disimpan: $e');
    }
  }
}

/// Satu daftar untuk seluruh aplikasi, tersimpan di database aplikasi.
final waypointStore = WaypointStore(db: appDatabase);
