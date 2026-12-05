// ignore: deprecated_member_use
import 'package:flutter/material.dart' hide Route;
import 'package:geo_core/geo_core.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/hike_widgets.dart';
import '../explore/trail_detail_screen.dart';
import '../route/catalog.dart';
import 'elevation_chart.dart';
import 'elevation_sources.dart';

/// Ringkasan ETA satu potongan rute (per 1 km).
class EtaSection {
  final double startKm;
  final double endKm;
  final double ascentMeters;
  final double descentMeters;
  final double seconds;

  const EtaSection({
    required this.startKm,
    required this.endKm,
    required this.ascentMeters,
    required this.descentMeters,
    required this.seconds,
  });
}

/// Menggabungkan segmen 30 m dari profil menjadi potongan [sectionMeters]
/// supaya daftar ETA mudah dibaca (PRD US-08: ETA per segmen).
List<EtaSection> etaSections(
  ElevationProfile profile, {
  double sectionMeters = 1000,
}) {
  final result = <EtaSection>[];
  var start = 0.0;
  var up = 0.0, down = 0.0, seconds = 0.0;
  var end = 0.0;
  for (final s in profile.segments) {
    if (s.elevationDeltaMeters > 0) {
      up += s.elevationDeltaMeters;
    } else {
      down -= s.elevationDeltaMeters;
    }
    if (s.travelTimeSeconds.isFinite) seconds += s.travelTimeSeconds;
    end = s.endMeters;
    if (end - start >= sectionMeters) {
      result.add(
        EtaSection(
          startKm: start / 1000,
          endKm: end / 1000,
          ascentMeters: up,
          descentMeters: down,
          seconds: seconds,
        ),
      );
      start = end;
      up = 0;
      down = 0;
      seconds = 0;
    }
  }
  if (end > start) {
    result.add(
      EtaSection(
        startKm: start / 1000,
        endKm: end / 1000,
        ascentMeters: up,
        descentMeters: down,
        seconds: seconds,
      ),
    );
  }
  return result;
}

/// Contoh: 8100 detik -> "2 j 15 mnt", 900 -> "15 mnt".
String formatEta(double seconds) {
  final minutes = (seconds / 60).round();
  final h = minutes ~/ 60;
  final m = minutes % 60;
  if (h == 0) return '$m mnt';
  return m == 0 ? '$h j' : '$h j $m mnt';
}

/// Hasil hitung profil beserta sumber ketinggiannya.
class ProfileResult {
  final ElevationProfile? profile;
  final bool fromSrtm; // false: memakai <ele> GPX sebagai cadangan
  const ProfileResult(this.profile, {required this.fromSrtm});
}

/// Profil elevasi dari SRTM bila paketnya ada; bila tidak, dari `<ele>` GPX.
ProfileResult buildProfile(Trail trail, ElevationProvider? srtm) {
  final route = Route(trail.name, [trail.points]);
  if (srtm != null) {
    final p = ElevationProfileBuilder.build(
      route: route,
      elevationProvider: srtm,
    );
    if (p != null) return ProfileResult(p, fromSrtm: true);
  }
  final gpx = GpxElevation(trail.points);
  if (gpx.isEmpty) return const ProfileResult(null, fromSrtm: false);
  return ProfileResult(
    ElevationProfileBuilder.build(route: route, elevationProvider: gpx),
    fromSrtm: false,
  );
}

/// Layar profil elevasi dan estimasi waktu tempuh Tobler (US-08).
class ElevationScreen extends StatefulWidget {
  final Trail trail;

  /// Pembaca tile SRTM; diganti di tes.
  final Future<ElevationProvider?> Function(Trail trail) loadSrtm;

  const ElevationScreen({
    super.key,
    required this.trail,
    this.loadSrtm = loadPackageSrtm,
  });

  @override
  State<ElevationScreen> createState() => _ElevationScreenState();
}

class _ElevationScreenState extends State<ElevationScreen> {
  late final Future<ProfileResult> _result = widget
      .loadSrtm(widget.trail)
      .then((srtm) => buildProfile(widget.trail, srtm));

