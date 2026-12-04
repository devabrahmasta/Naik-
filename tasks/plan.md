# Plan: HikeNav V1 — Completion & Pembagian Kerja 3 Anggota

**Dokumen Acuan:**
- Kontrak & Arsitektur: [CLAUDE.md](../CLAUDE.md)
- PRD Terbaru: [HikeNav_PRD_v0.2.md](../docs/HikeNav_PRD_v0.2.md)
- Peta Kapabilitas: [capability-map.md](../spec/capability-map.md)
- Spesifikasi V1 Tim: [SPEC-team-v1.md](../spec/SPEC-team-v1.md)

---

## 1. Ringkasan Eksekusi & Batas Lingkungan Tim

Rencana ini memecah penyelesaian **HikeNav V1 (MVP)** ke dalam **3 gelombang** untuk 3 anggota tim dengan kondisi perangkat masing-masing:

| Anggota | Peran | Lingkungan & Aturan Kerja |
|---|---|---|
| **Deva** | Flutter UI, Katalog GPX & Elevasi | Flutter SDK + emulator/perangkat Android. Fokus di `apps/mobile/lib/core/database/`, `features/route/`, `features/map/`, dan `features/elevation/`. |
| **Lintang** | Tracking Flow, Platform/GNSS, Ringkasan & Build | Flutter SDK + Kotlin/Android SDK + HP fisik. Fokus di `features/tracking/`, `features/gnss/`, `android/.../kotlin/`, integrasi layar utama, serta build APK rilis. |
| **Ariz** | Geo Core, Data Prep, QA Lapangan & Dokumentasi | **Dart SDK standalone (tanpa Flutter SDK)** + QGIS + HP Android (install APK). **Dilarang menyentuh** `apps/mobile/lib/` dan `apps/mobile/android/` secara langsung; seluruh kode Ariz berada di `packages/geo_core/`, `tools/data_prep/`, `data/`, dan `docs/`, dan diverifikasi memakai `dart analyze` / `dart test`. |

---

## 2. Komponen Utama & Ketergantungan

```text
[T0: Kunci catalog.json & Keputusan Ask First]
   │
   ├── Gelombang 1 (Paralel penuh antar 3 anggota)
   │     ├── Ariz: [data-prep-packages] (.mbtiles + .hgt + GitHub Releases + catalog.json)
   │     ├── Ariz: [geo-core-metadata]  (ringkasan metadata GPX + kalibrasi D5 via CSV)
   │     ├── Deva: [gpx-mountain-catalog] (SQLite v2 mountains/routes + UI impor pilih/buat gunung)
   │     └── Lintang: [tracking-battery-flow] (wiring TrackingController ke peta + banner baterai ≤ 15%)
   │
   ├── Gelombang 2 (Paralel antara Deva & Lintang)
   │     ├── Deva: [offline-package-wiring] (fetcher catalog.json GitHub Releases -> OfflineMapScreen)
   │     │         └── [elevation-eta-ui] (features/elevation/: profil SRTM + Tobler ETA)
   │     └── Lintang: [summary-history-ui] (US-12: layar Ringkasan pasca-rekam & daftar Riwayat)
   │
   └── Gelombang 3 (Integrasi & Uji Lapangan)
         ├── Lintang: Full test suite + build APK rilis (flutter build apk --release)
         └── Ariz + Tim: [field-qa-calibration] (uji HP fisik mode pesawat + ekspor CSV + replay dart test)
```

### Titik Integrasi Lintas Anggota (Kontrak Antarmuka)

1. **Ariz → Deva (`geo_core` metadata GPX):**
   - Ariz menambahkan model & helper pure-Dart di `packages/geo_core` untuk mengekstrak ringkasan rute GPX (`RouteSummary` atau fungsi setara: jarak total meter, jumlah titik, rentang elevasi jika tersedia, waktu opsional).
   - Selama Gelombang 1 berlangsung paralel, Deva sudah dapat membangun tabel SQLite `mountains` & `routes` serta UI dialog gunung dengan struktur metadata dasar, lalu memanggil helper dari `packages/geo_core` begitu tersedia.
2. **Ariz → Deva (`catalog.json` di GitHub Releases):**
   - Ariz dan Deva menyepakati skema JSON `catalog.json` sebelum koding (Checkpoint 0). Skema harus cocok langsung dengan field `OfflinePackageManifest` di `apps/mobile/lib/features/map/offline_package.dart` (`packageId`, `title`, `version`, daftar `OfflinePackageFile` berisi `name`, `kind`, `url`, `sha256`, `sizeBytes`).
