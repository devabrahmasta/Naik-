// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/hike_widgets.dart';
import 'catalog.dart';
import 'mountain_detail_screen.dart';
import 'trail_detail_screen.dart';

void openMountain(BuildContext context, Mountain m) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => MountainDetailScreen(mountain: m)),
  );
}

/// Layar 02 Beranda: foto header, sapaan, kolom cari, gunung unggulan,
/// gunung lain, rekomendasi jalur.
class HomeScreen extends StatelessWidget {
  final VoidCallback onSearch; // membuka tab Jelajah

  const HomeScreen({super.key, required this.onSearch});

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final featured = mountains.first;
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        Stack(
          children: [
            const PhotoBox(
              photo: 'merbabu-green.jpg',
              height: 280,
              width: double.infinity,
              radius: 0,
            ),
            // Gradien gelap di belakang teks putih (design.md bagian 2).
            Container(
              height: 280,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x99000000), Color(0x00000000)],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(16, top + 48, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Halo, Pendaki',
                    style: AppTypography.title.copyWith(color: Colors.white),
                  ),
                  Text(
                    'Mau mendaki ke mana hari ini?',
                    style: AppTypography.body.copyWith(color: Colors.white),
                  ),
                  const SizedBox(height: 36),
                  Material(
                    color: AppColors.surface,
                    shape: const StadiumBorder(),
                    elevation: 0,
                    child: InkWell(
                      customBorder: const StadiumBorder(),
                      onTap: onSearch,
                      child: const SizedBox(
                        height: 52,
                        child: Row(
                          children: [
                            SizedBox(width: 16),
                            Icon(Icons.search_rounded, color: AppColors.ink2),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Cari gunung atau jalur',
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.body,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // shortcut: "Gunung unggulan" adalah gunung pertama di katalog;
              // ganti dengan gunung terdekat dari posisi GPS bila katalog punya koordinat.
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.tonal,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Gunung unggulan',
                            style: AppTypography.caption,
                          ),
                          Text(featured.name, style: AppTypography.headline),
                          Text(
                            '${formatMeters(featured.heightMeters)} mdpl · '
                            '${featured.trails.length} jalur',
                            style: AppTypography.caption,
                          ),
                          const SizedBox(height: 10),
                          PillButton(
                            label: 'Lihat jalur',
                            style: PillStyle.dark,
                            onPressed: () => openMountain(context, featured),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    PhotoBox(
                      photo: featured.photo,
                      width: 92,
                      height: 92,
                      radius: 18,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              const Text('Gunung lain', style: AppTypography.headline),
              const SizedBox(height: 12),
              Row(
                children: [
                  for (final m in mountains)
                    Padding(
                      padding: const EdgeInsets.only(right: 16),
                      child: InkWell(
                        onTap: () => openMountain(context, m),
                        child: Column(
                          children: [
                            PhotoBox(
                              photo: m.photo,
                              width: 64,
                              height: 64,
                              radius: 32,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              m.name.replaceFirst('Gunung ', ''),
                              style: AppTypography.caption,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              const Text('Rekomendasi jalur', style: AppTypography.headline),
              const SizedBox(height: 12),
              for (final trail in mountains.first.trails.take(2))
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: InkWell(
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => TrailDetailScreen(trail: trail),
                      ),
                    ),
                    child: Stack(
                      children: [
                        PhotoBox(
                          photo: trail.photo,
                          height: 160,
                          width: double.infinity,
                          radius: 24,
                        ),
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: const BoxDecoration(
                              borderRadius: BorderRadius.vertical(
                                bottom: Radius.circular(24),
                              ),
                              gradient: LinearGradient(
                                begin: Alignment.bottomCenter,
                                end: Alignment.topCenter,
                                colors: [Color(0xB3000000), Color(0x00000000)],
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  trail.name,
                                  style: AppTypography.headline.copyWith(
                                    color: Colors.white,
                                  ),
                                ),
                                Text(
                                  'Gunung ${trail.mountainName} · '
                                  '${formatKm(trail.distanceKm)} km · ${trail.duration}',
                                  style: AppTypography.caption.copyWith(
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
