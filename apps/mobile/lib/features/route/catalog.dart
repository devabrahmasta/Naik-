import 'package:flutter/foundation.dart';
import 'package:geo_core/geo_core.dart';

import '../../core/database/route_database.dart';
import '../../core/database/sqlite_app_database.dart';
import '../map/offline_package.dart';

/// Katalog gunung lokal (PRD US-05). Isinya hanya gunung yang punya minimal
/// satu berkas GPX hasil impor pengguna; tidak ada data jalur bawaan.

class Mountain {
  final String name;
  final List<Trail> trails; // yang terbaru diimpor lebih dulu

  const Mountain({required this.name, required this.trails});

  /// Tinggi tertinggi dari titik GPX semua jalur; null bila GPX tanpa elevasi.
  int? get highestMeters {
    int? best;
    for (final t in trails) {
      final h = t.highestMeters;
      if (h != null && (best == null || h > best)) best = h;
    }
    return best;
  }
}

/// Satu berkas GPX di dalam sebuah gunung.
class Trail {
  final int id; // id baris di tabel routes
  final String name;
  final String mountainName;
  final List<GeoPoint> points;
  final DateTime importedAt;

  const Trail({
    required this.id,
    required this.name,
    required this.mountainName,
    required this.points,
    required this.importedAt,
  });

  int get pointCount => points.length;

  /// Panjang garis GPX (Haversine antar titik berurutan).
  double get distanceKm {
    var meters = 0.0;
    for (var i = 1; i < points.length; i++) {
      meters += ElevationProfileBuilder.distanceMeters(points[i - 1], points[i]);
    }
    return meters / 1000;
  }

  List<double> get _elevations => [
    for (final p in points)
      if (p.ele != null) p.ele!,
  ];

  /// GPX dianggap punya elevasi bila minimal dua titik punya `<ele>`.
  bool get hasElevation => _elevations.length >= 2;

  /// Total naik dari `<ele>` GPX. Perubahan di bawah 3 m diabaikan
  /// (histeresis yang sama dengan PRD L4), supaya getaran kecil tidak terhitung.
  int? get ascentMeters {
    final eles = _elevations;
    if (eles.length < 2) return null;
    var total = 0.0;
    var reference = eles.first;
    for (final e in eles.skip(1)) {
      if (e - reference >= 3) {
        total += e - reference;
        reference = e;
      } else if (reference - e >= 3) {
        reference = e;
      }
    }
    return total.round();
  }

  int? get startMeters => points.first.ele?.round();

  int? get highestMeters {
    final eles = _elevations;
    if (eles.isEmpty) return null;
    return eles.reduce((a, b) => a > b ? a : b).round();
  }

  /// Server paket offline belum ada, jadi semua paket belum bisa diunduh.
  // shortcut: diganti pembacaan catalog.json dari GitHub Releases (US-03).
  bool get packageAvailable => false;

  /// Paket offline jalur ini (US-03).
  // shortcut: alamat unduhan masih contoh (example.invalid); diganti di US-03.
  OfflinePackageManifest get package => OfflinePackageManifest(
    packageId: 'route-$id-v1',
    routeId: 'route-$id',
    areaName: 'Paket $mountainName via $name',
    version: 1,
    estimatedBytes: 34 * 1024 * 1024,
    files: [
      OfflinePackageFile(
        name: 'map.mbtiles',
        type: 'mbtiles',
        sizeBytes: 30 * 1024 * 1024,
        url: 'https://example.invalid/paket/route-$id/map.mbtiles',
      ),
      OfflinePackageFile(
        name: 'elevation.hgt',
        type: 'srtm',
        sizeBytes: 4 * 1024 * 1024,
        url: 'https://example.invalid/paket/route-$id/elevation.hgt',
      ),
    ],
  );
}

/// Memuat katalog dari database dan memberi tahu layar bila isinya berubah.
class CatalogStore extends ChangeNotifier {
  /// Bisa diganti [MemoryRouteDatabase] di tes.
  RouteDatabase database;

  CatalogStore(this.database);

  List<Mountain> mountains = [];

  List<Trail> get allTrails => [for (final m in mountains) ...m.trails];

  List<String> get mountainNames => [for (final m in mountains) m.name];

  Mountain? mountainNamed(String name) {
    for (final m in mountains) {
      if (m.name.toLowerCase() == name.toLowerCase()) return m;
    }
    return null;
  }

  Future<void> load() async {
    List<SavedRoute> rows;
    try {
      rows = await database.loadRoutes();
    } catch (_) {
      rows = []; // database gagal dibuka: katalog kosong, aplikasi tetap jalan
    }
    mountains = _group(rows);
    notifyListeners();
  }

  /// Menyimpan GPX yang sudah lolos [parseGpx], lalu memuat ulang katalog.
  Future<Trail?> save({
    required String mountainName,
    required String routeName,
    required String gpx,
  }) async {
    final id = await database.insertRoute(
      mountainName: mountainName.trim(),
      name: routeName.trim(),
      gpx: gpx,
      importedAt: DateTime.now(),
    );
    await load();
    for (final t in allTrails) {
      if (t.id == id) return t;
    }
    return null;
  }

  Future<void> delete(Trail trail) async {
    await database.deleteRoute(trail.id);
    await load();
  }

  static List<Mountain> _group(List<SavedRoute> rows) {
    final byName = <String, List<Trail>>{};
    final names = <String, String>{}; // huruf kecil -> ejaan asli
    for (final r in rows) {
      final points = routePoints(r.gpx);
      if (points.length < 2) continue; // tidak terjadi bila lolos impor
      final key = r.mountainName.toLowerCase();
      names.putIfAbsent(key, () => r.mountainName);
      byName.putIfAbsent(key, () => []).add(
        Trail(
          id: r.id,
          name: r.name,
          mountainName: names[key]!,
          points: points,
          importedAt: r.importedAt,
        ),
      );
    }
    final list = [
      for (final e in byName.entries)
        Mountain(name: names[e.key]!, trails: e.value),
    ];
    list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return list;
  }
}

/// Titik-titik rute dari teks GPX; kosong bila GPX tidak valid.
List<GeoPoint> routePoints(String gpx) {
  switch (parseGpx(gpx)) {
    case GpxOk(:final route):
      // shortcut: semua segmen digabung jadi satu garis karena layar peta
      // hanya menerima satu daftar titik; ubah bila layar peta mendukung segmen.
      return [for (final segment in route.segments) ...segment];
    case GpxError():
      return const [];
  }
}

/// Satu katalog untuk seluruh aplikasi.
final catalog = CatalogStore(appDatabase);

String formatKm(double km) => km.toStringAsFixed(1).replaceAll('.', ',');

String formatMeters(int meters) {
  final negative = meters < 0;
  final s = meters.abs().toString();
  final grouped = s.length <= 3
      ? s
      : '${s.substring(0, s.length - 3)}.${s.substring(s.length - 3)}';
  return negative ? '-$grouped' : grouped;
}

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
  'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
];

/// Contoh: "5 Des 2026".
String formatDate(DateTime t) => '${t.day} ${_months[t.month - 1]} ${t.year}';
