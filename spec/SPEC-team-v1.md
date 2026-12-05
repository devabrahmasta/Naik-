# Spec: HikeNav V1 — Team Delivery & Completion Spec

**Status:** Approved (Final untuk V1 — siap masuk ke Phase 2 Plan)  
**Acuan Kontrak:** `CLAUDE.md`, `docs/HikeNav_PRD_v0.2.md`, `docs/HikeNav_UX_v0.1.md`, `docs/design.md`  
**Peta Kapabilitas:** `spec/capability-map.md`  
**Status implementasi:** diperbarui 2026-12-05 setelah merge PR #11 (lihat bagian *Status Implementasi*).

---

## Assumptions (Asumsi & Keputusan Terkonfirmasi)

1. Tim berjumlah 3 orang sesuai daftar di `CLAUDE.md`: **Deva** dan **Lintang** menggunakan **Flutter SDK + perangkat/emulator Android** untuk debugging, sedangkan **Ariz** bekerja **tanpa Flutter SDK** (menginstal **Dart SDK standalone** untuk mengembangkan dan menguji `packages/geo_core`).
2. Ariz tidak menjalankan `flutter run` / `flutter test` / debugging Flutter, namun tetap dapat menguji kode pure-Dart lewat `dart test packages/geo_core`, menyiapkan data spasial (`tools/data_prep/`), mengelola rilis paket di **GitHub Releases**, serta menginstal APK hasil build Lintang di HP Android untuk uji lapangan.
3. Fitur inti GNSS (`US-01`, `US-06`, `US-07`, `US-10`, `US-11`), tile reader MBTiles (`US-02`), downloader paket (`US-03`), parser GPX dasar (`US-05`), dan engine tracking (`US-04`) sudah ada fondasinya di repo; fokus V1 sekarang adalah **melengkapi celah kontrak baru** (`US-05` katalog lokal multi-GPX, `US-03` wiring GitHub Releases, `US-04` banner baterai `≤ 15%`, `US-08` UI profil elevasi & ETA, dan sisa `US-12` Ringkasan & Riwayat). Rincian yang sudah/belum ada di bagian *Status Implementasi*.
4. Satu area gunung uji awal untuk MVP adalah **Gunung Merbabu** (mengikuti koordinat default `OfflineMapScreen` dan contoh `tools/data_prep/README.md`), dengan paket `.mbtiles` + `.hgt` + `catalog.json` dihosting di **GitHub Releases**, sambil tetap mendukung impor file `.gpx` gunung mana pun dari luar.

---

## Objective

Menyelesaikan **HikeNav V1 (MVP)** sebagai aplikasi Android navigasi pendakian **offline-first tanpa backend** dengan pembagian kerja yang realistis untuk tim 3 orang (2 developer Flutter/Android + 1 anggota non-Flutter):

- **Jalur pendakian 100% GPX-Only:** satu-satunya sumber rute referensi adalah berkas `.gpx` dari luar (tanpa layanan pemetaan jalur pihak ketiga).
- **Katalog gunung lokal:** gunung muncul di katalog hanya setelah pengguna mengimpor minimal satu `.gpx`; saat impor, pengguna memilih nama gunung yang sudah ada atau mengetik nama gunung baru; satu gunung dapat menampung banyak `.gpx`.
- **Paket peta & elevasi via GitHub Releases:** `.mbtiles` dan `.hgt` diunduh pengguna lewat tautan HTTPS langsung dari **GitHub Releases** (`OfflinePackageManager`).
- **Rekam, Ringkasan, Riwayat, & Hemat Baterai:** perekaman layar mati (`ForegroundService`), banner pengingat hemat baterai `≤ 15%`, serta layar Ringkasan & Riwayat (`US-12`).

---

## Pembagian Tugas Tim (3 Orang)

