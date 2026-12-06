# Tasks: HikeNav V1 — Task Breakdown Tim (Deva, Lintang, Ariz)

Daftar tugas disusun berurutan sesuai ketergantungan di [plan.md](plan.md) dan [capability-map.md](../spec/capability-map.md). Setiap tugas dibatasi maksimal 5 file dan mencantumkan kriteria selesai serta perintah verifikasi sesuai lingkungan kerja pemiliknya.

---

## Prasyarat Bersama (Checkpoint 0)

- [ ] Task: [Semua] Sepakati skema `catalog.json` GitHub Releases dan konfirmasi akhir skema SQLite `v2` (sensor baterai sudah diputuskan memakai native)
  Acceptance:
  - Skema JSON `catalog.json` kompatibel penuh dengan `OfflinePackageManifest` (`offline_package.dart`).
  - Kontrak `MethodChannel` baterai memakai `BatteryManager` Android native di `GnssChannelPlugin.kt` / `gnss_channel.dart` (tanpa dependency eksternal).
  - Desain kolom tabel SQLite `mountains` dan `routes` disetujui tim sebelum migrasi dijalankan.
  Verify:
  - Tinjau kecocokan field `OfflinePackageManifest.fromJson` dengan contoh JSON di `tools/data_prep/catalog_template.json`.
  Files:
  - `apps/mobile/lib/features/map/offline_package.dart`
  - `apps/mobile/lib/core/database/sqlite_app_database.dart`

---

## Gelombang 1 — Pondasi Independen (Paralel)

### Jalur Ariz (Dart SDK Standalone — Tanpa Flutter SDK)

- [x] Task: [Ariz] Tambah ekstraksi metadata ringkasan rute GPX di `packages/geo_core` (`geo-core-metadata`)
  Acceptance:
  - Tersedia tipe ringkasan pure-Dart (mis. `RouteSummary`) dan fungsi pembangunnya di `packages/geo_core` yang menghitung jumlah titik, jumlah segmen, jarak total (meter), rentang elevasi min/max (jika `<ele>` tersedia), dan rentang waktu awal/akhir (jika `<time>` tersedia).
  - Menangani kasus rute kosong atau titik tanpa elevasi/waktu tanpa melempar exception.
  - Diekspor dari `packages/geo_core/lib/geo_core.dart` dan dilengkapi unit test pada berbagai kasus GPX.
  Verify:
  - `dart analyze packages/geo_core`
  - `dart test packages/geo_core/test/gpx_test.dart`
  Files:
  - `packages/geo_core/lib/src/gpx.dart`
  - `packages/geo_core/lib/geo_core.dart`
  - `packages/geo_core/test/gpx_test.dart`

- [x] Task: [Ariz] Kalibrasi dan kunci parameter `D5` melalui replay log CSV (`geo-core-metadata`)
  Acceptance:
  - Parameter `A_max`, `T_min`, `k`, batas kecepatan/loncatan, dan ambang off-route di `NavigationMonitor` terverifikasi terhadap `merbabu_selo_sample.csv` dan `contoh-sintetis-keluar-jalur.csv`.
  - Nilai hasil kalibrasi memenuhi target latensi alarm `K1` (`<= 20` detik) dan alarm palsu `K2` (`<= 1 per 5 km`) serta tidak merusak test alarm yang ada.
  Verify:
  - `dart analyze packages/geo_core`
  - `dart test packages/geo_core`
  Files:
  - `packages/geo_core/lib/src/navigation_monitor.dart`
  - `packages/geo_core/test/off_route_alarm_test.dart`
  - `data/logs/merbabu_selo_sample.csv`

- [x] Task: [Ariz] Siapkan paket spasial Merbabu, `catalog.json`, unggahan GitHub Releases, dan GPX uji (`data-prep-packages`)
  Acceptance:
  - [x] `tools/data_prep/README.md` terdokumentasi langkah konkret memotong `.mbtiles` Merbabu via QGIS (zoom `12–16`) dan mengunduh tile `.hgt` dari AWS Terrain Tiles beserta perhitungan checksum SHA-256.
  - [x] Berkas `catalog_template.json` / `catalog.json` berisi manifest Merbabu nyata dengan URL aset **GitHub Releases**, `sha256`, dan `sizeBytes` terverifikasi.
  - [x] Tersedia minimal 2 berkas `.gpx` jalur Gunung Merbabu yang valid di `data/routes/` untuk uji fitur multi-GPX per gunung.
  Verify:
  - [x] Validasi parse setiap `.gpx` baru melalui test atau `dart test packages/geo_core`.
  - [x] Verifikasi dengan `Invoke-WebRequest` / browser bahwa URL `.mbtiles`, `.hgt`, dan `catalog.json` di GitHub Releases mengembalikan HTTP `200` dan hash SHA-256 cocok.
  Files:
  - `tools/data_prep/README.md`
  - `tools/data_prep/catalog_template.json` `[baru]`
  - `data/routes/merbabu-selo.gpx` `[baru]`
  - `data/routes/merbabu-suwanting.gpx` `[baru]`

