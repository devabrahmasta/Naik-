// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geo_core/geo_core.dart';
import 'package:latlong2/latlong.dart' hide Path;

import '../../core/theme/app_theme.dart';
import '../../core/widgets/hike_widgets.dart';
import '../elevation/elevation_chart.dart';
import '../map/offline_map_tile_provider.dart';
import '../route/export_screen.dart';
import 'session_assets.dart';
import 'tracking_controls_sheet.dart';
import 'tracking_models.dart';

/// Layar 10 Ringkasan (US-12): statistik, peta jejak aktual offline, profil
/// elevasi SRTM (fallback GNSS), daftar waypoint sesi, serta ekspor CSV/GPX.
class SummaryScreen extends StatefulWidget {
  final TrackingSessionSnapshot session;
  final Future<bool> Function(String fileName, String text) save;
  final Future<SummarySessionAssets> Function(TrackingSessionSnapshot session)
  loadAssets;

  const SummaryScreen({
    super.key,
    required this.session,
    this.save = saveTextFile,
    this.loadAssets = loadSessionAssets,
  });

  @override
  State<SummaryScreen> createState() => _SummaryScreenState();
}

class _SummaryScreenState extends State<SummaryScreen> {
  late Future<SummarySessionAssets> _assetsFuture;

  @override
  void initState() {
    super.initState();
    _assetsFuture = widget.loadAssets(widget.session);
  }

