import 'dart:io';

/// Berkas di folder `data/` proyek. Tes bisa dijalankan dari akar proyek
/// (`dart test packages/geo_core`) maupun dari dalam `packages/geo_core`.
File dataFile(String path) {
  final fromPackage = File('../../data/$path');
  return fromPackage.existsSync() ? fromPackage : File('data/$path');
}
