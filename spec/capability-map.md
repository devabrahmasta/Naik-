# Capability Map: HikeNav V1 — Completion & Team Workflow

Dokumen ini memetakan modul/kapabilitas yang tersisa untuk menyelesaikan **HikeNav V1 (MVP)** sesuai pembaruan kontrak di `CLAUDE.md` dan `docs/HikeNav_PRD_v0.2.md`, serta membagi kepemilikan tim untuk **3 anggota**: **Deva** & **Lintang** (Flutter SDK + debugging Android) dan **Ariz** (Dart SDK standalone tanpa Flutter SDK).

## Peta Modul & Kepemilikan

Status per 2026-12-05: ✅ selesai, 🔧 ada tapi perlu koreksi, ⬜ belum/sebagian.

| Module id | Responsibility | Depends on | Owner Track | Status |
|---|---|---|---|---|
| `data-prep-packages` | Menyiapkan berkas `.mbtiles` (QGIS zoom 12–16), `.hgt` (AWS Terrain Tiles), `catalog.json` statis, dan merilis ke **GitHub Releases**; kurasi GPX & log CSV uji (`data/`) | — | **Ariz (Non-Flutter / Dart SDK)** | ⬜ Belum (`tools/data_prep` baru README; contoh GPX & log CSV sintetis sudah ada) |
| `geo-core-metadata` | Ekstraksi metadata rute GPX (jarak total, jumlah titik, rentang waktu/elevasi) & kalibrasi parameter L0–L4 (`D5`) lewat replay log CSV di `packages/geo_core` | — | **Ariz (Non-Flutter / Dart SDK)** | ⬜ Belum (parser GPX & replay sintetis sudah ada) |
| `gpx-mountain-catalog` | Penyimpanan lokal SQLite gunung & multi-GPX (`US-05`), dialog pilih/buat nama gunung saat impor `.gpx`, dan UI katalog gunung lokal | `geo-core-metadata` | **Deva (Flutter UI & Storage)** | ⬜ Belum (impor GPX dasar ada; katalog bawaan `catalog.dart` masih dipakai) |
| `offline-package-wiring` | Mengganti alamat paket contoh (`example.invalid`) di `catalog.dart` dengan pembacaan `catalog.json` dari **GitHub Releases** dan menghubungkan `.mbtiles` + `.hgt` terunduh ke `OfflineMapScreen` (`US-02`, `US-03`); hapus cadangan tile OSM online | `data-prep-packages` | **Deva (Flutter UI & Storage)** | ⬜ Sebagian (pengelola unduhan, cek penyimpanan, SHA-256 ada) |
| `elevation-eta-ui` | Layar/sheet profil elevasi SRTM 1″ dan estimasi waktu Tobler per segmen (`US-08`) di `apps/mobile/lib/features/elevation/` | `offline-package-wiring`, `gpx-mountain-catalog` | **Deva (Flutter UI & Storage)** | ⬜ Belum (logika L4 di `geo_core` selesai) |
| `tracking-battery-flow` | Menghubungkan `TrackingController` & `TrackingControlsSheet` ke alur peta utama serta menambahkan banner hemat baterai non-intrusif saat daya `≤ 15%` (`US-04`) | — | **Lintang (Flutter Platform & Tracking)** | ⬜ Sebagian (wiring tracking ke Navigasi selesai; banner baterai belum) |
| `summary-history-ui` | Layar Ringkasan pasca-pendakian dan daftar Riwayat pendakian lokal dari `TrackingStorage.loadCompletedSessions()` (`US-12`) | `tracking-battery-flow`, `elevation-eta-ui` | **Lintang (Flutter Platform & Tracking)** | ⬜ Sebagian (layar ada di `features/history/`; kurang peta jejak, daftar waypoint, elevasi SRTM, pindah ke `tracking/`) |
| `field-qa-calibration` | Uji APK rilis di HP Android lapangan, pengumpulan log CSV (`US-10`), dan verifikasi KPI `K1`–`K5` | `gpx-mountain-catalog`, `offline-package-wiring`, `summary-history-ui` | **Semua (dipimpin Ariz di lapangan + replay `dart test`)** | ⬜ Belum |

## Urutan Pembangunan (*Build Order*)

```text
[data-prep-packages] ──────────────────────┐
[geo-core-metadata]  ──→ [gpx-mountain-catalog] ──┐
[tracking-battery-flow] ──────────────────────────┼──→ [summary-history-ui] ──→ [field-qa-calibration]
                          [offline-package-wiring]┴──→ [elevation-eta-ui] ────┘
```

1. **Gelombang 1 (Paralel, tanpa ketergantungan lintas anggota):**
   * Ariz: `data-prep-packages` + `geo-core-metadata`
   * Deva: `gpx-mountain-catalog` (skema SQLite + UI impor pilih/buat gunung)
   * Lintang: `tracking-battery-flow` (banner baterai `≤ 15%`; wiring tracking ke peta sudah selesai)
2. **Gelombang 2 (Paralel setelah Gelombang 1 siap):**
   * Deva: `offline-package-wiring` → `elevation-eta-ui`
   * Lintang: `summary-history-ui` (`US-12`)
3. **Gelombang 3 (Integrasi & Verifikasi):**
   * Lintang membuat build APK rilis uji; Ariz + tim melakukan uji lapangan, replay CSV (`dart test packages/geo_core`), dan validasi `K1`–`K5`.

## Ditunda ke V1.1 (Di luar Capability Map V1)

* `photo-pins-clustering` (`US-13`): Galeri pin foto lokal & *marker clustering* di peta Riwayat (P1).
