// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:geo_core/geo_core.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/hike_widgets.dart';
import '../route/export_screen.dart';
import '../tracking/tracking_controls_sheet.dart';
import '../tracking/tracking_models.dart';

/// Layar 10 Ringkasan: dua tile besar, tiga statistik, profil elevasi,
/// ekspor CSV dan GPX (US-10).
class SummaryScreen extends StatelessWidget {
  final TrackingSessionSnapshot session;
  final Future<bool> Function(String fileName, String text) save;

  const SummaryScreen({
    super.key,
    required this.session,
    this.save = saveTextFile,
  });

  Future<void> _export(BuildContext context, bool csv) async {
    final name = session.routeName ?? 'Pendakian';
    final ok = csv
        ? await save('hikenav-${session.id}.csv', fixLogToCsv(session.fixLogs))
        : await save(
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
    final end = session.endedAt ?? DateTime.now();
    final moving = session.movingDurationAt(end);
    final total = session.totalDurationAt(end);
    final altitudes = [
      for (final row in session.fixLogs)
        if (row.passed) row.fix.altitude,
    ];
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
          '${session.routeName ?? 'Tanpa nama jalur'} · ${_date(session.startedAt)}',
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
                  value: '${session.totalAscentMeters.round()} m',
                ),
              ),
              Expanded(
                child: InfoTile(
                  icon: Icons.trending_down_rounded,
                  label: 'Turun',
                  value: '${session.totalDescentMeters.round()} m',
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
        const SizedBox(height: 16),
        const Text('Profil elevasi', style: AppTypography.headline),
        const SizedBox(height: 8),
        SurfaceCard(
          child: altitudes.length < 2
              ? const Text(
                  'Belum cukup data ketinggian.',
                  style: AppTypography.caption,
                )
              : SizedBox(
                  height: 120,
                  child: CustomPaint(
                    size: Size.infinite,
                    painter: ElevationPainter(altitudes),
                  ),
                ),
        ),
        const SizedBox(height: 8),
        Text(
          '${session.trackPoints.length} titik jejak · '
          '${session.fixLogs.length} fix tercatat',
          style: AppTypography.caption,
        ),
      ],
    );
  }
}

String _date(DateTime t) =>
    '${t.day.toString().padLeft(2, '0')}/${t.month.toString().padLeft(2, '0')}/${t.year}';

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

/// Garis ketinggian sederhana dari fix yang lolos gating.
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
