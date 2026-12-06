import 'dart:io';

import 'package:geo_core/geo_core.dart';
import 'package:path_provider/path_provider.dart';

import '../elevation/elevation_screen.dart';
import '../elevation/elevation_sources.dart';
import '../map/offline_package.dart';
import '../map/package_catalog.dart';
import '../waypoint/waypoint_store.dart';
import 'tracking_models.dart';

/// Aset offline dan waypoint milik satu sesi pendakian pada [SummaryScreen] (US-12).
class SummarySessionAssets {
  final String? mbtilesPath;
  final ProfileResult elevation;
  final List<Waypoint> waypoints;

  const SummarySessionAssets({
    this.mbtilesPath,
    required this.elevation,
    this.waypoints = const [],
  });
}

/// Mengambil titik jejak aktual sesi; fallback ke fix lolos gating jika
/// `trackPoints` kosong (kompatibel dengan sesi lama / data uji).
List<GeoPoint> sessionTrackGeoPoints(TrackingSessionSnapshot session) {
  if (session.trackPoints.isNotEmpty) {
    return [for (final point in session.trackPoints) point.point];
  }
  return [
    for (final row in session.fixLogs)
      if (row.passed)
        GeoPoint(
          row.fix.latitude,
          row.fix.longitude,
          row.fix.altitude,
          row.fix.timestamp,
        ),
  ];
}

/// Menyaring waypoint yang ditandai selama rentang waktu sesi pendakian.
List<Waypoint> filterSessionWaypoints(
  TrackingSessionSnapshot session,
  List<Waypoint> all, {
  DateTime? now,
}) {
  final end = session.endedAt ?? now ?? DateTime.now();
  final startWindow = session.startedAt.subtract(const Duration(seconds: 5));
  final endWindow = end.add(const Duration(seconds: 5));
  return [
    for (final wp in all)
      if (!wp.time.isBefore(startWindow) && !wp.time.isAfter(endWindow)) wp,
  ];
}

/// Membangun profil elevasi dari SRTM jika tersedia; bila tidak, dari tinggi GNSS.
ProfileResult buildSessionProfile(
  String routeName,
  List<GeoPoint> points,
  ElevationProvider? srtm,
) {
  if (points.length < 2) {
    return const ProfileResult(null, fromSrtm: false);
  }
  final route = Route(routeName, [points]);
  if (srtm != null) {
    final profile = ElevationProfileBuilder.build(
      route: route,
      elevationProvider: srtm,
    );
    if (profile != null) {
      return ProfileResult(profile, fromSrtm: true);
    }
  }
  final gnss = GpxElevation(points);
  if (gnss.isEmpty) {
    return const ProfileResult(null, fromSrtm: false);
  }
  return ProfileResult(
    ElevationProfileBuilder.build(route: route, elevationProvider: gnss),
    fromSrtm: false,
  );
}

Future<SrtmTiles?> _loadSrtmFromDir(Directory dir) async {
  if (!await dir.exists()) return null;
  final files = <String, List<int>>{};
  for (final entity in dir.listSync()) {
    if (entity is File && entity.path.toLowerCase().endsWith('.hgt')) {
      final name = entity.uri.pathSegments.last;
      files[name] = await entity.readAsBytes();
    }
  }
  return SrtmTiles.fromFiles(files);
}

String? _existingMbtilesInDir(Directory dir) {
  final defaultFile = File('${dir.path}${Platform.pathSeparator}map.mbtiles');
  if (defaultFile.existsSync()) return defaultFile.path;
  if (!dir.existsSync()) return null;
  for (final entity in dir.listSync()) {
    if (entity is File && entity.path.toLowerCase().endsWith('.mbtiles')) {
      return entity.path;
    }
  }
  return null;
}

/// Mencari berkas `.mbtiles` dan tile `.hgt` lokal yang mencakup titik jejak.
Future<({String? mbtilesPath, SrtmTiles? srtm})> findOfflineAssetsForPoints(
  List<GeoPoint> points, {
  Directory? documentsDirectory,
}) async {
  if (points.isEmpty) return (mbtilesPath: null, srtm: null);
  try {
    final docs =
        documentsDirectory ?? await getApplicationDocumentsDirectory();
    final packagesRoot = Directory(
      '${docs.path}${Platform.pathSeparator}packages',
    );
    if (!await packagesRoot.exists()) {
      return (mbtilesPath: null, srtm: null);
    }

    var catalogEntries = packageCatalog.packages;
    if (catalogEntries.isEmpty) {
      final cacheFile = File(
        '${packagesRoot.path}${Platform.pathSeparator}catalog.json',
      );
      if (await cacheFile.exists()) {
        catalogEntries = parsePackageCatalog(await cacheFile.readAsString());
      }
    }

    for (final pkg in catalogEntries) {
      if (!pkg.covers(points)) continue;
      if (!await isPackageReady(docs, pkg.manifest)) continue;
      final dir = Directory(
        '${packagesRoot.path}${Platform.pathSeparator}'
        '${pkg.manifest.packageId}${Platform.pathSeparator}'
        'v${pkg.manifest.version}',
      );
      return (
        mbtilesPath: _existingMbtilesInDir(dir),
        srtm: await _loadSrtmFromDir(dir),
      );
    }

    // Cadangan mode pesawat bila cache catalog.json belum pernah tersimpan:
    // pindai folder paket lokal dan cocokkan cakupan tile .hgt dengan jejak.
    for (final pkgDir in packagesRoot.listSync()) {
      if (pkgDir is! Directory) continue;
      final name = pkgDir.uri.pathSegments
          .where((s) => s.isNotEmpty)
          .lastOrNull;
      if (name == null || name.startsWith('.')) continue;
      for (final verDir in pkgDir.listSync()) {
        if (verDir is! Directory) continue;
        final srtm = await _loadSrtmFromDir(verDir);
        if (srtm == null) continue;
        final covered = points.any(
          (p) => srtm.elevationAt(p.lat, p.lon) != null,
        );
        if (covered) {
          return (
            mbtilesPath: _existingMbtilesInDir(verDir),
            srtm: srtm,
          );
        }
      }
    }
  } catch (_) {
    // path_provider tidak tersedia di lingkungan widget test atau paket rusak.
  }
  return (mbtilesPath: null, srtm: null);
}

/// Memuat seluruh aset pendukung layar Ringkasan (peta, SRTM, waypoint).
Future<SummarySessionAssets> loadSessionAssets(
  TrackingSessionSnapshot session, {
  WaypointStore? store,
  Directory? documentsDirectory,
}) async {
  final activeStore = store ?? waypointStore;
  await activeStore.load();
  final waypoints = filterSessionWaypoints(session, activeStore.waypoints.value);
  final points = sessionTrackGeoPoints(session);
  final areaPoints = [
    ...points,
    for (final wp in waypoints) GeoPoint(wp.lat, wp.lon),
  ];
  final assets = await findOfflineAssetsForPoints(
    areaPoints,
    documentsDirectory: documentsDirectory,
  );
  final profile = buildSessionProfile(
    session.routeName ?? 'Pendakian',
    points,
    assets.srtm,
  );
  return SummarySessionAssets(
    mbtilesPath: assets.mbtilesPath,
    elevation: profile,
    waypoints: waypoints,
  );
}
