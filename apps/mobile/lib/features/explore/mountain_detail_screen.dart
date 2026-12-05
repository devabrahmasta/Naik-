// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/hike_widgets.dart';
import '../route/catalog.dart';
import 'home_screen.dart';
import 'trail_detail_screen.dart';
import 'trail_row.dart';

/// Layar 03: nama gunung, tinggi tertinggi dari GPX, daftar semua GPX
/// gunung ini, dan tombol "Tambah GPX" (satu gunung bisa banyak GPX, US-05).
class MountainDetailScreen extends StatelessWidget {
  final Mountain mountain;

  const MountainDetailScreen({super.key, required this.mountain});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: catalog,
      builder: (context, _) {
        // Ambil versi terbaru dari katalog, supaya GPX yang baru ditambah
        // atau dihapus langsung terlihat.
        final m = catalog.mountainNamed(mountain.name) ??
            Mountain(name: mountain.name, trails: const []);
        final height = m.highestMeters;
        return PhotoHeaderPage(
          photo: '',
          bottom: PillButton(
            label: 'Tambah GPX',
            icon: Icons.file_upload_outlined,
            style: PillStyle.tonal,
            onPressed: () => importAndOpen(context, mountainName: m.name),
          ),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: Text(m.name, style: AppTypography.title)),
                if (height != null)
                  NumberBadge(number: formatMeters(height), unit: 'mdpl'),
              ],
            ),
            const SizedBox(height: 20),
            const Text('Pilih jalur', style: AppTypography.headline),
            Text(
              m.trails.isEmpty
                  ? 'Belum ada jalur. Tambah GPX untuk gunung ini.'
                  : '${m.trails.length} berkas GPX, yang terbaru di atas',
              style: AppTypography.caption,
            ),
            const SizedBox(height: 12),
            for (final trail in m.trails)
              TrailRow(
                trail: trail,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => TrailDetailScreen(trail: trail),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