| Anggota / Track | Lingkungan Kerja | Tanggung Jawab Utama | Output Konkret |
|---|---|---|---|
| **Deva — Flutter UI, Katalog GPX & Elevasi** *(Flutter SDK + device/emulator)* | Flutter SDK, Android Studio/VS Code, Emulator/HP | • `US-05`: Tabel SQLite `mountains` & `routes`, dialog pilih/buat gunung saat impor `.gpx`, UI katalog gunung & daftar multi-GPX per gunung.<br>• `US-03` / `US-02`: Mengganti alamat paket contoh (`example.invalid`) dan `packageAvailable = false` di `features/explore/catalog.dart` agar membaca `catalog.json` dari **GitHub Releases** & meneruskan path `.mbtiles` + `.hgt` terunduh ke `OfflineMapScreen`; menghapus cadangan tile OSM online di `map_screen.dart`.<br>• `US-08`: Membangun UI profil elevasi SRTM & Tobler ETA di `apps/mobile/lib/features/elevation/`.<br>• Memelihara UI `US-06`, `US-07`, `US-10` di `features/route/` & `features/waypoint/`. | Widget screens, SQLite schema migration, unit/widget test UI di `apps/mobile/test/`. |
| **Lintang — Flutter Tracking Flow, Platform/GNSS & Ringkasan** *(Flutter SDK + HP Android fisik)* | Flutter SDK, Android SDK/Kotlin, HP Android fisik | • `US-04`: Implementasi banner hemat baterai non-intrusif (`≤ 15%`). *(Wiring `TrackingController` ke layar Navigasi sudah selesai.)*<br>• `US-12`: Melengkapi layar Ringkasan & Riwayat yang sudah ada di `features/history/` (tambah peta jejak + daftar waypoint, profil elevasi SRTM dari komponen `US-08`) dan memindahkannya ke `features/tracking/`.<br>• Memelihara native Kotlin (`GnssChannelPlugin.kt`, `TrackingService.kt`) dan `features/gnss/` (`US-01`, `US-11`), mengecek integrasi PR, serta menghasilkan **build APK** untuk diuji di HP. | Integrasi tracking end-to-end, layar Ringkasan & Riwayat, APK rilis uji lapangan. |
| **Ariz — Geo Core, Data Prep, QA Lapangan & Dokumentasi** *(Dart SDK standalone, tanpa Flutter SDK)* | Git, **Dart SDK standalone**, QGIS, browser, HP Android (install APK) | • **Geo Core (`packages/geo_core/`):** Ekstraksi metadata rute GPX (jarak, titik, rentang waktu/elevasi) & penyetelan parameter L0–L4 (`D5`) berdasar replay log CSV, diuji mandiri dengan `dart test`.<br>• **Data Prep (`tools/data_prep/`):** Memotong raster `.mbtiles` (OSM zoom 12–16 via QGIS) dan mengambil `.hgt` SRTM 1″ (AWS Terrain Tiles), menyusun `catalog.json` statis, lalu mengunggah paket ke **GitHub Releases**.<br>• **QA & Dokumentasi:** Menyiapkan berkas `.gpx` uji (`data/routes/`), menguji APK di HP fisik saat uji jalan/lapangan, mengekspor log CSV (`US-10`), memverifikasi KPI `K1`–`K5`, dan merapikan atribusi + laporan. | Fungsi pure-Dart + test di `packages/geo_core/`, paket `.mbtiles` + `.hgt` + `catalog.json` di **GitHub Releases**, skrip/panduan `data_prep`, log CSV uji & laporan QA. |

> **Aturan kerja bagi Ariz (tanpa Flutter SDK):** Ariz **tidak menyentuh** `apps/mobile/lib/` atau `apps/mobile/android/` secara langsung karena tidak memiliki Flutter SDK untuk menjalankan `flutter test` / debugging UI. Jika ada kebutuhan logika baru untuk UI, Ariz menuliskan fungsi pure-Dart serta unit test-nya di `packages/geo_core/` (terverifikasi `dart test packages/geo_core`), lalu Deva atau Lintang menghubungkannya ke UI Flutter.

---

## Status Implementasi (per 2026-12-05)