### Jalur Deva (Flutter SDK — Katalog Gunung & Multi-GPX)

- [ ] Task: [Deva] Migrasi `SqliteAppDatabase` ke versi 2 untuk tabel `mountains` dan `routes` (`gpx-mountain-catalog`)
  Acceptance:
  - `SqliteAppDatabase` naik ke `version: 2` dengan `onUpgrade` non-destruktif yang mempertahankan tabel `waypoints` dan `fix_log`.
  - Tabel `mountains` (`id`, `name` unik case-insensitive/trimmed, `created_at`) dan `routes` (`id`, `mountain_id`, `name`, `file_name`, `gpx_content`, `distance_meters`, `point_count`, `imported_at`) terbentuk rapi dengan foreign key.
  - Tersedia repository/store (`MountainCatalogRepository`) untuk tambah/pilih gunung, tambah GPX ke gunung, ambil daftar gunung yang memiliki `>= 1` GPX, dan ambil daftar GPX milik suatu gunung.
  Verify:
  - `flutter analyze apps/mobile`
  - `flutter test apps/mobile/test/mountain_catalog_test.dart`
  Files:
  - `apps/mobile/lib/core/database/sqlite_app_database.dart`
  - `apps/mobile/lib/features/route/mountain_catalog_repository.dart` `[baru]`
  - `apps/mobile/test/mountain_catalog_test.dart` `[baru]`

- [ ] Task: [Deva] Perbarui alur impor GPX (pilih/ketik gunung) dan bangun UI Katalog Gunung Lokal (`gpx-mountain-catalog`)
  Acceptance:
  - Saat mengimpor berkas `.gpx` (`pickGpxFile` / `openGpxText`), pengguna diminta memilih nama gunung yang sudah ada atau mengetik nama gunung baru sebelum rute disimpan ke SQLite.
  - `MountainCatalogScreen` hanya menampilkan gunung yang sudah memiliki minimal 1 file `.gpx` terimpor (kosong jika belum pernah impor, disertai tombol CTA impor GPX).
  - Memilih sebuah gunung menampilkan seluruh daftar `.gpx` miliknya beserta ringkasan (jarak, titik, tanggal impor) untuk dipilih dan dibuka di `OfflineMapScreen`.
  Verify:
  - `flutter analyze apps/mobile`
  - `flutter test apps/mobile/test/mountain_catalog_ui_test.dart`
  Files:
  - `apps/mobile/lib/features/route/gpx_import.dart`
  - `apps/mobile/lib/features/route/mountain_catalog_screen.dart` `[baru]`
  - `apps/mobile/test/mountain_catalog_ui_test.dart` `[baru]`

### Jalur Lintang (Flutter SDK & Kotlin — Tracking Flow & Baterai)

- [ ] Task: [Lintang] Hubungkan `TrackingController`, `TrackingControlsSheet`, dan `TrackingBackGuard` ke `OfflineMapScreen` (`tracking-battery-flow`)
  Acceptance:
  - Pengguna dapat memulai, menjeda, melanjutkan, dan mengakhiri perekaman jalur langsung dari layar peta `OfflineMapScreen` dengan proteksi tombol Back (`TrackingBackGuard`).
  - Saat `OfflineMapScreen` dibuka dengan sesi aktif yang belum selesai (`checkRecoverableSession`), pengguna ditawari memulihkan atau membuang sesi tersebut.
  - Perekaman menulis titik ke `TrackingStorage` tanpa memutus navigasi peta offline yang ada.
  Verify:
  - `flutter analyze apps/mobile`
  - `flutter test apps/mobile/test/offline_map_screen_test.dart`
  Files:
  - `apps/mobile/lib/features/map/map_screen.dart`
  - `apps/mobile/lib/features/tracking/tracking_controls_sheet.dart`
  - `apps/mobile/test/offline_map_screen_test.dart`