  void _offerDownload() => openTrailPackage(context, widget.trail);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Profil elevasi')),
      body: FutureBuilder<ProfileResult>(
        future: _result,
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final result = snap.data!;
          final profile = result.profile;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(widget.trail.name, style: AppTypography.title),
              Text(widget.trail.mountainName, style: AppTypography.caption),
              const SizedBox(height: 16),
              // Kartu SRTM hanya muncul bila ada yang bisa dilakukan:
              // paket untuk area ini tersedia, atau profil kosong sama sekali.
              if (!result.fromSrtm &&
                  (widget.trail.packageAvailable || profile == null)) ...[
                _NoSrtmCard(
                  usingGpx: profile != null,
                  canDownload: widget.trail.packageAvailable,
                  onDownload: _offerDownload,
                ),
                const SizedBox(height: 16),
              ],
              if (profile != null) ..._profileParts(profile, result.fromSrtm),
            ],
          );
        },
      ),
    );
  }

  List<Widget> _profileParts(ElevationProfile p, bool fromSrtm) {
    final sections = etaSections(p);
    return [
      SurfaceCard(child: ElevationChart(profile: p)),
      const SizedBox(height: 4),
      Text(
        fromSrtm
            ? (p.dataComplete
                  ? 'Sumber: SRTM 1″'
                  : 'Sumber: SRTM 1″. Sebagian rute di luar tile yang diunduh.')
            : 'Sumber: ketinggian di berkas GPX',
        style: AppTypography.caption,
      ),
      const SizedBox(height: 16),
      Row(
        children: [
          Expanded(
            child: InfoTile(
              icon: Icons.trending_up_rounded,
              label: 'Total naik',
              value: '${formatMeters(p.totalAscentMeters.round())} m',
            ),
          ),
          Expanded(
            child: InfoTile(
              icon: Icons.trending_down_rounded,
              label: 'Total turun',
              value: '${formatMeters(p.totalDescentMeters.round())} m',
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: InfoTile(
              icon: Icons.south_rounded,
              label: 'Terendah',
              value: '${formatMeters(p.minimumElevationMeters.round())} m',
            ),
          ),
          Expanded(
            child: InfoTile(
              icon: Icons.north_rounded,
              label: 'Tertinggi',
              value: '${formatMeters(p.maximumElevationMeters.round())} m',
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      InfoTile(
        icon: Icons.schedule_rounded,
        label: 'Estimasi waktu (Tobler)',
        value: formatEta(p.estimatedTimeSeconds),
      ),
      const SizedBox(height: 20),
      const Text('Estimasi per kilometer', style: AppTypography.headline),
      const SizedBox(height: 8),
      SurfaceCard(
        child: Column(
          children: [
            for (final s in sections)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Km ${_km(s.startKm)}–${_km(s.endKm)}',
                        style: AppTypography.label,
                      ),
                    ),
                    Text(
                      '+${s.ascentMeters.round()} / '
                      '-${s.descentMeters.round()} m',
                      style: AppTypography.caption,
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 72,
                      child: Text(
                        formatEta(s.seconds),
                        textAlign: TextAlign.right,
                        style: AppTypography.label,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 8),
      const Text(
        'Estimasi memakai fungsi Tobler, W = 6·e^(−3,5·|S+0,05|) km/jam, '
        'tanpa waktu istirahat.',
        style: AppTypography.caption,
      ),
    ];
  }

  String _km(double km) => km.toStringAsFixed(1).replaceAll('.', ',');
}

/// Tile SRTM belum diunduh: pesan dan tawaran unduh (PRD US-08).
class _NoSrtmCard extends StatelessWidget {
  final bool usingGpx;
  final bool canDownload; // false: belum ada paket untuk area ini
  final VoidCallback onDownload;

  const _NoSrtmCard({
    required this.usingGpx,
    required this.canDownload,
    required this.onDownload,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.warnBg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Data ketinggian SRTM belum diunduh',
            style: AppTypography.headline,
          ),
          const SizedBox(height: 4),
          Text(
            !canDownload
                ? 'GPX ini tidak berisi ketinggian dan paket offline untuk '
                      'area ini belum tersedia, jadi profil belum bisa '
                      'ditampilkan.'
                : usingGpx
                ? 'Sementara profil memakai ketinggian dari berkas GPX. Unduh '
                      'paket offline untuk profil dari SRTM.'
                : 'GPX ini tidak berisi ketinggian, jadi profil belum bisa '
                      'ditampilkan. Unduh paket offline jalur ini dulu.',
            style: AppTypography.caption,
          ),
          if (canDownload) ...[
            const SizedBox(height: 12),
            PillButton(
              label: 'Unduh paket',
              icon: Icons.download_rounded,
              style: PillStyle.tonal,
              onPressed: onDownload,
            ),
          ],
        ],
      ),
    );
  }
}