| US | Status | Sisa pekerjaan |
|---|---|---|
| `US-01` Status GNSS | ✅ Selesai | — |
| `US-02` Peta offline | 🔧 Koreksi | Hapus cadangan tile OSM online; tanpa paket tampil kanvas kosong + koordinat |
| `US-03` Unduh area | ⬜ Sebagian | Pengelola unduhan + cek penyimpanan + SHA-256 sudah ada; belum ada paket di GitHub Releases dan pembaca `catalog.json` |
| `US-04` Rekam jalur | ⬜ Sebagian | Foreground service, gating, pemulihan sesi, wiring ke Navigasi sudah ada; banner baterai `≤ 15%` belum |
| `US-05` Katalog GPX | ⬜ Sebagian | Impor GPX + pesan galat sudah ada; tabel `mountains`/`routes`, dialog pilih/ketik gunung, multi-GPX belum; katalog bawaan `catalog.dart` masih dipakai |
| `US-06` Keluar jalur | ✅ Selesai | Uji perangkat (izin notifikasi ditolak) |
| `US-07` Waypoint | ✅ Selesai | — |
| `US-08` Elevasi & ETA | ⬜ Sebagian | Logika L4 di `geo_core` selesai; UI `features/elevation/` belum ada |
| `US-09` Izin | ✅ Selesai | Peringatan "aplikasi alat bantu" sekali di awal belum ada (PRD Security) |
| `US-10` Log & ekspor | ✅ Selesai | — |
| `US-11` Kompas | ✅ Selesai | Uji perangkat tanpa magnetometer |
| `US-12` Ringkasan & Riwayat | ⬜ Sebagian | Ringkasan (jarak, durasi, naik/turun, ekspor) + Riwayat lokal sudah ada; peta jejak & daftar waypoint belum; elevasi masih dari GNSS; folder masih `features/history/` |
| `US-13` Pin foto | ⬜ Ditunda (V1.1) | — |
| `geo_core` metadata GPX | ⬜ Belum | Ekstraksi jarak total, jumlah titik, rentang elevasi dari GPX |
| `tools/data_prep` | ⬜ Belum | Baru berisi README; `.mbtiles`, `.hgt`, `catalog.json` belum dibuat |
| Kalibrasi `D5` | ⬜ Belum | Uji replay dengan log sintetis sudah ada; log lapangan nyata belum |

---

## Tech Stack

- **Workspace:** Dart Pub Workspace (`sdk: ^3.13.5`, tanpa Melos)
- **Mobile Framework:** Flutter (Material 3, `apps/mobile`), Kotlin Android (`minSdk` 29 / Android 10)
- **Peta & Spasial:** `flutter_map: ^8.3.2`, `flutter_map_mbtiles: ^1.1.0`, `latlong2: ^0.9.1`, `xml: ^7.0.1` (`geo_core`)
- **Penyimpanan Lokal:** `sqflite: ^2.4.6`, `path_provider: ^2.1.5`, JSONL crash-safe storage (`FileTrackingStorage`)
- **I/O & Jaringan Statis:** `file_picker: ^13.4.1`, `http: ^1.6.0`, `crypto: ^3.0.6` (SHA-256)
- **Notifikasi & Getar:** `flutter_local_notifications: ^22.0.0`, `vibration: ^3.2.1`
- **Testing:** `test: ^1.25.6` (`geo_core`), `flutter_test` + `sqflite_common_ffi: ^2.4.7` (`apps/mobile`)

---

## Commands

**Untuk Deva & Lintang (mesin dengan Flutter SDK):**
```powershell
# 1. Instal dependensi workspace
flutter pub get

# 2. Analisis statis (linter) seluruh workspace
dart analyze packages/geo_core
flutter analyze apps/mobile

# 3. Jalankan unit test pure-Dart & replay CSV
dart test packages/geo_core

# 4. Jalankan seluruh widget & database test Flutter
flutter test apps/mobile

# 5. Build APK untuk dikirim ke Ariz / uji lapangan
flutter build apk --release
```

**Untuk Ariz (mesin dengan Dart SDK standalone, tanpa Flutter SDK):**
```powershell
# 1. Pastikan package geo_core menyelesaikan dependensinya (di folder packages/geo_core atau root workspace)
dart pub get

# 2. Analisis statis pure-Dart
dart analyze packages/geo_core

# 3. Jalankan seluruh unit test & replay CSV pure-Dart
dart test packages/geo_core
```

