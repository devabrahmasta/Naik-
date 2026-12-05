// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/confirm_sheet.dart';
import '../../core/widgets/hike_widgets.dart';
import '../elevation/elevation_screen.dart';
import '../map/package_catalog.dart';
import '../map/package_download_screen.dart';
import '../navigation/prepare_screen.dart';
import '../route/catalog.dart';

/// Membuka unduhan paket area yang mencakup [trail] (US-03), atau
/// menjelaskan kenapa paket belum ada.
void openTrailPackage(BuildContext context, Trail trail) {
  if (!trail.packageAvailable) {
    showInfoSheet(
      context,
      icon: Icons.cloud_off_rounded,
      title: 'Paket belum tersedia',
      message:
          packageCatalog.message ??
          'Belum ada paket offline (peta + SRTM) yang mencakup seluruh '
              'jalur ${trail.name}. Tanpa paket, navigasi tetap menampilkan '
              'rute dan posisi di kanvas polos.',
    );
    return;
  }
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PackageDownloadScreen(manifest: trail.package),
    ),
  );
}

/// Layar 04: nama jalur, badge jarak, angka dari GPX, tanggal impor,
/// pil "Paket offline" (05) dan "Mulai" (06), serta hapus GPX.
/// Pil "Paket offline" hanya tampil bila ada paket yang mencakup jalur ini,
/// supaya pengguna tidak ditawari unduhan yang tidak ada isinya.
class TrailDetailScreen extends StatelessWidget {
  final Trail trail;

  const TrailDetailScreen({super.key, required this.trail});

  Future<void> _delete(BuildContext context) async {
    final ok = await showConfirmSheet(
      context,
      icon: Icons.delete_outline_rounded,
      title: 'Hapus jalur?',
      message:
          'GPX "${trail.name}" dihapus dari ${trail.mountainName}. Rekaman '
          'dan titik yang sudah tersimpan tidak ikut terhapus.',
      confirmLabel: 'Hapus',
      danger: true,
    );
    if (!ok) return;
    await catalog.delete(trail);
    if (context.mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    // Katalog paket dimuat dari internet setelah aplikasi dibuka, jadi
    // tombol paket ikut muncul begitu katalognya selesai dimuat.
    return ListenableBuilder(
      listenable: packageCatalog,
      builder: (context, _) => _build(context),
    );
  }

  Widget _build(BuildContext context) {
    final hasPackage = trail.packageAvailable;
    final ascent = trail.ascentMeters;
    final start = trail.startMeters;
    final highest = trail.highestMeters;
    return PhotoHeaderPage(
      photo: '',
      bottom: Row(
        children: [
          if (hasPackage) ...[
            Expanded(
              child: PillButton(
                label: 'Paket offline',
                icon: Icons.download_rounded,
                style: PillStyle.tonal,
                onPressed: () => openTrailPackage(context, trail),
              ),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: PillButton(
              label: 'Mulai',
              icon: Icons.hiking_rounded,
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => PrepareScreen(trail: trail),
                ),
              ),
            ),
          ),
        ],
      ),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(trail.name, style: AppTypography.title),
                  const SizedBox(height: 4),
                  Text(trail.mountainName, style: AppTypography.caption),
                ],
              ),
            ),
            NumberBadge(number: formatKm(trail.distanceKm), unit: 'km'),
          ],
        ),
        const SizedBox(height: 16),
        const Text('Sekilas jalur', style: AppTypography.headline),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: InfoTile(
                icon: Icons.trending_up_rounded,
                label: 'Total naik',
                value: ascent == null ? '-' : '${formatMeters(ascent)} m',
              ),
            ),
            Expanded(
              child: InfoTile(
                icon: Icons.scatter_plot_outlined,
                label: 'Titik GPX',
                value: '${trail.pointCount}',
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: InfoTile(
                icon: Icons.cabin_outlined,
                label: 'Titik awal',
                value: start == null ? '-' : '${formatMeters(start)} mdpl',
              ),
            ),
            Expanded(
              child: InfoTile(
                icon: Icons.flag_outlined,
                label: 'Tertinggi',
                value: highest == null ? '-' : '${formatMeters(highest)} mdpl',
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        // US-08: profil elevasi SRTM dan estimasi waktu Tobler.
        Material(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(20),
          child: ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            leading: const Icon(
              Icons.show_chart_rounded,
              color: AppColors.primaryText,
            ),
            title: const Text('Profil elevasi & estimasi waktu'),
            subtitle: const Text('Naik, turun, dan ETA per kilometer'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => ElevationScreen(trail: trail),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          trail.hasElevation
              ? 'Diimpor ${formatDate(trail.importedAt)}. Angka ketinggian '
                    'dari GPX.'
              : 'Diimpor ${formatDate(trail.importedAt)}. GPX ini tidak '
                    'berisi ketinggian.',
          style: AppTypography.caption,
        ),
        if (!hasPackage) ...[
          const SizedBox(height: 4),
          const Text(
            'Peta offline untuk area ini belum tersedia. Navigasi tetap '
            'menampilkan rute dan posisimu di kanvas polos.',
            style: AppTypography.caption,
          ),
        ],
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => _delete(context),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            icon: const Icon(Icons.delete_outline_rounded),
            label: const Text('Hapus jalur ini'),
          ),
        ),
      ],
    );
  }
}
