// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:geo_core/geo_core.dart';

import '../../core/theme/app_theme.dart';

/// Grafik ketinggian terhadap jarak dari awal rute (US-08).
/// Bisa dipakai ulang, misalnya di layar Ringkasan (US-12).
class ElevationChart extends StatelessWidget {
  final ElevationProfile profile;
  final double height;

  const ElevationChart({super.key, required this.profile, this.height = 160});

  @override
  Widget build(BuildContext context) {
    final min = profile.minimumElevationMeters.round();
    final max = profile.maximumElevationMeters.round();
    final km = profile.totalDistanceMeters / 1000;
    return Semantics(
      label: 'Grafik profil elevasi, dari $min sampai $max meter',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$max m', style: AppTypography.caption),
          SizedBox(
            height: height,
            width: double.infinity,
            child: CustomPaint(painter: _ChartPainter(profile)),
          ),
          Row(
            children: [
              Text('$min m · 0 km', style: AppTypography.caption),
              const Spacer(),
              Text(
                '${km.toStringAsFixed(1).replaceAll('.', ',')} km',
                style: AppTypography.caption,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ChartPainter extends CustomPainter {
  final ElevationProfile profile;
  _ChartPainter(this.profile);

  @override
  void paint(Canvas canvas, Size size) {
    final points = profile.points;
    if (points.length < 2) return;
    final low = profile.minimumElevationMeters;
    final range = (profile.maximumElevationMeters - low).clamp(
      1,
      double.infinity,
    );
    final total = profile.totalDistanceMeters <= 0
        ? 1.0
        : profile.totalDistanceMeters;

    Offset at(ElevationProfilePoint p) => Offset(
      size.width * p.distanceFromStartMeters / total,
      size.height * (1 - (p.elevationMeters - low) / range),
    );

    final line = Path()..moveTo(at(points.first).dx, at(points.first).dy);
    for (final p in points.skip(1)) {
      line.lineTo(at(p).dx, at(p).dy);
    }
    // Area di bawah garis diberi warna tipis.
    final area = Path.from(line)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      area,
      Paint()..color = AppColors.route.withValues(alpha: 0.15),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = AppColors.route
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(_ChartPainter old) => old.profile != profile;
}
