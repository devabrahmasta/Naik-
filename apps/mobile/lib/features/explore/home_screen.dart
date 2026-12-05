// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/hike_widgets.dart';
import '../route/catalog.dart';
import '../route/gpx_import.dart';
import 'mountain_detail_screen.dart';
import 'trail_detail_screen.dart';

void openMountain(BuildContext context, Mountain m) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => MountainDetailScreen(mountain: m)),
  );
}

void openTrail(BuildContext context, Trail t) {
  Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => TrailDetailScreen(trail: t)));
}

/// Impor GPX dari mana saja, lalu buka detail jalur yang baru tersimpan.
Future<void> importAndOpen(BuildContext context, {String? mountainName}) async {
  final trail = await importGpxToCatalog(context, mountainName: mountainName);
  if (trail != null && context.mounted) openTrail(context, trail);
}

/// Teks ringkas satu jalur: jarak · total naik · jumlah titik.
String trailSummary(Trail t) {
  final ascent = t.ascentMeters;
  return [
    '${formatKm(t.distanceKm)} km',
    if (ascent != null) '+${formatMeters(ascent)} m',
    '${t.pointCount} titik',
  ].join(' · ');
}

/// Layar 02 Beranda: header foto yang menciut saat digulir, kolom cari,
/// baris kartu gunung dari katalog lokal (US-05), dan jalur terbaru.
class HomeScreen extends StatefulWidget {
  final VoidCallback onSearch; // membuka tab Jelajah