- [x] Task: [Lintang] Implementasikan sensor persentase baterai & banner hemat baterai `<= 15%` (`tracking-battery-flow`)
  Acceptance:
  - Tersedia pembacaan persentase baterai & status pengisian daya dari Android native (`BatteryManager` lewat `GnssChannelPlugin.kt` & `gnss_channel.dart`, tanpa dependency baru).
  - Saat perekaman aktif dan baterai `<= 15%` (dan tidak sedang diisi ulang), `LowBatteryBanner` tampil secara non-intrusif di atas sheet/peta tanpa menghentikan perekaman, dan bisa ditutup (*dismiss*) sementara atau hilang saat baterai terisi ulang.
  - Cakupan widget test menguji kondisi `16%` (tidak tampil), `15%` (tampil), dan `<= 15%` saat charging (tidak tampil / hilang).
  Verify:
  - `flutter analyze apps/mobile`
  - `flutter test apps/mobile/test/tracking_controls_sheet_test.dart`
  Files:
  - `apps/mobile/android/app/src/main/kotlin/com/hikenav/hikenav_mobile/GnssChannelPlugin.kt`
  - `apps/mobile/lib/core/platform/gnss_channel.dart`
  - `apps/mobile/lib/features/tracking/low_battery_banner.dart` `[baru]`
  - `apps/mobile/lib/features/tracking/tracking_controls_sheet.dart`
  - `apps/mobile/test/tracking_controls_sheet_test.dart`

---

## Gelombang 2 — Integrasi Fitur Inti (Paralel Deva & Lintang)

- [ ] Task: [Deva] Ganti `demoPackage` placeholder dengan `catalog.json` GitHub Releases dan sambungkan aset terunduh ke peta (`offline-package-wiring`)
  Acceptance:
  - `PackageCatalogService` mengambil dan mengurai `catalog.json` statis dari URL GitHub Releases (dengan fallback pesan ramah bahasa Indonesia saat offline dan deteksi paket yang sudah tersimpan di lokal via `OfflinePackageManager.isReady`).
  - `main.dart` tidak lagi memakai URL `https://example.invalid/...`, melainkan membuka daftar paket dari katalog GitHub Releases / paket lokal terpasang.
  - Berkas `.mbtiles` dan `.hgt` dari paket yang siap otomatis diteruskan saat membuka `OfflineMapScreen` atau `MountainCatalogScreen`.
  Verify:
  - `flutter analyze apps/mobile`
  - `flutter test apps/mobile/test/offline_package_test.dart`
  Files:
  - `apps/mobile/lib/features/map/package_catalog_service.dart` `[baru]`
  - `apps/mobile/lib/features/map/package_download_screen.dart`
  - `apps/mobile/lib/main.dart`
  - `apps/mobile/test/offline_package_test.dart`

- [ ] Task: [Deva] Bangun UI Profil Elevasi SRTM dan Estimasi Waktu Tobler per segmen (`elevation-eta-ui`)
  Acceptance:
  - Tersedia modul `apps/mobile/lib/features/elevation/` yang menerima `geo.Route` dan path berkas `.hgt` lokal (memakai `ElevationProfileBuilder`, `SrtmElevationRaster`, dan `ToblerEta` dari `packages/geo_core`).
  - Menampilkan total jarak, total tanjakan/turunan, elevasi min/maks, estimasi waktu tempuh total, grafik profil elevasi 2D, dan rincian ETA per segmen.
  - Jika berkas `.hgt` belum tersedia atau `dataComplete == false`, tampilkan pesan status informatif tanpa crash, dapat dibuka langsung dari `OfflineMapScreen`.
  Verify:
  - `flutter analyze apps/mobile`
  - `flutter test apps/mobile/test/elevation_profile_ui_test.dart`
  Files:
  - `apps/mobile/lib/features/elevation/elevation_profile_sheet.dart` `[baru]`
  - `apps/mobile/lib/features/elevation/elevation_chart_painter.dart` `[baru]`
  - `apps/mobile/lib/features/map/map_screen.dart`
  - `apps/mobile/test/elevation_profile_ui_test.dart` `[baru]`

- [x] Task: [Lintang] Bangun Layar Ringkasan Pasca-Pendakian (`summary-history-ui`, `US-12`)
  Acceptance:
  - Ketika pengguna menekan Akhiri pada `TrackingControlsSheet` (`stopRecording()`), aplikasi menampilkan `HikeSummaryScreen` berisi statistik sesi (`TrackingSessionSnapshot`: nama rute, tanggal/waktu, durasi bergerak, jarak total, jumlah titik terekam).
  - Tersedia tombol cepat untuk mengekspor GPX/CSV hasil rekaman serta tombol menuju Riwayat atau kembali ke Beranda.
  Verify:
  - `flutter analyze apps/mobile`
  - `flutter test apps/mobile/test/hike_summary_ui_test.dart`
  Files:
  - `apps/mobile/lib/features/tracking/hike_summary_screen.dart` `[baru]`
  - `apps/mobile/lib/features/tracking/tracking_controls_sheet.dart`
  - `apps/mobile/test/hike_summary_ui_test.dart` `[baru]`