  @override
  void didUpdateWidget(covariant SummaryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session.id != widget.session.id ||
        oldWidget.loadAssets != widget.loadAssets) {
      _assetsFuture = widget.loadAssets(widget.session);
    }
  }

  Future<void> _export(BuildContext context, bool csv) async {
    final session = widget.session;
    final name = session.routeName ?? 'Pendakian';
    final ok = csv
        ? await widget.save(
            'hikenav-${session.id}.csv',
            fixLogToCsv(session.fixLogs),
          )
        : await widget.save(
            'hikenav-${session.id}.gpx',
            fixLogToGpx(session.fixLogs, name),
          );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(ok ? 'Berkas tersimpan.' : 'Ekspor dibatalkan.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final end = session.endedAt ?? DateTime.now();
    final moving = session.movingDurationAt(end);
    final total = session.totalDurationAt(end);
    final trackPoints = sessionTrackGeoPoints(session);
    final gnssAltitudes = [
      for (final point in trackPoints)
        if (point.ele != null) point.ele!,
    ];

    return FutureBuilder<SummarySessionAssets>(
      future: _assetsFuture,
      builder: (context, snap) {
        final loading = snap.connectionState != ConnectionState.done;
        final assets = snap.data;
        final elevation = assets?.elevation;
        final profile = elevation?.profile;
        final fromSrtm = elevation?.fromSrtm ?? false;
        final waypoints = assets?.waypoints ?? const <Waypoint>[];
        final useSrtmStats =
            fromSrtm && profile != null && profile.dataComplete;
        final ascentMeters = useSrtmStats
            ? profile.totalAscentMeters
            : session.totalAscentMeters;
        final descentMeters = useSrtmStats
            ? profile.totalDescentMeters
            : session.totalDescentMeters;

        return PhotoHeaderPage(
          photo: 'merbabu-sabana.jpg',
          bottom: Row(
            children: [
              Expanded(
                child: PillButton(
                  label: 'Ekspor CSV',
                  style: PillStyle.tonal,
                  onPressed: () => _export(context, true),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: PillButton(
                  label: 'Ekspor GPX',
                  onPressed: () => _export(context, false),
                ),
              ),
            ],
          ),
          children: [
            const Text('Pendakian selesai', style: AppTypography.title),
            Text(
              '${session.routeName ?? 'Tanpa nama jalur'} · '
              '${formatDateTime(session.startedAt)}',
              style: AppTypography.caption,
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _BigTile(
                    value: TrackingControlsSheet.formatDistance(
                      session.distanceMeters,
                    ),
                    label: 'Jarak',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _BigTile(
                    value: TrackingControlsSheet.formatDuration(moving),
                    label: 'Waktu bergerak',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SurfaceCard(
              child: Row(
                children: [
                  Expanded(
                    child: InfoTile(
                      icon: Icons.trending_up_rounded,
                      label: 'Naik',
                      value: '${ascentMeters.round()} m',
                    ),
                  ),
                  Expanded(
                    child: InfoTile(
                      icon: Icons.trending_down_rounded,
                      label: 'Turun',
                      value: '${descentMeters.round()} m',
                    ),
                  ),
                  Expanded(
                    child: InfoTile(
                      icon: Icons.schedule_rounded,
                      label: 'Total',
                      value: TrackingControlsSheet.formatDuration(total),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            const Text('Peta jejak aktual', style: AppTypography.headline),
            const SizedBox(height: 8),
            _SessionTrackMapCard(
              mbtilesPath: assets?.mbtilesPath,
              trackPoints: trackPoints,
              waypoints: waypoints,
            ),
            const SizedBox(height: 20),
            const Text('Profil elevasi', style: AppTypography.headline),
            const SizedBox(height: 8),
            _ElevationSection(
              loading: loading,
              profile: profile,
              fromSrtm: fromSrtm,
              gnssAltitudes: gnssAltitudes,
            ),
            const SizedBox(height: 8),
            Text(
              '${trackPoints.length} titik jejak · '
              '${session.fixLogs.length} fix tercatat',
              style: AppTypography.caption,
            ),
            const SizedBox(height: 20),
            Text(
              waypoints.isEmpty
                  ? 'Titik ditandai'
                  : 'Titik ditandai (${waypoints.length})',
              style: AppTypography.headline,
            ),
            const SizedBox(height: 8),
            _WaypointSection(loading: loading, waypoints: waypoints),
          ],
        );
      },
    );
  }
}

class _SessionTrackMapCard extends StatefulWidget {
  final String? mbtilesPath;
  final List<GeoPoint> trackPoints;
  final List<Waypoint> waypoints;

  const _SessionTrackMapCard({
    required this.mbtilesPath,
    required this.trackPoints,
    required this.waypoints,
  });

  @override
  State<_SessionTrackMapCard> createState() => _SessionTrackMapCardState();
}

class _SessionTrackMapCardState extends State<_SessionTrackMapCard> {
  final MapController _mapController = MapController();
  OfflineMapPackage? _mapPackage;

  @override
  void initState() {
    super.initState();
    _mapPackage = OfflineMapPackage.open(widget.mbtilesPath);
  }

  @override
  void didUpdateWidget(covariant _SessionTrackMapCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mbtilesPath != widget.mbtilesPath) {
      _mapPackage?.dispose();
      _mapPackage = OfflineMapPackage.open(widget.mbtilesPath);
    }
  }

  @override
  void dispose() {
    _mapPackage?.dispose();
    _mapController.dispose();
    super.dispose();
  }

  List<LatLng> get _trackLatLngs => [
    for (final p in widget.trackPoints) LatLng(p.lat, p.lon),
  ];

  List<LatLng> get _allCoords => [
    ..._trackLatLngs,
    for (final w in widget.waypoints) LatLng(w.lat, w.lon),
  ];

  bool _hasSpan(List<LatLng> coords) {
    if (coords.length < 2) return false;
    final first = coords.first;
    return coords.any(
      (c) =>
          (c.latitude - first.latitude).abs() > 1e-6 ||
          (c.longitude - first.longitude).abs() > 1e-6,
    );
  }

  void _recenter() {
    final coords = _allCoords;
    if (coords.isEmpty) return;
    if (_hasSpan(coords)) {
      _mapController.fitCamera(
        CameraFit.coordinates(
          coordinates: coords,
          padding: const EdgeInsets.all(28),
          maxZoom: 16,
        ),
      );
    } else {
      _mapController.move(coords.first, 15);
    }
  }

  @override
  Widget build(BuildContext context) {
    final track = _trackLatLngs;
    final all = _allCoords;
    if (all.isEmpty) {
      return const SurfaceCard(
        child: Text(
          'Belum cukup titik jejak untuk menampilkan peta.',
          style: AppTypography.caption,
        ),
      );
    }

    final hasSpan = _hasSpan(all);
    return SurfaceCard(
      padding: EdgeInsets.zero,
      child: SizedBox(
        height: 220,
        child: Stack(
          children: [
            FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: hasSpan ? const LatLng(0, 0) : all.first,
                initialZoom: hasSpan ? 14 : 15,
                initialCameraFit: hasSpan
                    ? CameraFit.coordinates(
                        coordinates: all,
                        padding: const EdgeInsets.all(28),
                        maxZoom: 16,
                      )
                    : null,
                minZoom: 12,
                maxZoom: 16,
                backgroundColor: AppColors.bg,
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                ),
              ),
              children: [
                if (_mapPackage != null)
                  TileLayer(
                    tileProvider: _mapPackage!.provider,
                    minNativeZoom: 12,
                    maxNativeZoom: 16,
                  ),
                if (track.length >= 2)
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: track,
                        strokeWidth: 7,
                        color: Colors.white,
                      ),
                      Polyline(
                        points: track,
                        strokeWidth: 4,
                        color: AppColors.track,
                      ),
                    ],
                  ),
                MarkerLayer(
                  markers: [
                    if (track.isNotEmpty)
                      _pointMarker(
                        point: track.first,
                        color: AppColors.route,
                        tooltip: 'Titik mulai',
                      ),
                    if (track.length >= 2)
                      _pointMarker(
                        point: track.last,
                        color: AppColors.track,
                        tooltip: 'Titik selesai',
                      ),
                    for (final wp in widget.waypoints)
                      Marker(
                        point: LatLng(wp.lat, wp.lon),
                        width: 32,
                        height: 32,
                        alignment: Alignment.center,
                        child: Tooltip(
                          message: wp.name,
                          child: Container(
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: AppColors.accent,
                                width: 2,
                              ),
                              boxShadow: AppShadows.card,
                            ),
                            child: const Icon(
                              Icons.bookmark_rounded,
                              size: 16,
                              color: AppColors.accent,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
            if (_mapPackage == null)
              Positioned(
                left: 12,
                top: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: AppShadows.card,
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.map_outlined, size: 14, color: AppColors.ink2),
                      SizedBox(width: 6),
                      Text(
                        'Peta offline belum diunduh',
                        style: AppTypography.caption,
                      ),
                    ],
                  ),
                ),
              ),
            if (_mapPackage != null)
              Positioned(
                left: 12,
                bottom: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surface.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    '© OpenStreetMap contributors',
                    style: TextStyle(color: AppColors.ink2, fontSize: 10),
                  ),
                ),
              ),
            Positioned(
              right: 12,
              bottom: 12,
              child: RoundIconButton(
                icon: Icons.fit_screen_rounded,
                tooltip: 'Pusatkan jejak',
                onPressed: _recenter,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Marker _pointMarker({
    required LatLng point,
    required Color color,
    required String tooltip,
  }) {
    return Marker(
      point: point,
      width: 18,
      height: 18,
      alignment: Alignment.center,
      child: Tooltip(
        message: tooltip,
        child: Container(
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3),
            boxShadow: AppShadows.card,
          ),
        ),
      ),
    );
  }
}

class _ElevationSection extends StatelessWidget {
  final bool loading;
  final ElevationProfile? profile;
  final bool fromSrtm;
  final List<double> gnssAltitudes;

  const _ElevationSection({
    required this.loading,
    required this.profile,
    required this.fromSrtm,
    required this.gnssAltitudes,
  });

  @override
  Widget build(BuildContext context) {
    if (loading && profile == null && gnssAltitudes.length < 2) {
      return const SurfaceCard(
        child: Text('Memuat profil elevasi…', style: AppTypography.caption),
      );
    }

    if (profile != null) {
      final p = profile!;
      final sourceText = fromSrtm
          ? (p.dataComplete
                ? 'Sumber: SRTM 1″'
                : 'Sumber: SRTM 1″ · Sebagian jejak di luar cakupan tile')
          : 'Sumber: elevasi GNSS (paket SRTM belum diunduh)';
      return SurfaceCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ElevationChart(profile: p, height: 140),
            const SizedBox(height: 8),
            Text(
              '$sourceText · '
              '${p.minimumElevationMeters.round()}–'
              '${p.maximumElevationMeters.round()} mdpl',
              style: AppTypography.caption,
            ),
          ],
        ),
      );
    }

    if (gnssAltitudes.length >= 2) {
      return SurfaceCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 120,
              child: CustomPaint(
                size: Size.infinite,
                painter: ElevationPainter(gnssAltitudes),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Sumber: elevasi GNSS (jejak terlalu singkat untuk profil SRTM)',
              style: AppTypography.caption,
            ),
          ],
        ),
      );
    }

    return const SurfaceCard(
      child: Text('Belum cukup data ketinggian.', style: AppTypography.caption),
    );
  }
}

class _WaypointSection extends StatelessWidget {
  final bool loading;
  final List<Waypoint> waypoints;

  const _WaypointSection({required this.loading, required this.waypoints});

  @override
  Widget build(BuildContext context) {
    if (loading && waypoints.isEmpty) {
      return const SurfaceCard(
        child: Text('Memuat titik ditandai…', style: AppTypography.caption),
      );
    }
    if (waypoints.isEmpty) {
      return const SurfaceCard(
        child: Text(
          'Belum ada titik yang ditandai pada pendakian ini.',
          style: AppTypography.caption,
        ),
      );
    }

    return SurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        children: [
          for (var i = 0; i < waypoints.length; i++) ...[
            if (i > 0)
              const Divider(height: 1, thickness: 1, color: AppColors.divider),
            _WaypointRow(waypoint: waypoints[i]),
          ],
        ],
      ),
    );
  }
}