  const HomeScreen({super.key, required this.onSearch});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _headerHeight = 300.0;
  final ScrollController _scroll = ScrollController();
  bool _collapsed = false; // header sudah tergulir habis

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      final collapsed = _scroll.offset > _headerHeight - 120;
      if (collapsed != _collapsed) setState(() => _collapsed = collapsed);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: catalog,
      builder: (context, _) {
        final mountains = catalog.mountains;
        final latest = catalog.allTrails.toList()
          ..sort((a, b) => b.importedAt.compareTo(a.importedAt));
        return CustomScrollView(
          controller: _scroll,
          slivers: [
            SliverAppBar(
              pinned: true,
              toolbarHeight: 0,
              expandedHeight: _headerHeight,
              backgroundColor: AppColors.bg,
              surfaceTintColor: Colors.transparent,
              // Ikon status bar putih di atas foto, gelap setelah foto tergulir.
              systemOverlayStyle: _collapsed
                  ? SystemUiOverlayStyle.dark
                  : SystemUiOverlayStyle.light,
              flexibleSpace: FlexibleSpaceBar(
                collapseMode: CollapseMode.parallax,
                background: _Header(onSearch: widget.onSearch),
              ),
            ),
            SliverToBoxAdapter(
              child: _SectionTitle(
                'Gunung',
                action: TextButton.icon(
                  onPressed: () => importAndOpen(context),
                  icon: const Icon(Icons.file_upload_outlined),
                  label: const Text('Impor GPX'),
                ),
              ),
            ),
            if (mountains.isEmpty)
              const SliverToBoxAdapter(child: _EmptyCatalog())
            else ...[
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 196,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: mountains.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    itemBuilder: (context, i) =>
                        _MountainCard(mountain: mountains[i]),
                  ),
                ),
              ),
              const SliverToBoxAdapter(child: _SectionTitle('Jalur terbaru')),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                sliver: SliverList.separated(
                  itemCount: latest.length > 5 ? 5 : latest.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, i) => _TrailCard(trail: latest[i]),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Katalog masih kosong: ajak pengguna mengimpor GPX pertama.
class _EmptyCatalog extends StatelessWidget {
  const _EmptyCatalog();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: SurfaceCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.route_outlined, color: AppColors.primaryText),
            const SizedBox(height: 8),
            const Text('Belum ada jalur', style: AppTypography.headline),
            const SizedBox(height: 4),
            const Text(
              'Impor berkas GPX jalur pendakian. Saat menyimpan, pilih atau '
              'ketik nama gunungnya.',
              style: AppTypography.caption,
            ),
            const SizedBox(height: 16),
            PillButton(
              label: 'Impor GPX',
              icon: Icons.file_upload_outlined,
              onPressed: () => importAndOpen(context),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final VoidCallback onSearch;

  const _Header({required this.onSearch});

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const PhotoBox(photo: 'merbabu-green.jpg', radius: 0),
        // Gelap di atas (status bar) dan di bawah (teks), terang di tengah.
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x80000000), Color(0x00000000), Color(0x99000000)],
              stops: [0, 0.4, 1],
            ),
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: 20,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Halo, Pendaki',
                style: AppTypography.display.copyWith(color: Colors.white),
              ),
              const SizedBox(height: 4),
              Text(
                'Mau mendaki ke mana hari ini?',
                style: AppTypography.body.copyWith(color: Colors.white),
              ),
              const SizedBox(height: 16),
              Material(
                color: AppColors.surface,
                shape: const StadiumBorder(),
                elevation: 2,
                shadowColor: const Color(0x331F2A1C),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: onSearch,
                  child: const SizedBox(
                    height: 52,
                    child: Row(
                      children: [
                        SizedBox(width: 16),
                        Icon(Icons.search_rounded, color: AppColors.ink2),
                        SizedBox(width: 10),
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
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;
  final Widget? action;
  const _SectionTitle(this.text, {this.action});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 24, 8, 12),
    child: Row(
      children: [
        Expanded(child: Text(text, style: AppTypography.title)),
        ?action,
      ],
    ),
  );
}

/// Kartu gunung 150 × 196: nama, tinggi tertinggi dari GPX, jumlah jalur.
/// Gunung hasil impor tidak punya foto, jadi kartunya berwarna polos.
class _MountainCard extends StatelessWidget {
  final Mountain mountain;
  const _MountainCard({required this.mountain});

  @override
  Widget build(BuildContext context) {
    final height = mountain.highestMeters;
    return SizedBox(
      width: 150,
      child: _Tile(
        radius: 20,
        onTap: () => openMountain(context, mountain),
        label: mountain.name,
        bottom: [
          Text(
            mountain.name,
            style: AppTypography.headline.copyWith(color: Colors.white),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            [
              if (height != null) '${formatMeters(height)} mdpl',
              '${mountain.trails.length} jalur',
            ].join(' · '),
            style: AppTypography.caption.copyWith(color: Colors.white),
          ),
        ],
      ),
    );
  }
}

/// Kartu jalur terbaru: nama jalur, gunung, dan ringkasan angka.
class _TrailCard extends StatelessWidget {
  final Trail trail;
  const _TrailCard({required this.trail});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 120,
      child: _Tile(
        radius: 24,
        onTap: () => openTrail(context, trail),
        label: '${trail.name}, ${trail.mountainName}',
        bottom: [
          Text(
            trail.name,
            style: AppTypography.headline.copyWith(color: Colors.white),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            '${trail.mountainName} · ${trailSummary(trail)}',
            style: AppTypography.caption.copyWith(color: Colors.white),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

/// Kotak hijau tua yang bisa diketuk, dengan ikon gunung dan teks putih.
class _Tile extends StatelessWidget {
  final double radius;
  final VoidCallback onTap;
  final String label;
  final List<Widget> bottom;

  const _Tile({
    required this.radius,
    required this.onTap,
    required this.label,
    required this.bottom,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(radius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            fit: StackFit.expand,
            children: [
              const Positioned(
                right: -12,
                top: -8,
                child: Icon(
                  Icons.terrain_rounded,
                  size: 96,
                  color: Color(0x33FFFFFF),
                ),
              ),
              Positioned(
                left: 14,
                right: 14,
                bottom: 12,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: bottom,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