- [x] Task: [Lintang] Bangun Layar Daftar Riwayat Pendakian Lokal & tautan Beranda (`summary-history-ui`, `US-12`)
  Acceptance:
  - `HikeHistoryScreen` memuat daftar sesi selesai dari `TrackingStorage.loadCompletedSessions()` secara lokal, terurut dari yang terbaru, dan mendukung buka detail statistik / pratinjau jejak atau ekspor ulang sesi.
  - `HikeNavHomePage` menampilkan akses jelas ke Katalog Gunung Lokal, Unduh Paket Peta, Status GNSS, dan Riwayat Pendakian sesuai desain Material 3 & `AppTheme` tanpa emoji.
  Verify:
  - `flutter analyze apps/mobile`
  - `flutter test apps/mobile/test/hike_history_ui_test.dart`
  Files:
  - `apps/mobile/lib/features/tracking/hike_history_screen.dart` `[baru]`
  - `apps/mobile/lib/main.dart`
  - `apps/mobile/test/hike_history_ui_test.dart` `[baru]`

---

## Gelombang 3 — Integrasi Akhir, Build APK & QA Lapangan

- [ ] Task: [Lintang] Verifikasi workspace penuh & hasilkan build APK rilis untuk uji lapangan (`field-qa-calibration`) *(APK rilis & `tasks/release_checklist.md` siap; di Windows lokal tersisa 2 `setUpAll` `sqflite_common_ffi` tanpa `sqlite3.dll`)*
  Acceptance:
  - Seluruh pemeriksaan statis (`dart analyze`, `flutter analyze`) dan seluruh suite test (`dart test packages/geo_core`, `flutter test apps/mobile`) lulus 100% tanpa skip atau pelonggaran asersi.
  - APK rilis (`flutter build apk --release`) berhasil dibangun tanpa error dan dibagikan ke seluruh tim (termasuk Ariz) bersama catatan langkah uji di `tasks/release_checklist.md`.
  Verify:
  - `dart analyze packages/geo_core`
  - `flutter analyze apps/mobile`
  - `dart test packages/geo_core`
  - `flutter test apps/mobile`
  - `flutter build apk --release`
  Files:
  - `tasks/release_checklist.md` `[baru]`

- [ ] Task: [Ariz] Uji APK rilis di lapangan mode pesawat & kumpulkan log CSV (`field-qa-calibration`)
  Acceptance:
  - APK rilis diinstal di >= 2 HP Android fisik berbeda (termasuk perangkat Ariz) dengan mode pesawat aktif (`K3`: 100% offline).
  - Menguji skenario lengkap: unduh paket Merbabu dari GitHub Releases sebelum mode pesawat → impor `.gpx` pilih/buat gunung → cek profil elevasi & ETA → rekam jalur dengan layar mati >= 30 menit (`K4`) → uji banner baterai (jika tersedia) → cek Ringkasan & Riwayat (`US-12`) → ekspor log CSV (`US-10`).
  - Log CSV hasil uji tersimpan rapi di `data/logs/` dan temuan awal dicatat di `docs/qa_field_report.md`.
  Verify:
  - Pastikan file CSV hasil ekspor terbaca valid dan memiliki kolom fix lengkap sesuai format `fix_log`.
  Files:
  - `data/logs/field_test_run1.csv` `[baru]`
  - `docs/qa_field_report.md` `[baru]`

- [ ] Task: [Ariz] Replay log CSV lapangan, verifikasi KPI `K1`–`K5`, dan lengkapi atribusi data (`field-qa-calibration`)
  Acceptance:
  - Log CSV lapangan direplay melalui `dart test packages/geo_core` dan seluruh hasil KPI `K1` (`<= 20s`), `K2` (`<= 1 / 5km`), `K3` (100% offline), `K4` (layar mati >= 30 mnt), serta `K5` (galat ETA Tobler `<= 20%`) terverifikasi dan terdokumentasi di `docs/qa_field_report.md`.
  - Atribusi sumber data OpenStreetMap (`© Kontributor OpenStreetMap`) & SRTM 1″ (`NASA/USGS/AWS Terrain Tiles`) tercantum lengkap pada laporan/PRD.
  Verify:
  - `dart analyze packages/geo_core`
  - `dart test packages/geo_core`
  Files:
  - `packages/geo_core/test/off_route_alarm_test.dart`
  - `docs/qa_field_report.md`
  - `docs/HikeNav_PRD_v0.2.md`