class _WaypointRow extends StatelessWidget {
  final Waypoint waypoint;

  const _WaypointRow({required this.waypoint});

  @override
  Widget build(BuildContext context) {
    final t = waypoint.time;
    final clock =
        '${t.hour.toString().padLeft(2, '0')}.${t.minute.toString().padLeft(2, '0')}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              color: AppColors.tonal,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.bookmark_rounded,
              size: 20,
              color: AppColors.primaryText,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(waypoint.name, style: AppTypography.label),
                Text(
                  '${waypoint.lat.toStringAsFixed(5)}, '
                  '${waypoint.lon.toStringAsFixed(5)} · '
                  '${waypoint.altitude.round()} mdpl',
                  style: AppTypography.caption,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(clock, style: AppTypography.caption),
        ],
      ),
    );
  }
}

class _BigTile extends StatelessWidget {
  final String value;
  final String label;

  const _BigTile({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.tonal,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: AppTypography.tabular(
              AppTypography.title.copyWith(color: AppColors.primaryText),
            ),
          ),
          Text(label, style: AppTypography.caption),
        ],
      ),
    );
  }
}

/// Garis ketinggian sederhana untuk jejak sangat pendek (< 30 m).
class ElevationPainter extends CustomPainter {
  final List<double> altitudes;

  ElevationPainter(this.altitudes);

  @override
  void paint(Canvas canvas, Size size) {
    final low = altitudes.reduce((a, b) => a < b ? a : b);
    final high = altitudes.reduce((a, b) => a > b ? a : b);
    final range = (high - low) < 1 ? 1.0 : high - low;
    final path = Path();
    for (var i = 0; i < altitudes.length; i++) {
      final x = size.width * i / (altitudes.length - 1);
      final y = size.height * (1 - (altitudes[i] - low) / range);
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = AppColors.route
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
  }

  @override
  bool shouldRepaint(ElevationPainter old) => old.altitudes != altitudes;
}
