import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:geo_core/geo_core.dart';
import 'package:hikenav_mobile/features/map/package_catalog.dart';

/// Satu paket contoh dengan batas [bounds] dan alamat berkas [url].
Map<String, dynamic> packageJson({
  String id = 'merbabu',
  List<double> bounds = const [110.38, -7.50, 110.48, -7.40],
  String url = 'https://github.com/tim/rilis/map.mbtiles',
}) => {
  'packageId': id,
  'routeId': id,
  'areaName': 'Gunung $id',
  'version': 1,
  'estimatedBytes': 1000,
  'bounds': bounds,
  'files': [
    {'name': 'map.mbtiles', 'type': 'mbtiles', 'sizeBytes': 1000, 'url': url},
  ],
};

String catalogText(List<Map<String, dynamic>> packages) =>
    jsonEncode({'packages': packages});

const merbabuRoute = [GeoPoint(-7.45, 110.43), GeoPoint(-7.44, 110.44)];

void main() {
  group('parsePackageCatalog', () {
    test('membaca paket yang valid', () {
      final list = parsePackageCatalog(catalogText([packageJson()]));
      expect(list.length, 1);
      expect(list.first.manifest.packageId, 'merbabu');
      expect(list.first.west, 110.38);
      expect(list.first.north, -7.40);
    });

    test('paket rusak dan alamat non-HTTPS dilewati', () {
      final list = parsePackageCatalog(
        catalogText([
          packageJson(id: 'aman'),
          packageJson(id: 'http', url: 'http://contoh.com/map.mbtiles'),
          packageJson(id: 'batas', bounds: const [1, 2, 3]),
          {'packageId': 'tanpa-berkas'},
        ]),
      );
      expect(list.map((p) => p.manifest.packageId), ['aman']);
    });

    test('membaca jalur tim, melewati jalur yang tidak aman', () {
      final pkg = packageJson()
        ..['trails'] = [
          {
            'trailId': 'merbabu-selo',
            'mountainName': 'Gunung Merbabu',
            'name': 'Via Selo',
            'sizeBytes': 13742,
            'sha256': 'b' * 64,
            'url': 'https://github.com/tim/rilis/merbabu-selo.gpx',
          },
          {
            'trailId': 'http',
            'mountainName': 'Gunung Merbabu',
            'name': 'Via HTTP',
            'sizeBytes': 1,
            'sha256': 'c' * 64,
            'url': 'http://contoh.com/jalur.gpx',
          },
          {'trailId': 'rusak'},
        ];
      final list = parsePackageCatalog(catalogText([pkg]));
      expect(list.single.trails.map((t) => t.name), ['Via Selo']);
      expect(list.single.trails.single.package.packageId, 'merbabu');
    });

    test('paket tanpa trails tetap terbaca', () {
      final list = parsePackageCatalog(catalogText([packageJson()]));
      expect(list.single.trails, isEmpty);
    });

    test('teks bukan JSON: daftar kosong, tidak crash', () {
      expect(parsePackageCatalog('<html>404</html>'), isEmpty);
      expect(parsePackageCatalog('{"lain": 1}'), isEmpty);
    });
  });

  test('covers: semua titik rute harus di dalam batas', () {
    final pkg = parsePackageCatalog(catalogText([packageJson()])).first;
    expect(pkg.covers(merbabuRoute), isTrue);
    expect(
      pkg.covers(const [GeoPoint(-7.45, 110.43), GeoPoint(-7.0, 110.0)]),
      isFalse,
    );
    expect(pkg.covers(const []), isFalse);
  });

  group('PackageCatalog.load', () {
    test('ambil dari internet lalu simpan salinan', () async {
      String? saved;
      final store = PackageCatalog()
        ..readCache = (() async => null)
        ..fetchRemote = (() async => catalogText([packageJson()]))
        ..writeCache = ((text) async => saved = text);

      await store.load();

      expect(store.packageFor(merbabuRoute)?.manifest.packageId, 'merbabu');
      expect(store.message, isNull);
      expect(store.loading, isFalse);
      expect(saved, isNotNull);
    });

    test('tanpa internet: pakai salinan tersimpan', () async {
      final store = PackageCatalog()
        ..readCache = (() async => catalogText([packageJson()]))
        ..fetchRemote = (() async => throw Exception('offline'))
        ..writeCache = ((_) async {});

      await store.load();

      expect(store.packages.length, 1);
      expect(store.message, contains('tersimpan'));
    });

    test(
      'tanpa internet dan tanpa salinan: pesan ajakan sambung internet',
      () async {
        final store = PackageCatalog()
          ..readCache = (() async => null)
          ..fetchRemote = (() async => throw Exception('offline'))
          ..writeCache = ((_) async {});

        await store.load();

        expect(store.packages, isEmpty);
        expect(store.packageFor(merbabuRoute), isNull);
        expect(store.message, contains('internet'));
      },
    );

    test('katalog kosong dari tim: pesan belum ada paket', () async {
      final store = PackageCatalog()
        ..readCache = (() async => null)
        ..fetchRemote = (() async => catalogText([]))
        ..writeCache = ((_) async {});

      await store.load();

      expect(store.message, contains('Belum ada paket'));
    });
  });
}