---

## Project Structure

```text
Naik-/
├── apps/mobile/
│   ├── lib/
│   │   ├── core/            # database (SQLite), notifications, platform channel, theme
│   │   └── features/
│   │       ├── gnss/        # US-01, US-11 (status satelit, kompas)
│   │       ├── map/         # US-02, US-03 (MBTiles, static package download)
│   │       ├── route/       # US-05, US-06, US-10 (impor GPX, katalog gunung lokal, off-route, ekspor)
│   │       ├── tracking/    # US-04, US-12 (rekam jalur, banner baterai, ringkasan, riwayat)
│   │       ├── elevation/   # US-08 (profil elevasi SRTM & Tobler ETA) [akan dibuat]
│   │       ├── explore/     # [sementara] Beranda, Jelajah, katalog bawaan (diganti katalog lokal US-05)
│   │       ├── history/     # [sementara] Ringkasan & Riwayat US-12 (dipindah ke tracking/)
│   │       ├── navigation/  # Layar Persiapan & Navigasi (menyatukan peta, tracking, off-route, kompas)
│   │       ├── settings/    # Pengaturan & Tentang (atribusi OSM/SRTM)
│   │       ├── shell/       # Bottom navigation 4 tab
│   │       ├── waypoint/    # US-07 (tandai & daftar titik)
│   │       └── onboarding/  # US-09 (izin lokasi)
│   ├── test/                # Widget, storage, dan DB test Flutter
│   └── android/             # Kotlin native: GnssChannelPlugin, TrackingService
├── packages/geo_core/
│   ├── lib/src/             # Pure Dart: gating, projection, cross_track, elevation, eta, gpx
│   └── test/                # Pure Dart unit test & CSV replay test
├── tools/data_prep/         # Skrip/panduan laptop: potong .mbtiles, ambil .hgt, buat catalog.json
├── data/
│   ├── logs/                # Log CSV uji replay
│   └── routes/              # Contoh GPX uji
├── docs/                    # PRD, UX, Design
├── spec/                    # Capability map & spesifikasi fitur SDD
└── CLAUDE.md                # Pedoman arsitektur & kontrak modul
```

---

## Code Style

- **Penanganan error eksplisit tanpa exception tak terduga:** fungsi parsing dan domain mengembalikan `sealed class` hasil (`Ok`/`Error`) dengan pesan bahasa Indonesia siap tampil ke pengguna.
- **Pemisahan murni `geo_core`:** tidak ada import `flutter/*` atau `sqflite` di `packages/geo_core`.
- **Contoh gaya kode aktual dari `packages/geo_core/lib/src/gpx.dart`:**

```dart
sealed class GpxResult {
  const GpxResult();
}

final class GpxOk extends GpxResult {
  final Route route;
  const GpxOk(this.route);
}

/// [message] is Indonesian and ready to show to the user.
final class GpxError extends GpxResult {
  final String message;
  const GpxError(this.message);
}
```

- **Konvensi UI (`docs/design.md`):** pakai token warna & tipografi dari `AppTheme` (`apps/mobile/lib/core/theme/app_theme.dart`), tombol utama berbentuk pill (`StadiumBorder` / radius `999`), tanpa emoji pada label UI.

---

## Testing Strategy

1. **Level 1 — Pure Dart & Replay (`packages/geo_core/test/`):**
   - Menutup L1–L4 (gating, Equirectangular projection, cross-track off-route, bilinear SRTM, Tobler ETA, GPX parser/metadata).
   - Replay log CSV lapangan untuk memvalidasi metrik `K1` (latensi `≤ 20 dtk`) dan `K2` (alarm palsu `≤ 1 / 5 km`).
2. **Level 2 — Widget & SQLite FFI (`apps/mobile/test/`):**
   - Menutup alur UI katalog gunung lokal multi-GPX, banner baterai rendah, layar Ringkasan & Riwayat, dan download/validasi paket offline menggunakan `sqflite_common_ffi` serta mock/replay GNSS stream.
