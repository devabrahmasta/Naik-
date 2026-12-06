# Release & Field QA Checklist: HikeNav V1

Checklist ini disiapkan untuk **Gelombang 3 (`field-qa-calibration`)** saat membagikan build APK rilis (`app-release.apk`) ke tim (Ariz & Deva) untuk uji perangkat fisik di lapangan.

---

## 1. Informasi Build & Prasyarat Sebelum Uji

- **Perintah build:** `flutter build apk --release` (lokasi keluaran: `apps/mobile/build/app/outputs/flutter-apk/app-release.apk`).
- **Versi Android target:** Android 10 (`minSdk` 29) ke atas pada ≥ 2 perangkat fisik berbeda.
- **Data uji:**
  - Katalog paket rilis (`catalog.json`, `map.mbtiles`, `S08E110.hgt`) pada tag GitHub Releases `data-merbabu-v1`.
  - GPX referensi uji: `data/routes/merbabu-selo.gpx` atau `data/routes/merbabu-suwanting.gpx`.

---

## 2. Langkah Uji Awal (Online Sebelum Berangkat)

1. **Instalasi & Disclaimer Awal (`US-09`):**
   - Instal `app-release.apk` di perangkat bersih (`adb install -r app-release.apk`).
   - Berikan izin lokasi saat diminta.
   - Pastikan sheet **"Alat bantu navigasi"** tampil satu kali saat masuk Beranda; tutup aplikasi lalu buka ulang untuk memastikan sheet tidak muncul kedua kalinya.
2. **Impor Multi-GPX & Katalog Lokal (`US-05`):**
   - Impor `merbabu-selo.gpx` ke gunung **Merbabu**, lalu impor `merbabu-suwanting.gpx` ke gunung yang sama.
   - Pastikan kedua jalur tampil di bawah Gunung Merbabu.
3. **Cek Persiapan Sebelum Unduh Peta (`US-03` / Revisi Layar 06):**
   - Buka salah satu jalur → tekan **Mulai** sebelum mengunduh paket.
   - Pastikan item **Peta** menampilkan ikon peringatan (bukan centang) dan tombol **"Mulai pendakian"** tetap terkunci (`Lengkapi daftar periksa (.../4)`).
4. **Unduh Paket Offline & Profil Elevasi (`US-03`, `US-08`):**
   - Ketuk **Unduh paket offline** (atau dari Detail Jalur), unduh paket Merbabu sampai status **Siap offline** (SHA-256 terverifikasi).
   - Buka **Profil elevasi & estimasi waktu**, pastikan sumber terbaca **SRTM 1″** dan ETA Tobler tampil.

---

## 3. Uji Lapangan Mode Pesawat (`K1`–`K5`)

Aktifkan **Mode Pesawat** penuh di ponsel (`K3`: 100% offline tanpa jaringan):

1. **Mulai Pendakian (`Layar 06` → `Layar 07`):**
   - Buka **Persiapan**, pastikan `Posisi GPS` (`≤ 30 m`) dan `Peta` (`Paket offline siap`) otomatis tercentang hijau, centang 2 butir manual, lalu tekan **Mulai pendakian**.
2. **Perekaman Layar Mati ≥ 30 Menit (`K4`, `US-04`):**
   - Kunci layar ponsel dan berjalan minimal 30 menit.
   - Pastikan notifikasi *foreground service* tetap berjalan dan tidak ada celah `> 10 detik` antar fix pada sinyal baik.
3. **Simulasi/Uji Keluar Jalur (`K1`, `K2`, `US-06`):**
   - Pastikan tidak ada alarm palsu berlebih saat berjalan di atas jalur (`K2 ≤ 1 per 5 km`).
   - Saat menyimpang melewati ambang `T = max(30 m, 2 × akurasi)`, pastikan banner, getar `3 × 400 ms`, dan notifikasi muncul dalam `≤ 20 detik` (`K1`).
   - **Kasus khusus Android 13+ (izin notifikasi ditolak):** pastikan banner + getar tetap berjalan walau izin notifikasi ditolak.
4. **Kompas & Waypoint (`US-11`, `US-07`):**
   - Ketuk **Tandai titik** minimal 1–2 kali (mis. di pos/persimpangan) dan ubah namanya.
   - Uji di 1 perangkat tanpa magnetometer (jika tersedia) untuk memastikan fallback teks bearing berjalan tanpa crash.
5. **Banner Hemat Baterai (`US-04`):**
   - Jika daya ponsel mencapai `≤ 15%` (atau diuji via `adb shell dumpsys battery set level 15` sebelum berangkat), pastikan banner pengingat tampil tanpa menghentikan rekaman, bisa di-dismiss, dan hilang saat diisi daya.
6. **Akhiri, Ringkasan, Riwayat & Ekspor (`US-12`, `US-10`):**
   - Tekan **Jeda** → **Akhiri** → pastikan layar **Ringkasan** langsung menampilkan jarak, waktu bergerak/total, **peta jejak aktual** (dengan tile MBTiles), **profil elevasi SRTM**, dan **Titik ditandai**.
   - Buka tab **Riwayat**, ketuk kembali sesi tersebut untuk memastikan semua komponen tetap tampil konsisten secara offline.
   - Ekspor log **CSV** & **GPX** (`Log & ekspor` / tombol di Ringkasan), lalu salin file `.csv` ke `data/logs/field_test_run1.csv` untuk replay `dart test packages/geo_core`.
