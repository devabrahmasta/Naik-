# HikeNav

Aplikasi navigasi pendakian offline berbasis GNSS untuk Android (proyek akhir mata kuliah GPS).

## Unduh aplikasi

APK ada di halaman [Releases](https://github.com/devabrahmasta/Naik-/releases).

## Contoh jalur GPX (Gunung Merbabu)

Ketuk tautan di HP, berkasnya langsung terunduh. Lalu buka HikeNav, pilih **Impor GPX**, dan pilih berkas itu.

| Jalur | Panjang | Unduh |
|---|---|---|
| Merbabu via Selo | ±5,3 km | [merbabu-selo.gpx](https://github.com/devabrahmasta/Naik-/releases/download/data-merbabu-v1/merbabu-selo.gpx) |
| Merbabu via Suwanting | ±5,6 km | [merbabu-suwanting.gpx](https://github.com/devabrahmasta/Naik-/releases/download/data-merbabu-v1/merbabu-suwanting.gpx) |

Jalur baru: unggah berkas `.gpx` sebagai aset di Release yang sama, lalu tambah satu baris di tabel ini.

Data jalur diturunkan dari OpenStreetMap, © OpenStreetMap contributors (ODbL).

## Peta dan elevasi offline

Setelah GPX diimpor dan areanya tercakup paket, tombol **Paket offline** muncul di detail jalur. Paket (peta `.mbtiles` + SRTM `.hgt`) diunduh dari Release `data-merbabu-v1` lewat `catalog.json`.

## Pengembangan

Panduan arsitektur dan pembagian tugas ada di [CLAUDE.md](CLAUDE.md).

```
dart test packages/geo_core
flutter test apps/mobile
flutter build apk --release   # dari folder apps/mobile
```