3. **Level 3 — Uji Perangkat Lapangan (APK Rilis):**
   - Dilakukan dengan APK rilis di ≥ 2 HP Android berbeda (termasuk HP milik Ariz) dalam mode pesawat untuk memverifikasi `K3` (100% offline), `K4` (layar mati 30 menit), dan `K5` (galat ETA `≤ 20%`).

---

## Boundaries

- **Always:**
  - Jalankan `dart analyze`, `flutter analyze`, `dart test packages/geo_core`, dan `flutter test apps/mobile` sebelum merge ke `main`.
  - Patuhi aturan dependensi satu arah (`features -> core -> geo_core`) dan kontrak **GPX-Only**.
  - Simpan lokasi, rekaman, foto, dan waypoint hanya di perangkat (tanpa unggahan ke backend).
- **Ask First:**
  - Perubahan skema database SQLite (`sqlite_app_database.dart` versi migrasi) atau format penyimpanan `FileTrackingStorage`.
  - Penambahan package/dependency baru di `pubspec.yaml`.
  - Perubahan parameter konstanta `D5` (`A_max`, `T_min`, `k`, batas baterai `15%`).
  - Perubahan kontrak MethodChannel/EventChannel antara Kotlin dan Dart.
- **Never:**
  - Menambahkan API/service pihak ketiga untuk mencari atau memetakan jalur pendakian.
  - Mengimpor `package:flutter`, `sqflite`, atau API Android ke dalam `packages/geo_core`.
  - Melakukan *bulk download* massal langsung dari server tile OSM publik.
  - Menghapus atau melonggarkan test yang gagal demi meloloskan build.

---

## Success Criteria (V1 / MVP)

1. Pengguna dapat mengimpor file `.gpx` eksternal, memilih gunung yang sudah ada atau mengetik nama gunung baru, melihat gunung tersebut di katalog lokal, dan memilih di antara beberapa `.gpx` pada gunung yang sama (`US-05`).
2. Pengguna dapat mengunduh paket peta `.mbtiles` + elevasi `.hgt` lewat tautan HTTPS langsung dari **GitHub Releases**, memvalidasi SHA-256, dan langsung memakainya di `OfflineMapScreen` & profil elevasi tanpa internet (`US-02`, `US-03`, `US-08`).
3. Perekaman jalur aktif berjalan dengan layar mati melalui Foreground Service (`US-04`), menampilkan banner pengingat hemat baterai saat daya `≤ 15%`, dan setelah diakhiri menampilkan layar Ringkasan serta tersimpan di Riwayat pendakian lokal (`US-12`).
4. Seluruh suite `dart test packages/geo_core` dan `flutter test apps/mobile` lulus 100%, serta KPI lapangan `K1`–`K5` terverifikasi pada minimal 1 area uji (Gunung Merbabu).

---

## Out of Scope (Deferred)

- **`US-13` Galeri Pin Foto Terklaster di Peta Riwayat (V1.1 / P1):** Ditunda ke V1.1 agar MVP V1 fokus menyelesaikan inti navigasi GPX-Only, elevasi, dan riwayat terlebih dahulu.
- **Fitur P1 lain di PRD (V1.1):** Koordinat UTM, filter Kalman, hitung HDOP/GDOP mandiri, koreksi geoid tinggi GNSS, *resume* unduhan terputus, dan kalibrasi ETA otomatis.
- **Fitur P2 (V2.0):** Penyederhanaan polyline Ramer-Douglas-Peucker (RDP) untuk tampilan jejak.

---

## Open Questions

Semua pertanyaan terbuka untuk V1 sudah diputuskan:
- Pemetaan anggota: **Deva** (Flutter UI/Katalog/Elevasi), **Lintang** (Flutter Tracking/Platform/Ringkasan), **Ariz** (Non-Flutter — Dart SDK standalone untuk `geo_core`, `tools/data_prep/`, rilis GitHub Releases, QA lapangan & dokumentasi).
- Hosting paket statis: **GitHub Releases** (direct HTTPS download `.mbtiles`, `.hgt`, dan `catalog.json`).

**Siap masuk ke Phase 2 (Plan):** menyusun `tasks/plan.md` dan `tasks/todo.md` sesuai urutan `spec/capability-map.md`.
