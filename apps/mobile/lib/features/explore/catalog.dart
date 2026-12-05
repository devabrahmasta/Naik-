import 'package:geo_core/geo_core.dart';

import '../map/offline_package.dart';

/// Katalog gunung dan jalur yang tampil di Beranda, Jelajah, dan Unduhan.
// shortcut: data ditulis tetap di kode dan angkanya perkiraan (belum diverifikasi
// lapangan); ganti dengan katalog dari paket offline bila PRD sudah memutuskannya.

class Mountain {
  final String id;
  final String name;
  final String province;
  final int heightMeters;
  final String photo;
  final List<Trail> trails;

  const Mountain({
    required this.id,
    required this.name,
    required this.province,
    required this.heightMeters,
    required this.photo,
    required this.trails,
  });
}

class Trail {
  final String id;
  final String name;
  final String mountainName;
  final double distanceKm;
  final String duration;
  final int ascentMeters;
  final int basecampMeters;
  final String difficulty;
  final String photo;
  final String description;
  final List<String> posts;
  final GeoPoint basecamp; // perkiraan, untuk mode simulasi
  final GeoPoint summit; // perkiraan, untuk mode simulasi

  const Trail({
    required this.id,
    required this.name,
    required this.mountainName,
    required this.distanceKm,
    required this.duration,
    required this.ascentMeters,
    required this.basecampMeters,
    required this.difficulty,
    required this.photo,
    required this.description,
    required this.posts,
    required this.basecamp,
    required this.summit,
  });

  /// Garis jalur buatan basecamp -> puncak, hanya untuk mode simulasi.
  List<GeoPoint> get simulatedRoute => syntheticTrail(basecamp, summit);

  /// Server paket offline belum ada, jadi semua paket belum bisa diunduh.
  // shortcut: ubah jadi true per jalur setelah .mbtiles jalur itu diunggah.
  bool get packageAvailable => false;

  /// Paket offline jalur ini (US-03).
  // shortcut: alamat unduhan masih contoh (example.invalid) seperti demo Ariz;
  // ganti dengan server paket tim bila sudah ada.
  OfflinePackageManifest get package => OfflinePackageManifest(
    packageId: '$id-v1',
    routeId: id,
    areaName: 'Paket $mountainName via $name',
    version: 1,
    estimatedBytes: 34 * 1024 * 1024,
    files: [
      OfflinePackageFile(
        name: 'map.mbtiles',
        type: 'mbtiles',
        sizeBytes: 30 * 1024 * 1024,
        url: 'https://example.invalid/paket/$id/map.mbtiles',
      ),
      OfflinePackageFile(
        name: 'elevation.hgt',
        type: 'srtm',
        sizeBytes: 4 * 1024 * 1024,
        url: 'https://example.invalid/paket/$id/elevation.hgt',
      ),
    ],
  );
}

String formatKm(double km) => km.toStringAsFixed(1).replaceAll('.', ',');

String formatMeters(int meters) {
  final s = meters.toString();
  if (s.length <= 3) return s;
  return '${s.substring(0, s.length - 3)}.${s.substring(s.length - 3)}';
}

