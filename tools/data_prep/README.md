# Tools: Data Preparation (Laptop)

Folder ini berisi skrip persiapan data spasial offline yang dijalankan di laptop (bukan di dalam aplikasi Android). Hasil berkas kemudian dipindahkan/disalin ke penyimpanan ponsel sesuai kebutuhan.

## 1. Peta Raster MBTiles (D1)

Gunakan ekstrak data lokal yang lisensinya mengizinkan penggunaan dan distribusi. Jangan mengunduh tile secara massal dari server tile publik OpenStreetMap. Untuk Merbabu, batas paket di `catalog.json` adalah:

| Arah | Koordinat |
| --- | ---: |
| Barat | `110.389` |
| Selatan | `-7.49397` |
| Timur | `110.495` |
| Utara | `-7.40509` |

Di QGIS:

1. Buka proyek baru dan tambahkan berkas GeoPackage lewat **Layer > Add Layer > Add Vector Layer**. Pilih tabel/layer yang diperlukan, atur simbol agar peta terbaca, dan pastikan atribusi sumber tersedia pada peta.
2. Atur CRS proyek ke **EPSG:3857**. Buka **Processing Toolbox**, cari **Generate XYZ tiles (MBTiles)**, lalu pilih CRS extent **EPSG:4326** dan isi X min/X max/Y min/Y max masing-masing `110.389`, `110.495`, `-7.49397`, `-7.40509`.
3. Isi **Minimum zoom** `12` dan **Maximum zoom** `16`. Pilih format tile yang sesuai (mis. PNG) dan simpan hasil sebagai `map.mbtiles` di folder aset paket.
4. Jalankan proses. Buka hasil `.mbtiles` di QGIS untuk memastikan area, gaya, dan rentang zoom tampil benar.

Cantumkan atribusi `© OpenStreetMap contributors` pada peta/aplikasi dan ikuti ketentuan ODbL untuk data turunan.

## 2. Data Elevasi SRTM (D3)

AWS Terrain Tiles menyediakan tile Skadi `.hgt.gz` publik. Tile `S08E110` mencakup lintang `-8` sampai `-7` dan bujur `110` sampai `111`, termasuk area Merbabu. Unduh dan ekstrak ke `.hgt` memakai PowerShell Windows (jalankan dari root repositori):

```powershell
$assets = Join-Path (Get-Location) 'assets\offline_packages\merbabu'
New-Item -ItemType Directory -Force -Path $assets | Out-Null
$gzPath = Join-Path $assets 'S08E110.hgt.gz'
$hgtPath = Join-Path $assets 'S08E110.hgt'

Invoke-WebRequest `
  -Uri 'https://elevation-tiles-prod.s3.amazonaws.com/skadi/S08/S08E110.hgt.gz' `
  -UseBasicParsing `
  -OutFile $gzPath

$inputStream = [System.IO.File]::OpenRead($gzPath)
$outputStream = [System.IO.File]::Create($hgtPath)
$gzipStream = [System.IO.Compression.GZipStream]::new(
  $inputStream,
  [System.IO.Compression.CompressionMode]::Decompress
)
try {
  $gzipStream.CopyTo($outputStream)
}
finally {
  $gzipStream.Dispose()
  $outputStream.Dispose()
  $inputStream.Dispose()
}

Get-Item $hgtPath | Select-Object Name, Length
Get-FileHash $hgtPath -Algorithm SHA256
```

Simpan `.hgt` hasil ekstraksi (bukan `.gz`) ke folder aset yang sama dengan `map.mbtiles`. Untuk tile Merbabu, ukuran mentah yang diharapkan `25934402` byte dan SHA-256 `7861dbc569376d1ec71d2f104d0c923cea10093bd4895312444ff963a3a60bc7`. Sumber dan dokumentasi format: [AWS Terrain Tiles](https://registry.opendata.aws/terrain-tiles/) dan [Tilezen Skadi format](https://github.com/tilezen/joerd/blob/master/docs/formats.md). Atribusi data SRTM: `SRTM data courtesy of the U.S. Geological Survey`.

## 3. Katalog paket dan verifikasi GitHub Release

Unggah `map.mbtiles` dan `.hgt` ke GitHub Release terlebih dahulu. Dari root repositori, jalankan skrip untuk membuat `catalog.json`; skrip menghitung ukuran dan SHA-256 berkas lokal serta menyusun URL berdasarkan tag Release:

```powershell
.\tools\data_prep\New-OfflinePackageCatalog.ps1 `
  -PackageId 'merbabu-v1' `
  -RouteId 'merbabu' `
  -AreaName 'Gunung Merbabu' `
  -Version 1 `
  -Bounds '110.389,-7.49397,110.495,-7.40509' `
  -ReleaseTag 'data-merbabu-v1' `
  -AssetsDirectory '.\assets\offline_packages\merbabu' `
  -OutputPath '.\tools\data_prep\catalog.json'
```

Unggah `catalog.json` ke Release yang sama. Setelah itu, unduh kembali setiap aset melalui URL pada katalog dan bandingkan ukuran serta SHA-256 dengan nilai `sizeBytes` dan `sha256`:

```powershell
$catalog = Get-Content '.\tools\data_prep\catalog.json' -Raw | ConvertFrom-Json
foreach ($file in $catalog.packages[0].files) {
  $downloadPath = Join-Path $env:TEMP ([guid]::NewGuid().ToString() + '-' + $file.name)
  try {
    Invoke-WebRequest -Uri $file.url -UseBasicParsing -OutFile $downloadPath
    $actualSize = (Get-Item $downloadPath).Length
    $actualHash = (Get-FileHash $downloadPath -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($actualSize -ne $file.sizeBytes -or $actualHash -ne $file.sha256) {
      throw "Ukuran atau SHA-256 tidak cocok: $($file.name)"
    }
    Write-Output "OK: $($file.name) HTTP 200, size, SHA-256"
  }
  finally {
    Remove-Item -LiteralPath $downloadPath -ErrorAction SilentlyContinue
  }
}
```
