import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hikenav_mobile/core/database/route_database.dart';
import 'package:hikenav_mobile/features/map/offline_package.dart';
import 'package:hikenav_mobile/features/map/offline_package_manager.dart';
import 'package:hikenav_mobile/features/map/package_catalog.dart';
import 'package:hikenav_mobile/features/route/catalog.dart';
import 'package:hikenav_mobile/features/route/team_trail_download.dart';

const _gpx =
    '<?xml version="1.0"?><gpx version="1.1" creator="tes"><trk><trkseg>'
    '<trkpt lat="-7.45" lon="110.43"><ele>1800</ele></trkpt>'
    '<trkpt lat="-7.44" lon="110.44"><ele>1900</ele></trkpt>'
    '</trkseg></trk></gpx>';

final _bytes = utf8.encode(_gpx);

/// Jalur tim contoh; [sha] default = sha256 asli dari [_gpx].
TeamTrail _team({String? sha}) {
  final pkg = parsePackageCatalog(
    jsonEncode({
      'packages': [
        {
          'packageId': 'merbabu',
          'routeId': 'merbabu',
          'areaName': 'Gunung Merbabu',
          'version': 1,
          'estimatedBytes': 1000,
          'bounds': [110.38, -7.50, 110.48, -7.40],
          'files': [
            {
              'name': 'map.mbtiles',
              'type': 'mbtiles',
              'sizeBytes': 1000,
              'url': 'https://github.com/tim/rilis/map.mbtiles',
            },
          ],
          'trails': [
            {
              'trailId': 'merbabu-selo',
              'mountainName': 'Gunung Merbabu',
              'name': 'Via Selo',
              'sizeBytes': _bytes.length,
              'sha256': sha ?? sha256.convert(_bytes).toString(),
              'url': 'https://github.com/tim/rilis/merbabu-selo.gpx',
            },
          ],
        },
      ],
    }),
  );
  return pkg.single.trails.single;
}

void _ignore(OfflinePackageState _) {}

void main() {
  setUp(() async {
    catalog.database = MemoryRouteDatabase();
    await catalog.load();
  });

  test('sha256 salah: jalur tidak disimpan', () async {
    await expectLater(
      downloadTeamTrail(
        _team(sha: 'a' * 64),
        onState: _ignore,
        manager: OfflinePackageManager(),
        fetchGpx: (_) async => _bytes,
        isReady: (_) async => true,
      ),
      throwsA(isA<TeamTrailException>()),
    );
    expect(catalog.allTrails, isEmpty);
  });

  test('paket sudah siap: hanya GPX yang diunduh, tidak dobel', () async {
    var packageDownloads = 0;
    var gpxDownloads = 0;
    Future<Trail> run() => downloadTeamTrail(
      _team(),
      onState: _ignore,
      manager: OfflinePackageManager(),
      fetchGpx: (_) async {
        gpxDownloads++;
        return _bytes;
      },
      isReady: (_) async => true,
      downloadPackage: (_, _) async => packageDownloads++,
    );

    final trail = await run();
    await run();

    expect(trail.name, 'Via Selo');
    expect(catalog.allTrails.length, 1);
    expect(gpxDownloads, 1);
    expect(packageDownloads, 0);
  });

  test('paket gagal diunduh: pesan diteruskan ke pengguna', () async {
    await expectLater(
      downloadTeamTrail(
        _team(),
        onState: _ignore,
        manager: OfflinePackageManager(),
        fetchGpx: (_) async => _bytes,
        isReady: (_) async => false,
        downloadPackage: (_, onState) async => onState(
          const OfflinePackageState(
            status: OfflinePackageStatus.failed,
            downloadedBytes: 0,
            totalBytes: 1000,
            message: 'Unduhan dibatalkan.',
          ),
        ),
      ),
      throwsA(
        isA<TeamTrailException>().having(
          (e) => e.message,
          'message',
          'Unduhan dibatalkan.',
        ),
      ),
    );
    // GPX tetap tersimpan; tekan lagi nanti cukup melanjutkan paketnya.
    expect(catalog.allTrails.length, 1);
  });
}
