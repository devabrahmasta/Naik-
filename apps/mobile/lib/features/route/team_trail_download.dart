import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:geo_core/geo_core.dart';
import 'package:http/http.dart' as http;

import '../map/offline_package.dart';
import '../map/offline_package_manager.dart';
import '../map/package_catalog.dart';
import 'catalog.dart';

/// Gagal mengunduh jalur tim; [message] siap ditampilkan ke pengguna.
class TeamTrailException implements Exception {
  final String message;
  const TeamTrailException(this.message);

  @override
  String toString() => message;
}

/// Jalur tim yang sudah tersimpan di katalog lokal (nama gunung dan nama
/// jalur sama, huruf besar/kecil diabaikan). Null bila belum diunduh.
Trail? savedTeamTrail(TeamTrail team) {
  for (final t in catalog.allTrails) {
    if (t.mountainName.toLowerCase() == team.mountainName.toLowerCase() &&
        t.name.toLowerCase() == team.name.toLowerCase()) {
      return t;
    }
  }
  return null;
}

/// Satu tombol "Unduh untuk offline": GPX jalur, lalu paket peta + SRTM.
///
/// 1. Unduh GPX, cek sha256, cek isinya dengan `parseGpx`.
/// 2. Simpan ke katalog lokal (dilewati bila sudah ada).
/// 3. Unduh paket area (dilewati bila sudah siap di HP).
///
/// Melempar [TeamTrailException] bila salah satu langkah gagal atau batal.
/// Parameter fungsi bisa diganti di tes supaya tidak butuh internet.
Future<Trail> downloadTeamTrail(
  TeamTrail team, {
  required PackageStateListener onState,
  required OfflinePackageManager manager,
  Future<List<int>> Function(String url) fetchGpx = _fetchBytes,
  Future<bool> Function(OfflinePackageManifest manifest)? isReady,
  Future<void> Function(
    OfflinePackageManifest manifest,
    PackageStateListener onState,
  )?
  downloadPackage,
}) async {
  // 1 + 2. Jalur GPX.
  var trail = savedTeamTrail(team);
  if (trail == null) {
    onState(
      OfflinePackageState(
        status: OfflinePackageStatus.downloading,
        downloadedBytes: 0,
        totalBytes: team.sizeBytes,
        message: 'Mengunduh jalur...',
      ),
    );
    final List<int> bytes;
    try {
      bytes = await fetchGpx(team.url);
    } catch (_) {
      throw const TeamTrailException(
        'Jalur tidak bisa diunduh. Periksa internet lalu coba lagi.',
      );
    }
    if (sha256.convert(bytes).toString() != team.sha256) {
      throw const TeamTrailException(
        'Berkas jalur rusak atau berubah. Coba lagi nanti.',
      );
    }
    final gpx = utf8.decode(bytes, allowMalformed: true);
    if (parseGpx(gpx) is! GpxOk) {
      throw const TeamTrailException('Berkas jalur tidak bisa dibaca.');
    }
    trail = await catalog.save(
      mountainName: team.mountainName,
      routeName: team.name,
      gpx: gpx,
    );
    if (trail == null) {
      throw const TeamTrailException('Jalur gagal disimpan.');
    }
  }

  // 3. Paket peta + SRTM untuk area jalur.
  final ready = await (isReady ?? manager.isReady)(team.package);
  if (ready) return trail;

  var last = const OfflinePackageState.initial();
  void listen(OfflinePackageState state) {
    last = state;
    onState(state);
  }

  if (downloadPackage != null) {
    await downloadPackage(team.package, listen);
  } else {
    await manager.download(manifest: team.package, onState: listen);
  }
  if (last.status != OfflinePackageStatus.ready) {
    throw TeamTrailException(
      last.message ?? 'Peta offline gagal diunduh. Coba lagi.',
    );
  }
  return trail;
}

Future<List<int>> _fetchBytes(String url) async {
  final response = await http
      .get(Uri.parse(url), headers: {'User-Agent': 'HikeNav/1.0'})
      .timeout(const Duration(seconds: 20));
  if (response.statusCode != 200) {
    throw HttpException('HTTP ${response.statusCode}');
  }
  return response.bodyBytes;
}
