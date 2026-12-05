/// Satu berkas GPX yang sudah diimpor pengguna (US-05).
class SavedRoute {
  final int id;
  final String mountainName;
  final String name;
  final String gpx; // isi berkas GPX apa adanya
  final DateTime importedAt;

  const SavedRoute({
    required this.id,
    required this.mountainName,
    required this.name,
    required this.gpx,
    required this.importedAt,
  });
}

/// Penyimpanan katalog gunung lokal. Isi nyata: [SqliteAppDatabase].
abstract class RouteDatabase {
  /// Semua jalur, yang terbaru diimpor lebih dulu.
  Future<List<SavedRoute>> loadRoutes();

  /// Menyimpan GPX ke gunung [mountainName]. Bila gunung dengan nama yang
  /// sama (tanpa melihat huruf besar/kecil) sudah ada, jalur masuk ke sana.
  /// Mengembalikan id jalur baru.
  Future<int> insertRoute({
    required String mountainName,
    required String name,
    required String gpx,
    required DateTime importedAt,
  });

  /// Menghapus satu jalur. Gunung yang tidak punya jalur lagi ikut hilang.
  Future<void> deleteRoute(int id);
}

/// Versi di memori, dipakai di tes.
class MemoryRouteDatabase implements RouteDatabase {
  final List<SavedRoute> _routes = [];
  int _nextId = 1;

  @override
  Future<List<SavedRoute>> loadRoutes() async {
    final list = [..._routes];
    list.sort((a, b) => b.importedAt.compareTo(a.importedAt));
    return list;
  }

  @override
  Future<int> insertRoute({
    required String mountainName,
    required String name,
    required String gpx,
    required DateTime importedAt,
  }) async {
    // Pakai ejaan gunung yang sudah tersimpan bila namanya sama.
    final same = _routes.where(
      (r) => r.mountainName.toLowerCase() == mountainName.toLowerCase(),
    );
    final id = _nextId++;
    _routes.add(
      SavedRoute(
        id: id,
        mountainName: same.isEmpty ? mountainName : same.first.mountainName,
        name: name,
        gpx: gpx,
        importedAt: importedAt,
      ),
    );
    return id;
  }

  @override
  Future<void> deleteRoute(int id) async {
    _routes.removeWhere((r) => r.id == id);
  }
}
