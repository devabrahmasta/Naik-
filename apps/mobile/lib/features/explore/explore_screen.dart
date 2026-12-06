// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/hike_widgets.dart';
import '../map/package_catalog.dart';
import '../route/catalog.dart';
import 'home_screen.dart';
import 'team_trails.dart';
import 'trail_detail_screen.dart';
import 'trail_row.dart';

/// Tab Jelajah ("Cari jalur"): gunung di katalog lokal (US-05), lalu kartu
/// impor GPX. Jalur terverifikasi tim ada di halaman sendiri
/// ([VerifiedTrailsScreen]), dibuka dari Beranda.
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
    return ListenableBuilder(
      listenable: catalog,
      builder: (context, _) {
        final q = _query.toLowerCase();
        final found = catalog.mountains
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
              const Text('Cari jalur', style: AppTypography.title),
              const SizedBox(height: 16),
              const Text('Jalur saya', style: AppTypography.headline),
              const SizedBox(height: 12),
              if (catalog.mountains.isEmpty)
                const Text(
                  'Belum ada jalur tersimpan. Unduh jalur terverifikasi '
                  'lewat "Cari jalur pendakian" di Beranda, atau impor GPX '
                  'sendiri.',
                  style: AppTypography.caption,
                )
              else ...[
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
                const SizedBox(height: 12),
                if (found.isEmpty)
                  const Text(
                    'Gunung tidak ditemukan.',
                    style: AppTypography.body,
                  ),
                for (final m in found) _MountainRow(mountain: m),
              ],
              const SizedBox(height: 12),
              const _ImportCard(),
            ],
          ),
        );
      },
    );
  }
}

/// Jalan keluar untuk gunung yang belum didukung tim: impor GPX sendiri.
class _ImportCard extends StatelessWidget {
  const _ImportCard();

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Gunungnya belum ada?', style: AppTypography.headline),
          const SizedBox(height: 4),
          const Text(
            'Impor GPX sendiri. Jalur tetap bisa dipakai tanpa peta.',
            style: AppTypography.caption,
          ),
          const SizedBox(height: 12),
          // Wrap: berdampingan bila muat, turun ke baris baru bila layar sempit.
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              PillButton(
                label: 'Impor GPX',
                icon: Icons.file_upload_outlined,
                style: PillStyle.tonal,
                onPressed: () => importAndOpen(context),
              ),
              PillButton(
                label: 'Cari jalur pendakian',
                icon: Icons.travel_explore_rounded,
                onPressed: () => openVerifiedTrails(context),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MountainRow extends StatelessWidget {
  final Mountain mountain;
  const _MountainRow({required this.mountain});

  @override
  Widget build(BuildContext context) {
    final height = mountain.highestMeters;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => openMountain(context, mountain),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                const PhotoBox(photo: '', width: 72, height: 72, radius: 14),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(mountain.name, style: AppTypography.headline),
                      Text(
                        [
                          if (height != null) '${formatMeters(height)} mdpl',
                          '${mountain.trails.length} jalur',
                        ].join(' · '),
                        style: AppTypography.caption,
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: AppColors.ink2),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Daftar paket offline per jalur (US-03, layar 05). Dibuka dari Pengaturan.
/// Paket diambil dari `catalog.json` GitHub Releases dan dicocokkan dengan
/// area tiap GPX di katalog gunung lokal.
class DownloadsScreen extends StatelessWidget {
  const DownloadsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Paket offline'),
        actions: [
          IconButton(
            tooltip: 'Perbarui katalog paket',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: packageCatalog.load,
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([catalog, packageCatalog]),
        builder: (context, _) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Peta dan data ketinggian per area untuk dipakai tanpa sinyal. '
              'Unduh saat masih ada internet.',
              style: AppTypography.caption,
            ),
            if (packageCatalog.loading) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
            ],
            if (packageCatalog.message != null) ...[
              const SizedBox(height: 12),
              Text(packageCatalog.message!, style: AppTypography.label),
            ],
            const SizedBox(height: 16),
            if (catalog.allTrails.isEmpty)
              const Text(
                'Belum ada jalur. Impor GPX dulu dari Beranda atau Jelajah.',
                style: AppTypography.body,
              ),
            for (final trail in catalog.allTrails)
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
                onTap: () => openTrailPackage(context, trail),
              ),
          ],
        ),
      ),
    );
  }
}
