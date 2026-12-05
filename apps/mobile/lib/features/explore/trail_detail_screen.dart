// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/confirm_sheet.dart';
import '../../core/widgets/hike_widgets.dart';
import '../map/package_download_screen.dart';
import '../navigation/prepare_screen.dart';
import 'catalog.dart';

/// Layar 04: foto, badge jarak, deskripsi, grid info, daftar pos,
/// pil "Unduh paket" (05) dan "Mulai" (06).
class TrailDetailScreen extends StatelessWidget {
  final Trail trail;

  const TrailDetailScreen({super.key, required this.trail});

  @override
  Widget build(BuildContext context) {
    return PhotoHeaderPage(
      photo: trail.photo,
      bottom: Row(
        children: [
          Expanded(
            child: PillButton(
              label: 'Paket offline',
              icon: Icons.download_rounded,
              style: PillStyle.tonal,
              onPressed: () {
                if (!trail.packageAvailable) {
                  showInfoSheet(
                    context,
                    icon: Icons.cloud_off_rounded,
                    title: 'Paket belum tersedia',
                    message:
                        'Paket offline ${trail.name} belum diunggah tim. Selama '
                        'ada sinyal, layar navigasi memakai peta online.',
                  );
                  return;
                }
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        PackageDownloadScreen(manifest: trail.package),
                  ),
                );
              },
            ),
          ),
          const SizedBox(width: 12),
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
                  Text(
                    'Gunung ${trail.mountainName}',
                    style: AppTypography.caption,
                  ),
                ],
              ),
            ),
            NumberBadge(number: formatKm(trail.distanceKm), unit: 'km'),
          ],
        ),
        const SizedBox(height: 16),
        const Text('Deskripsi', style: AppTypography.headline),
        const SizedBox(height: 4),
        Text(
          trail.description,
          style: AppTypography.body.copyWith(color: AppColors.ink2),
        ),
        const SizedBox(height: 16),
        const Text('Sekilas jalur', style: AppTypography.headline),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: InfoTile(
                icon: Icons.schedule_rounded,
                label: 'Estimasi',
                value: trail.duration,
              ),
            ),
            Expanded(
              child: InfoTile(
                icon: Icons.trending_up_rounded,
                label: 'Total naik',
                value: '${formatMeters(trail.ascentMeters)} m',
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
                label: 'Basecamp',
                value: '${formatMeters(trail.basecampMeters)} mdpl',
              ),
            ),
            Expanded(
              child: InfoTile(
                icon: Icons.flag_outlined,
                label: 'Kesulitan',
                value: trail.difficulty,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        const Text('Pos', style: AppTypography.headline),
        const SizedBox(height: 8),
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < trail.posts.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    '${i + 1}. ${trail.posts[i]}',
                    style: AppTypography.body,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Garis jalur ditampilkan setelah GPX jalur diimpor dari layar navigasi.',
          style: AppTypography.caption,
        ),
      ],
    );
  }
}