3. **Deva ↔ Lintang (`OfflineMapScreen`, `TrackingController`, & Ringkasan):**
   - `OfflineMapScreen` di `apps/mobile/lib/features/map/map_screen.dart` menjadi titik temu utama:
     - Deva memasok `mbtilesPath`, `routePoints`, dan akses ke sheet Profil Elevasi (`US-08`).
     - Lintang memasok `TrackingController`, `TrackingControlsSheet`, `TrackingBackGuard`, banner baterai `≤ 15%`, dan navigasi otomatis ke layar Ringkasan (`US-12`) saat sesi diakhiri.
4. **Lintang → Ariz (APK Rilis & Log Replay):**
   - Lintang membangun APK rilis (`flutter build apk --release`) pada awal Gelombang 3 untuk diinstal Ariz di HP Android fisik. Ariz menjalankan uji lapangan dan menyerahkan log CSV ke `data/logs/` untuk verifikasi KPI `K1`–`K5`.

---

## 3. Urutan Implementasi & Alur Kerja (Gelombang 1–3)

### Pra-Gelombang (Checkpoint 0 — Sinkronisasi Singkat)
- Menyepakati struktur persis `catalog.json` agar sinkron antara `tools/data_prep/` (Ariz) dan `PackageCatalogService` (Deva).
- Mengonfirmasi keputusan teknis pra-Gelombang 1:
  1. **Mekanisme pembacaan baterai Android (Diputuskan):** gunakan **`BatteryManager` Android native via `MethodChannel`** di `GnssChannelPlugin.kt` / `gnss_channel.dart` (tanpa menambah dependency eksternal seperti `battery_plus`).
  2. **Ask First — Migrasi SQLite `v1 -> v2`:** konfirmasi akhir desain kolom `mountains` & `routes` di `SqliteAppDatabase` bersama Deva & tim sebelum mulai koding.

### Gelombang 1 — Pondasi Independen (Paralel)
- **Ariz:**
  1. Ekstraksi metadata ringkasan GPX pure-Dart di `packages/geo_core` + unit test (`dart test`).
  2. Kalibrasi konstanta `D5` menggunakan `merbabu_selo_sample.csv` dan `contoh-sintetis-keluar-jalur.csv` di `off_route_alarm_test.dart`.
  3. Menyiapkan paket Merbabu (`.mbtiles` QGIS zoom 12–16, `.hgt` AWS Terrain Tiles, `catalog.json`), mengunggah ke **GitHub Releases**, dan mengkurasi minimal 2 file `.gpx` uji di `data/routes/`.
- **Deva:**
  1. Migrasi `SqliteAppDatabase` ke v2 (`mountains` & `routes`) + repository lokal + unit test `sqflite_common_ffi`.
  2. Memperbarui `gpx_import.dart` agar user bisa memilih gunung yang sudah ada atau mengetik nama gunung baru, serta membangun `MountainCatalogScreen` yang hanya menampilkan gunung dengan `>= 1` file GPX dan mengizinkan pemilihan antar beberapa GPX per gunung.
- **Lintang:**
  1. Menghubungkan `TrackingController`, `TrackingControlsSheet`, dan `TrackingBackGuard` ke `OfflineMapScreen` beserta alur pemulihan sesi (`checkRecoverableSession`).
  2. Menambahkan pembacaan persentase baterai dan banner hemat baterai non-intrusif (`<= 15%`) di kontrol tracking aktif.

### Gelombang 2 — Integrasi Fitur Inti (Paralel Deva & Lintang)
- **Deva:**
  1. Mengganti `demoPackage` di `apps/mobile/lib/main.dart` dengan fetcher `catalog.json` statis dari URL **GitHub Releases**, menyambungkan `.mbtiles` terunduh ke `OfflineMapScreen` dan file `.hgt` terunduh ke penyedia elevasi.
  2. Membuat fitur `apps/mobile/lib/features/elevation/` yang memanggil `ElevationProfileBuilder` + `SrtmElevationRaster` + `ToblerEta` untuk merender grafik/profil elevasi dan tabel ETA per segmen (`US-08`).
- **Lintang:**
  1. Membuat layar Ringkasan pasca-pendakian (`US-12`) yang muncul saat rekaman selesai (`stopRecording()`), lengkap dengan jarak, durasi, titik terekam, ascent/descent (bila tersedia), serta tombol ekspor GPX/CSV.
  2. Membuat layar daftar Riwayat pendakian lokal dari `TrackingStorage.loadCompletedSessions()` beserta detail rute/statistik dan tautan akses dari `HikeNavHomePage`.

