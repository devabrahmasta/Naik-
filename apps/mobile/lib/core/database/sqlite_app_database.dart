import 'package:geo_core/geo_core.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'app_database.dart';

/// Isi nyata [AppDatabase]: SQLite di perangkat (PRD: data hanya di HP).
/// Tabel `waypoints` (US-07) dan `fix_log` (US-10, kolom sama dengan CSV).
class SqliteAppDatabase implements AppDatabase {
  final DatabaseFactory? _factory;
  final String _fileName;
  Future<Database>? _opening;

  /// [factory] dan [fileName] hanya diganti saat tes di laptop.
  SqliteAppDatabase({DatabaseFactory? factory, String fileName = 'hikenav.db'})
    : _factory = factory,
      _fileName = fileName;

  /// Dibuka sekali saja, lalu dipakai ulang oleh semua method.
  Future<Database> _db() {
    return _opening ??= _open();
  }

  Future<Database> _open() async {
    // Dipilih saat dibuka, bukan saat dibuat, supaya tes tanpa SQLite tidak gagal.
    final factory = _factory ?? databaseFactory;
    final path = p.isAbsolute(_fileName)
        ? _fileName
        : p.join(await factory.getDatabasesPath(), _fileName);
    return factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE waypoints (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              name TEXT NOT NULL,
              lat REAL NOT NULL,
              lon REAL NOT NULL,
              altitude REAL NOT NULL,
              time INTEGER NOT NULL
            )''');
          await db.execute('''
            CREATE TABLE fix_log (
              timestamp INTEGER NOT NULL,
              latitude REAL NOT NULL,
              longitude REAL NOT NULL,
              altitude REAL NOT NULL,
              accuracy REAL NOT NULL,
              speed REAL NOT NULL,
              bearing REAL NOT NULL,
              satellitesUsed INTEGER NOT NULL,
              satellitesVisible INTEGER NOT NULL,
              passed INTEGER NOT NULL
            )''');
        },
      ),
    );
  }

  @override
  Future<void> initialize() => _db();

  @override
  Future<void> close() async {
    final opening = _opening;
    _opening = null;
    if (opening != null) await (await opening).close();
  }

  // ---------- Waypoint (US-07) ----------

  /// Mengembalikan id baris baru, dipakai untuk mengubah nama nanti.
  Future<int> insertWaypoint(Waypoint wp) async {
    final db = await _db();
    return db.insert('waypoints', {
      'name': wp.name,
      'lat': wp.lat,
      'lon': wp.lon,
      'altitude': wp.altitude,
      'time': wp.time.millisecondsSinceEpoch,
    });
  }

  Future<void> renameWaypoint(int id, String name) async {
    final db = await _db();
    await db.update(
      'waypoints',
      {'name': name},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Semua titik, urut sesuai waktu ditandai, beserta id-nya.
  Future<List<(int, Waypoint)>> loadWaypoints() async {
    final db = await _db();
    final rows = await db.query('waypoints', orderBy: 'id');
    return [
      for (final r in rows)
        (
          r['id'] as int,
          Waypoint(
            r['name'] as String,
            r['lat'] as double,
            r['lon'] as double,
            r['altitude'] as double,
            DateTime.fromMillisecondsSinceEpoch(r['time'] as int),
          ),
        ),
    ];
  }

  // ---------- Log fix (US-10) ----------

  Future<void> insertFix(LogRow row) async {
    final db = await _db();
    final f = row.fix;
    await db.insert('fix_log', {
      'timestamp': f.timestamp.millisecondsSinceEpoch,
      'latitude': f.latitude,
      'longitude': f.longitude,
      'altitude': f.altitude,
      'accuracy': f.accuracy,
      'speed': f.speed,
      'bearing': f.bearing,
      'satellitesUsed': f.satellitesUsed,
      'satellitesVisible': f.satellitesVisible,
      'passed': row.passed ? 1 : 0,
    });
  }

  Future<List<LogRow>> loadFixLog() async {
    final db = await _db();
    final rows = await db.query('fix_log', orderBy: 'timestamp');
    return [
      for (final r in rows)
        LogRow(
          GnssFix(
            timestamp: DateTime.fromMillisecondsSinceEpoch(
              r['timestamp'] as int,
            ),
            latitude: r['latitude'] as double,
            longitude: r['longitude'] as double,
            altitude: r['altitude'] as double,
            accuracy: r['accuracy'] as double,
            speed: r['speed'] as double,
            bearing: r['bearing'] as double,
            satellitesUsed: r['satellitesUsed'] as int,
            satellitesVisible: r['satellitesVisible'] as int,
          ),
          r['passed'] == 1,
        ),
    ];
  }
}

/// Satu database untuk seluruh aplikasi.
final appDatabase = SqliteAppDatabase();
