// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/confirm_sheet.dart';
import '../../core/widgets/hike_widgets.dart';
import '../map/package_download_screen.dart';
import 'catalog.dart';
import 'home_screen.dart';
import 'trail_row.dart';

/// Tab Jelajah: cari dan daftar semua gunung.
class ExploreScreen extends StatefulWidget {
  final FocusNode? searchFocus; // dari Beranda: kolom cari langsung aktif

  const ExploreScreen({super.key, this.searchFocus});

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final q = _query.toLowerCase();
    final found = mountains
        .where(
          (m) =>
              m.name.toLowerCase().contains(q) ||
              m.trails.any((t) => t.name.toLowerCase().contains(q)),
        )
        .toList();
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Jelajah', style: AppTypography.title),
          const SizedBox(height: 12),
          TextField(
            focusNode: widget.searchFocus,
            textInputAction: TextInputAction.search,
            onChanged: (v) => setState(() => _query = v),
            decoration: InputDecoration(
              hintText: 'Cari gunung atau jalur',
              prefixIcon: const Icon(Icons.search_rounded),
              filled: true,
              fillColor: AppColors.surface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(999),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (found.isEmpty)
            const Text('Gunung tidak ditemukan.', style: AppTypography.body),
          for (final m in found)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Material(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(20),
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => openMountain(context, m),
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Row(
                      children: [
                        PhotoBox(
                          photo: m.photo,
                          width: 72,
                          height: 72,
                          radius: 14,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(m.name, style: AppTypography.headline),
                              Text(
                                '${formatMeters(m.heightMeters)} mdpl · '
                                '${m.trails.length} jalur · ${m.province}',
                                style: AppTypography.caption,
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: AppColors.ink2,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Daftar paket offline per jalur (US-03, layar 05). Dibuka dari Pengaturan.
class DownloadsScreen extends StatelessWidget {
  const DownloadsScreen({super.key});

  void _open(BuildContext context, Trail trail) {
    if (!trail.packageAvailable) {
      showInfoSheet(
        context,
        icon: Icons.cloud_off_rounded,
        title: 'Paket belum tersedia',
        message:
            'Paket offline ${trail.name} belum diunggah tim. Selama ada sinyal, '
            'layar navigasi memakai peta online.',
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PackageDownloadScreen(manifest: trail.package),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Paket offline')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Peta dan data ketinggian per jalur untuk dipakai tanpa sinyal.',
            style: AppTypography.caption,
          ),
          const SizedBox(height: 16),
          for (final trail in allTrails)
            TrailRow(
              trail: trail,
              trailing: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: trail.packageAvailable
                      ? AppColors.tonal
                      : AppColors.divider,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  trail.packageAvailable
                      ? trail.package.estimatedSizeLabel
                      : 'Belum ada',
                  style: AppTypography.caption,
                ),
              ),
              onTap: () => _open(context, trail),
            ),
        ],
      ),
    );
  }
}
