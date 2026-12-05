import 'dart:io';
import 'dart:math' as math;

import 'package:geo_core/geo_core.dart';
import 'package:path_provider/path_provider.dart';

import '../map/offline_package.dart';
import '../route/catalog.dart';

/// Sumber data ketinggian untuk profil elevasi (US-08).
/// Utama: tile SRTM `.hgt` dari paket offline. Cadangan: `<ele>` di GPX.

/// Sudut barat daya tile dari nama berkas SRTM standar.
/// Contoh: "S08E110.hgt" -> (south: -8, west: 110). Nama lain -> null.
({double south, double west})? hgtTileCorner(String fileName) {
  final match = RegExp(
    r'^([NS])(\d{2})([EW])(\d{3})\.hgt$',
    caseSensitive: false,
  ).firstMatch(fileName);
  if (match == null) return null;
  final lat = double.parse(match.group(2)!);
  final lon = double.parse(match.group(4)!);
  return (
    south: match.group(1)!.toUpperCase() == 'S' ? -lat : lat,
    west: match.group(3)!.toUpperCase() == 'W' ? -lon : lon,
  );
}

/// Beberapa tile SRTM sekaligus: dipakai tile yang mencakup titik itu.
class SrtmTiles implements ElevationProvider {
  final List<SrtmElevationRaster> tiles;
  const SrtmTiles(this.tiles);

  /// [files]: nama berkas -> isi. Berkas yang namanya atau ukurannya tidak
  /// cocok dengan SRTM (1201×1201 atau 3601×3601) dilewati.
  static SrtmTiles? fromFiles(Map<String, List<int>> files) {
    final tiles = <SrtmElevationRaster>[];
    files.forEach((name, data) {
      final corner = hgtTileCorner(name);
      final size = math.sqrt(data.length / 2).round();
      if (corner == null || (size != 1201 && size != 3601)) return;
      if (size * size * 2 != data.length) return;
      tiles.add(
        SrtmElevationRaster.fromBytes(
          southLatitude: corner.south,
          westLongitude: corner.west,
          size: size,
          data: data,
        ),
      );
    });
    return tiles.isEmpty ? null : SrtmTiles(tiles);
  }

  @override
  double? elevationAt(double latitude, double longitude) {
    for (final tile in tiles) {
      final e = tile.elevationAt(latitude, longitude);
      if (e != null) return e;
    }
    return null;
  }
}

/// Ketinggian dari `<ele>` GPX, diinterpolasi lurus di sepanjang segmen GPX
/// terdekat. Titik sampel profil (tiap 30 m) bisa jatuh di antara dua titik
/// GPX; tanpa interpolasi profil jadi bertangga dan ETA Tobler terlalu lama.
class GpxElevation implements ElevationProvider {
  final List<GeoPoint> points; // hanya yang punya ele

  GpxElevation(List<GeoPoint> route)
    : points = [
        for (final p in route)
          if (p.ele != null) p,
      ];

  bool get isEmpty => points.length < 2;

  @override
  double? elevationAt(double latitude, double longitude) {
    if (points.isEmpty) return null;
    if (points.length == 1) return points.first.ele;
    // Bidang datar lokal: bujur dikali cos(lintang) supaya skala x dan y sama.
    final k = math.cos(latitude * math.pi / 180);
    var bestDistance = double.infinity;
    var bestEle = points.first.ele!;
    for (var i = 1; i < points.length; i++) {
      final a = points[i - 1], b = points[i];
      final ax = a.lon * k, ay = a.lat, bx = b.lon * k, by = b.lat;
      final px = longitude * k, py = latitude;
      final dx = bx - ax, dy = by - ay;
      final len2 = dx * dx + dy * dy;
      // t = posisi proyeksi titik pada segmen (0 = di a, 1 = di b).
      var t = len2 == 0 ? 0.0 : ((px - ax) * dx + (py - ay) * dy) / len2;
      t = t.clamp(0.0, 1.0);
      final cx = ax + t * dx, cy = ay + t * dy;
      final d = (px - cx) * (px - cx) + (py - cy) * (py - cy);
      if (d < bestDistance) {
        bestDistance = d;
        bestEle = a.ele! + t * (b.ele! - a.ele!);
      }
    }
    return bestEle;
  }
}

/// Membaca semua `.hgt` dari paket offline jalur ini, bila sudah diunduh.
Future<SrtmTiles?> loadPackageSrtm(Trail trail) async {
  try {
    if (!trail.packageAvailable) return null;
    final docs = await getApplicationDocumentsDirectory();
    if (!await isPackageReady(docs, trail.package)) return null;
    final dir = Directory(
      '${docs.path}/packages/${trail.package.packageId}'
      '/v${trail.package.version}',
    );
    final files = <String, List<int>>{};
    for (final entity in dir.listSync()) {
      if (entity is File && entity.path.toLowerCase().endsWith('.hgt')) {
        final name = entity.uri.pathSegments.last;
        files[name] = await entity.readAsBytes();
      }
    }
    return SrtmTiles.fromFiles(files);
  } catch (_) {
    return null; // path_provider tidak ada (tes) atau berkas rusak
  }
}
