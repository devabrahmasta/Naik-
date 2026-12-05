import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:geo_core/geo_core.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'offline_package.dart';

/// Daftar paket peta + SRTM per area dari `catalog.json` di GitHub Releases
/// (PRD US-03, D1, D3). Tanpa backend: hanya satu berkas JSON statis.
///
/// Bentuk `catalog.json`:
/// ```json
/// {
///   "packages": [
///     {
///       "packageId": "merbabu", "routeId": "merbabu", "version": 1,
///       "areaName": "Gunung Merbabu", "estimatedBytes": 36000000,
///       "bounds": [110.38, -7.50, 110.48, -7.40],
///       "files": [
///         {"name": "map.mbtiles", "type": "mbtiles", "sizeBytes": 32000000,
///          "sha256": "...", "url": "https://github.com/.../map.mbtiles"},
///         {"name": "S08E110.hgt", "type": "srtm", "sizeBytes": 25934402,
///          "sha256": "...", "url": "https://github.com/.../S08E110.hgt"}
///       ]
///     }
///   ]
/// }
/// ```
/// `bounds` = [barat, selatan, timur, utara] dalam derajat.
/// Peta harus bernama `map.mbtiles`; tile SRTM memakai nama standar
/// (mis. `S08E110.hgt`) karena sudut tile dibaca dari nama berkas.

// shortcut: alamat rilis mengikuti repo tim; ganti bila Ariz memakai repo lain.
const catalogUrl =
    'https://github.com/devabrahmasta/Naik-/releases/latest/download/catalog.json';

/// Satu paket area dengan batas wilayahnya.
class AreaPackage {
  final OfflinePackageManifest manifest;
  final double west, south, east, north;

  const AreaPackage({
    required this.manifest,
    required this.west,
    required this.south,
    required this.east,
    required this.north,
  });

  /// Paket cocok untuk rute bila semua titik rute ada di dalam batasnya.
  bool covers(List<GeoPoint> route) {
    if (route.isEmpty) return false;
    for (final p in route) {
      if (p.lat < south || p.lat > north || p.lon < west || p.lon > east) {
        return false;
      }
    }
    return true;
  }
}

/// Membaca teks `catalog.json`. Paket yang tidak lengkap atau tidak aman
/// (lihat [OfflinePackageManifest.validate]) dilewati, tidak membuat crash.
List<AreaPackage> parsePackageCatalog(String text) {
  final List<dynamic> items;
  try {
    final json = jsonDecode(text);
    items = (json as Map)['packages'] as List<dynamic>;
  } catch (_) {
    return const [];
  }
  final result = <AreaPackage>[];
  for (final item in items) {
    try {
      final map = Map<String, dynamic>.from(item as Map);
      final manifest = OfflinePackageManifest.fromJson(map);
      final b = (map['bounds'] as List<dynamic>)
          .map((v) => (v as num).toDouble())
          .toList();
      if (!manifest.validate() || b.length != 4) continue;
      // Unduhan hanya lewat HTTPS (PRD Security).
      if (manifest.files.any((f) => !f.url.startsWith('https://'))) continue;
      result.add(
        AreaPackage(
          manifest: manifest,
          west: b[0],
          south: b[1],
          east: b[2],
          north: b[3],
        ),
      );
    } catch (_) {
      continue;
    }
  }
  return result;
}

/// Memuat katalog paket: salinan lokal dulu (bisa offline), lalu versi
/// terbaru dari GitHub Releases bila ada internet.
class PackageCatalog extends ChangeNotifier {
  List<AreaPackage> packages = [];

  /// Pesan untuk pengguna, mis. saat katalog gagal diambil. Null bila aman.
  String? message;
  bool loading = false;

  /// Diganti di tes supaya tidak menyentuh internet atau berkas.
  Future<String> Function() fetchRemote = _fetchRemote;
  Future<String?> Function() readCache = _readCache;
  Future<void> Function(String text) writeCache = _writeCache;

  AreaPackage? packageFor(List<GeoPoint> route) {
    for (final p in packages) {
      if (p.covers(route)) return p;
    }
    return null;
  }

  Future<void> load() async {
    loading = true;
    notifyListeners();
    try {
      final cached = await readCache();
      if (cached != null) packages = parsePackageCatalog(cached);
    } catch (_) {
      // salinan lokal belum ada atau rusak: lanjut ke internet
    }
    try {
      final text = await fetchRemote();
      final fresh = parsePackageCatalog(text);
      packages = fresh;
      message = fresh.isEmpty
          ? 'Belum ada paket offline yang dirilis tim.'
          : null;
      await writeCache(text);
    } catch (_) {
      message = packages.isEmpty
          ? 'Katalog paket belum bisa diambil. Sambungkan internet lalu coba lagi.'
          : 'Memakai katalog paket tersimpan; versi terbaru butuh internet.';
    }
    loading = false;
    notifyListeners();
  }

  static Future<String> _fetchRemote() async {
    final response = await http
        .get(Uri.parse(catalogUrl))
        .timeout(const Duration(seconds: 15));
    // 404 = tim belum mengunggah catalog.json ke rilis, bukan masalah
    // internet. Dianggap katalog kosong supaya pesannya tepat.
    if (response.statusCode == 404) return '{"packages": []}';
    if (response.statusCode != 200) {
      throw HttpException('HTTP ${response.statusCode}');
    }
    return utf8.decode(response.bodyBytes);
  }

  static Future<File> _cacheFile() async {
    final docs = await getApplicationDocumentsDirectory();
    return File('${docs.path}/packages/catalog.json');
  }

  static Future<String?> _readCache() async {
    final file = await _cacheFile();
    return await file.exists() ? file.readAsString() : null;
  }

  static Future<void> _writeCache(String text) async {
    final file = await _cacheFile();
    await file.parent.create(recursive: true);
    await file.writeAsString(text);
  }
}

/// Satu katalog paket untuk seluruh aplikasi.
final packageCatalog = PackageCatalog();