### Gelombang 3 — Integrasi Akhir, Build APK & QA Lapangan
- **Lintang:** Menyelesaikan integrasi navigasi beranda → katalog gunung → peta → rekam → ringkasan/riwayat, menjalankan seluruh analisis dan test Flutter, lalu membangun `flutter build apk --release`.
- **Ariz (bersama tim):** Menguji APK di perangkat Android lapangan dalam mode pesawat, memeriksa uji layar mati ≥ 30 menit, mengunduh paket nyata dari GitHub Releases, mengimpor GPX Merbabu, mengekspor CSV, lalu menjalankan `dart test packages/geo_core` untuk membuktikan `K1`–`K5` dan menulis laporan QA + atribusi OSM/SRTM.

---

## 4. Risiko & Mitigasi

| Risiko | Dampak | Mitigasi |
|---|---|---|
| **Ariz tidak bisa menjalankan `flutter test` atau compile APK** | Kode Ariz berisiko tidak kompatibel jika menyentuh widget Flutter. | Kunci batas keras: Ariz hanya menulis di `packages/geo_core/`, `tools/data_prep/`, `data/`, `docs/`. Semua logika baru diuji dengan `dart test packages/geo_core`; Lintang/Deva bertugas wiring ke `apps/mobile`. |
| **Perbedaan skema `catalog.json` antara `data_prep` dan `OfflinePackageManager`** | Aplikasi gagal parsing daftar paket dari GitHub Releases. | Gunakan field identik dengan `OfflinePackageManifest.fromJson` di `offline_package.dart` dan uji deserialisasi di `offline_package_test.dart` memakai `catalog_template.json` dari Ariz. |
| **Ukuran berkas `.mbtiles` terlalu besar untuk koneksi gunung/GitHub** | Unduhan timeout atau kuota penyimpanan HP penuh. | Batasi cakupan bbox QGIS khusus area Merbabu di zoom `12–16` (`tools/data_prep/README.md`) agar ukuran ringkas; manfaatkan pengecekan ruang kosong + SHA-256 yang sudah ada di `OfflinePackageManager`. |
| **Ketiadaan file `.hgt` saat user membuka profil elevasi** | `SrtmElevationRaster` mengembalikan `null` atau crash jika file tidak dicek. | Selalu gunakan flag `ElevationProfile.dataComplete` yang sudah ada di `elevation_profile.dart` dan tampilkan status jelas di UI jika paket `.hgt` untuk area terkait belum diunduh. |
| **Konflik edit pada `main.dart`, `map_screen.dart`, dan `tracking_controls_sheet.dart`** | Merge conflict antara Deva dan Lintang di Gelombang 2. | Pisahkan jadwal & tanggung jawab file: Lintang menyentuh `map_screen.dart` & `tracking_controls_sheet.dart` di Gelombang 1 (`T1.6`, `T1.7`), sedangkan Deva menyambungkan `main.dart` & tombol elevasi di `map_screen.dart` pada Gelombang 2 (`T2.1`, `T2.2`) setelah PR Gelombang 1 Lintang masuk. |
| **Pembaruan baterai Android tidak memicu banner tepat waktu** | Banner `≤ 15%` terlambat muncul atau tidak tertutup saat dicas. | Gunakan polling periodik ringan atau broadcast `ACTION_BATTERY_CHANGED` dari Android `BatteryManager` + sediakan constructor injection stream/getter baterai agar unit/widget test tetap deterministik tanpa HP asli. |

---

## 5. Checkpoint Verifikasi Antar-Gelombang

1. **Checkpoint 0 (Sebelum mulai koding):**
   - `catalog_template.json` disepakati.
   - Mekanisme baterai terkunci memakai `BatteryManager` Android native via `MethodChannel`, dan desain tabel SQLite `v2` (`mountains`, `routes`) dikonfirmasi ke tim.
2. **Checkpoint 1 (Selesai Gelombang 1):**
   - Ariz: `dart analyze packages/geo_core` dan `dart test packages/geo_core` lulus 100%; URL aset GitHub Releases dapat diunduh lewat browser/HTTP 200 dengan SHA-256 cocok.
   - Deva: `flutter test apps/mobile/test/mountain_catalog_test.dart apps/mobile/test/mountain_catalog_ui_test.dart` lulus 100%.
   - Lintang: `flutter test apps/mobile/test/offline_map_screen_test.dart apps/mobile/test/tracking_controls_sheet_test.dart` lulus 100%.
3. **Checkpoint 2 (Selesai Gelombang 2):**
   - `dart analyze packages/geo_core` & `flutter analyze apps/mobile` nol error/warning baru.
   - `dart test packages/geo_core` & `flutter test apps/mobile` seluruh suite lulus 100%.
4. **Checkpoint 3 (Selesai Gelombang 3 — Siap Rilis V1):**
   - `flutter build apk --release` sukses.
   - Laporan uji lapangan Ariz mengonfirmasi `K1`–`K5` tercapai pada ≥ 2 perangkat Android (mode pesawat aktif, layar mati ≥ 30 menit).