const mountains = [
  Mountain(
    id: 'merbabu',
    name: 'Gunung Merbabu',
    province: 'Jawa Tengah',
    heightMeters: 3145,
    photo: 'merbabu-view.jpg',
    trails: [
      Trail(
        id: 'merbabu-selo',
        name: 'Jalur Selo',
        mountainName: 'Merbabu',
        distanceKm: 9.2,
        duration: '6 j',
        ascentMeters: 1300,
        basecampMeters: 1840,
        difficulty: 'Sedang',
        photo: 'merbabu-sabana.jpg',
        description:
            'Jalur favorit dengan sabana luas dan pemandangan Merapi. '
            'Tanjakan bertahap, cocok untuk pendaki pemula yang sudah terbiasa jalan jauh.',
        posts: [
          'Basecamp Selo',
          'Pos 1 Dok Malang',
          'Pos 2 Pandean',
          'Sabana 1',
          'Sabana 2',
          'Puncak Kenteng Songo',
        ],
        basecamp: GeoPoint(-7.4925, 110.4430),
        summit: GeoPoint(-7.4549, 110.4400),
      ),
      Trail(
        id: 'merbabu-suwanting',
        name: 'Jalur Suwanting',
        mountainName: 'Merbabu',
        distanceKm: 8.5,
        duration: '7 j',
        ascentMeters: 1600,
        basecampMeters: 1350,
        difficulty: 'Sulit',
        photo: 'merbabu-suwanting.jpg',
        description: 'Jalur hutan yang terjal dengan sumber air di Pos 3. Lebih sepi dan menantang.',
        posts: [
          'Basecamp Suwanting',
          'Pos 1 Lembah Lempong',
          'Pos 2 Bendera',
          'Pos 3 Dampo Awang',
          'Puncak Trianggulasi',
        ],
        basecamp: GeoPoint(-7.4700, 110.4100),
        summit: GeoPoint(-7.4549, 110.4400),
      ),
      Trail(
        id: 'merbabu-thekelan',
        name: 'Jalur Thekelan',
        mountainName: 'Merbabu',
        distanceKm: 10.5,
        duration: '7 j',
        ascentMeters: 1500,
        basecampMeters: 1600,
        difficulty: 'Sedang',
        photo: 'merbabu-green.jpg',
        description: 'Jalur klasik dari sisi utara melewati banyak pos dan punggungan panjang.',
        posts: [
          'Basecamp Thekelan',
          'Pos Pending',
          'Pos Pereng Putih',
          'Pos Gumuk Mentul',
          'Puncak Syarif',
        ],
        basecamp: GeoPoint(-7.4180, 110.4500),
        summit: GeoPoint(-7.4500, 110.4380),
      ),
      Trail(
        id: 'merbabu-wekas',
        name: 'Jalur Wekas',
        mountainName: 'Merbabu',
        distanceKm: 7.5,
        duration: '5 j',
        ascentMeters: 1400,
        basecampMeters: 1700,
        difficulty: 'Sedang',
        photo: 'merbabu-view.jpg',
        description:
            'Jalur terpendek dari sisi utara dengan area kemah luas di Pos 2.',
        posts: ['Basecamp Wekas', 'Pos 1', 'Pos 2 Wekas', 'Puncak Syarif'],
        basecamp: GeoPoint(-7.4230, 110.4250),
        summit: GeoPoint(-7.4500, 110.4380),
      ),
    ],
  ),
  Mountain(
    id: 'sindoro',
    name: 'Gunung Sindoro',
    province: 'Jawa Tengah',
    heightMeters: 3153,
    photo: 'sindoro.jpg',
    trails: [
      Trail(
        id: 'sindoro-kledung',
        name: 'Jalur Kledung',
        mountainName: 'Sindoro',
        distanceKm: 7.0,
        duration: '6 j',
        ascentMeters: 1750,
        basecampMeters: 1400,
        difficulty: 'Sedang',
        photo: 'sindoro.jpg',
        description:
            'Jalur paling populer ke Sindoro dari Kledung, Temanggung.',
        posts: [
          'Basecamp Kledung',
          'Pos 1',
          'Pos 2',
          'Pos 3',
          'Puncak Sindoro',
        ],
        basecamp: GeoPoint(-7.3270, 110.0250),
        summit: GeoPoint(-7.3000, 109.9970),
      ),
    ],
  ),
  Mountain(
    id: 'sumbing',
    name: 'Gunung Sumbing',
    province: 'Jawa Tengah',
    heightMeters: 3371,
    photo: 'sumbing.jpg',
    trails: [
      Trail(
        id: 'sumbing-garung',
        name: 'Jalur Garung',
        mountainName: 'Sumbing',
        distanceKm: 8.0,
        duration: '8 j',
        ascentMeters: 1900,
        basecampMeters: 1500,
        difficulty: 'Sulit',
        photo: 'sumbing.jpg',
        description: 'Jalur terjal berbatu dari Garung, Wonosobo.',
        posts: [
          'Basecamp Garung',
          'Pos 1 Malim',
          'Pos 2 Genus',
          'Pos 3 Seduplak Roto',
          'Puncak Buntu',
        ],
        basecamp: GeoPoint(-7.3620, 110.0270),
        summit: GeoPoint(-7.3840, 110.0700),
      ),
    ],
  ),
];

List<Trail> get allTrails => [for (final m in mountains) ...m.trails];
