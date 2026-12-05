import 'package:geo_core/geo_core.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'app_database.dart';
import 'route_database.dart';

/// Isi nyata [AppDatabase]: SQLite di perangkat (PRD: data hanya di HP).
/// Tabel `waypoints` (US-07), `fix_log` (US-10, kolom sama dengan CSV),
/// serta `mountains` dan `routes` untuk katalog gunung lokal (US-05).
class SqliteAppDatabase implements AppDatabase, RouteDatabase {
  final DatabaseFactory? _factory;
  final String _fileName;
  Future<Database>? _opening;

  /// [factory] dan [fileName] hanya diganti saat tes di laptop.
  SqliteAppDatabase({this._factory, this._fileName = 'hikenav.db'});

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
        // Versi 2 menambah tabel katalog gunung (US-05).
        version: 2,
        onUpgrade: (db, oldVersion, newVersion) async {
          // HP yang sudah memakai versi 1: tambah tabel baru saja,
          // waypoint dan log yang lama tetap ada.
          if (oldVersion < 2) await _createCatalogTables(db);
        },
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
          await _createCatalogTables(db);
        },
      ),
    );
  }

  /// Satu gunung punya banyak jalur. Nama gunung unik tanpa melihat
  /// huruf besar/kecil, jadi "Merbabu" dan "merbabu" dianggap sama.
  static Future<void> _createCatalogTables(Database db) async {
    await db.execute('''
      CREATE TABLE mountains (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE COLLATE NOCASE
      )''');
    await db.execute('''
      CREATE TABLE routes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        mountain_id INTEGER NOT NULL REFERENCES mountains(id),
        name TEXT NOT NULL,
        gpx TEXT NOT NULL,
        imported_at INTEGER NOT NULL
      )''');
  }

  @override
  Future<void> initialize() => _db();

  @override
  Future<void> close() async {
    final opening = _opening;
    _opening = null;
    if (opening != null) await (await opening).close();
  }

  // ---------- Katalog gunung (US-05) ----------

  @override
  Future<List<SavedRoute>> loadRoutes() async {
    final db = await _db();
    final rows = await db.rawQuery('''
      SELECT routes.id, routes.name, routes.gpx, routes.imported_at,
             mountains.name AS mountain
      FROM routes JOIN mountains ON mountains.id = routes.mountain_id
      ORDER BY routes.imported_at DESC''');
    return [
      for (final r in rows)
        SavedRoute(
          id: r['id'] as int,
          mountainName: r['mountain'] as String,
          name: r['name'] as String,
          gpx: r['gpx'] as String,
          importedAt: DateTime.fromMillisecondsSinceEpoch(
            r['imported_at'] as int,
          ),
        ),
    ];
  }

  @override
  Future<int> insertRoute({
    required String mountainName,
    required String name,
    required String gpx,
    required DateTime importedAt,
  }) async {
    final db = await _db();
    // Cari gunung dengan nama yang sama; bila belum ada, buat baru.
    final found = await db.query(
      'mountains',
      where: 'name = ?',
      whereArgs: [mountainName],
    );
    final mountainId = found.isNotEmpty
        ? found.first['id'] as int
        : await db.insert('mountains', {'name': mountainName});
    return db.insert('routes', {
      'mountain_id': mountainId,
      'name': name,
      'gpx': gpx,
      'imported_at': importedAt.millisecondsSinceEpoch,
    });
  }

  @override
  Future<void> deleteRoute(int id) async {
    final db = await _db();
    await db.delete('routes', where: 'id = ?', whereArgs: [id]);
    // Gunung tanpa jalur tidak boleh tampil di katalog (PRD US-05).
    await db.delete(
      'mountains',
      where: 'id NOT IN (SELECT mountain_id FROM routes)',
    );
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
