// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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

void openTrail(BuildContext context, Trail t) {
  Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => TrailDetailScreen(trail: t)));
}

/// Layar 02 Beranda: header foto yang menciut saat digulir, kolom cari,
/// baris kartu gunung, dan rekomendasi jalur dari gunung yang berbeda.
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
    // Satu jalur pertama dari tiap gunung, supaya rekomendasinya beragam.
    final picks = [for (final m in mountains) m.trails.first];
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
        const SliverToBoxAdapter(child: _SectionTitle('Gunung')),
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
        const SliverToBoxAdapter(child: _SectionTitle('Rekomendasi jalur')),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          sliver: SliverList.separated(
            itemCount: picks.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (context, i) => _TrailCard(trail: picks[i]),
          ),
        ),
      ],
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
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 24, 16, 12),
    child: Text(text, style: AppTypography.title),
  );
}

/// Kartu foto gunung 150 × 196 dengan nama dan tinggi di atas gradien.
class _MountainCard extends StatelessWidget {
  final Mountain mountain;
  const _MountainCard({required this.mountain});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 150,
      child: _PhotoTile(
        photo: mountain.photo,
        radius: 20,
        onTap: () => openMountain(context, mountain),
        label: mountain.name,
        bottom: [
          Text(
            mountain.name.replaceFirst('Gunung ', ''),
            style: AppTypography.headline.copyWith(color: Colors.white),
          ),
          Text(
            '${formatMeters(mountain.heightMeters)} mdpl · '
            '${mountain.trails.length} jalur',
            style: AppTypography.caption.copyWith(color: Colors.white),
          ),
        ],
      ),
    );
  }
}

/// Kartu foto jalur dengan chip kesulitan dan ringkasan angka.
class _TrailCard extends StatelessWidget {
  final Trail trail;
  const _TrailCard({required this.trail});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 180,
      child: _PhotoTile(
        photo: trail.photo,
        radius: 24,
        onTap: () => openTrail(context, trail),
        label: '${trail.name}, Gunung ${trail.mountainName}',
        topLeft: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            trail.difficulty,
            style: AppTypography.caption.copyWith(color: AppColors.ink),
          ),
        ),
        bottom: [
          Text(
            trail.name,
            style: AppTypography.headline.copyWith(color: Colors.white),
          ),
          Text(
            'Gunung ${trail.mountainName} · ${formatKm(trail.distanceKm)} km · '
            '${trail.duration} · +${formatMeters(trail.ascentMeters)} m',
            style: AppTypography.caption.copyWith(color: Colors.white),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

/// Foto yang bisa diketuk, dengan gradien bawah untuk teks putih.
class _PhotoTile extends StatelessWidget {
  final String photo;
  final double radius;
  final VoidCallback onTap;
  final String label;
  final List<Widget> bottom;
  final Widget? topLeft;

  const _PhotoTile({
    required this.photo,
    required this.radius,
    required this.onTap,
    required this.label,
    required this.bottom,
    this.topLeft,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Stack(
          fit: StackFit.expand,
          children: [
            PhotoBox(photo: photo, radius: 0),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x00000000), Color(0xB3000000)],
                  stops: [0.45, 1],
                ),
              ),
            ),
            if (topLeft != null) Positioned(left: 12, top: 12, child: topLeft!),
            Positioned(
              left: 14,
              right: 14,
              bottom: 12,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: bottom,
              ),
            ),
            // Efek ketuk di atas foto.
            Material(
              type: MaterialType.transparency,
              child: InkWell(onTap: onTap),
            ),
          ],
        ),
      ),
    );
  }
}
