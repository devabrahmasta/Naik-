import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:hikenav_mobile/core/platform/gnss_channel.dart';
import 'package:hikenav_mobile/core/theme/app_theme.dart';

/// Utilitas perhitungan sudut dan arah mata angin kompas (US-11).
class CompassMath {
  const CompassMath._();

  static const List<String> _shortLabels = [
    'U',
    'TL',
    'T',
    'TG',
    'S',
    'BD',
    'B',
    'BL',
  ];

  static const List<String> _fullLabels = [
    'Utara',
    'Timur Laut',
    'Timur',
    'Tenggara',
    'Selatan',
    'Barat Daya',
    'Barat',
    'Barat Laut',
  ];

  /// Menormalkan sudut ke rentang [0, 360).
  static double normalizeDegrees(double degrees) {
    final normalized = degrees % 360.0;
    return normalized < 0 ? normalized + 360.0 : normalized;
  }

  /// Indeks 8 mata angin (0 = Utara .. 7 = Barat Laut).
  static int sectorIndex(double degrees) {
    final normalized = normalizeDegrees(degrees);
    return ((normalized + 22.5) ~/ 45.0) % 8;
  }

  /// Singkatan mata angin Indonesia (`U`, `TL`, `T`, `TG`, `S`, `BD`, `B`, `BL`).
  static String cardinalShort(double degrees) =>
      _shortLabels[sectorIndex(degrees)];

  /// Nama lengkap mata angin Indonesia.
  static String cardinalFull(double degrees) =>
      _fullLabels[sectorIndex(degrees)];

  /// Format ringkas sudut + mata angin, misal `45° TL`.
  static String formatBearing(double degrees) {
    final rounded = normalizeDegrees(degrees).round() % 360;
    return '$rounded° ${cardinalShort(degrees)}';
  }

  /// Sudut relatif target terhadap arah hadap ponsel saat ini dalam [0, 360).
  static double relativeAngleDegrees({
    required double targetBearingDegrees,
    required double headingDegrees,
  }) {
    return normalizeDegrees(targetBearingDegrees - headingDegrees);
  }
}

/// Kartu kompas offline untuk sheet navigasi (US-11).
///
/// - Menampilkan arah hadap ponsel (derajat + mata angin U, T, S, B).
/// - Saat keluar jalur (`isOffRoute` + `targetBearingDegrees`), menampilkan panah oranye
///   menunjuk titik terdekat pada rute beserta jaraknya.
/// - Pada perangkat tanpa magnetometer, dial kompas disembunyikan dan teks bearing tetap tampil.
/// - Saat akurasi sensor rendah/tidak andal, menampilkan petunjuk kalibrasi angka 8.
class CompassCard extends StatelessWidget {
  final CompassReading? reading;
  final double? targetBearingDegrees;
  final double? targetDistanceMeters;
  final bool isOffRoute;
  final double dialSize;

  const CompassCard({
    super.key,
    required this.reading,
    this.targetBearingDegrees,
    this.targetDistanceMeters,
    this.isOffRoute = false,
    this.dialSize = 156,
  });

  @override
  Widget build(BuildContext context) {
    final current = reading;
    final hasMagnetometer = current?.hasMagnetometer ?? true;
    final needsCalibration = current?.needsCalibration ?? false;
    final heading = current?.azimuthDegrees;
    final showOffRouteGuide = isOffRoute && targetBearingDegrees != null;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: AppShadows.card,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.explore_outlined,
                color: AppColors.primaryText,
                size: 20,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('Kompas', style: AppTypography.headline),
              ),
              if (hasMagnetometer && heading != null)
                Text(
                  CompassMath.formatBearing(heading),
                  style: AppTypography.tabular(
                    AppTypography.label.copyWith(color: AppColors.primaryText),
                  ),
                ),
            ],
          ),
          if (needsCalibration) ...[
            const SizedBox(height: 10),
            _CalibrationBanner(),
          ],
          const SizedBox(height: 12),
          if (!hasMagnetometer)
            _NoMagnetometerFallback(
              targetBearingDegrees: targetBearingDegrees,
              targetDistanceMeters: targetDistanceMeters,
              isOffRoute: isOffRoute,
            )
          else
            _DialSection(
              headingDegrees: heading,
              targetBearingDegrees: showOffRouteGuide
                  ? targetBearingDegrees
                  : null,
              targetDistanceMeters: targetDistanceMeters,
              dialSize: dialSize,
            ),
        ],
      ),
    );
  }
}

class _CalibrationBanner extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.warnBg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.sync_problem_rounded,
            color: AppColors.accentText,
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Akurasi kompas rendah. Gerakkan ponsel membentuk angka 8 untuk kalibrasi.',
              style: AppTypography.caption.copyWith(
                color: AppColors.accentText,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NoMagnetometerFallback extends StatelessWidget {
  final double? targetBearingDegrees;
  final double? targetDistanceMeters;
  final bool isOffRoute;

  const _NoMagnetometerFallback({
    required this.targetBearingDegrees,
    required this.targetDistanceMeters,
    required this.isOffRoute,
  });

  @override
  Widget build(BuildContext context) {
    final bearing = targetBearingDegrees;
    final distance = targetDistanceMeters;
    final bearingText = bearing != null
        ? CompassMath.formatBearing(bearing)
        : 'Belum tersedia';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isOffRoute ? AppColors.warnBg : AppColors.bg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isOffRoute ? 'Arah kembali ke jalur' : 'Arah ke jalur (bearing)',
            style: AppTypography.caption.copyWith(
              color: isOffRoute ? AppColors.accentText : AppColors.ink2,
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                bearingText,
                style: AppTypography.tabular(
                  AppTypography.title.copyWith(
                    color: isOffRoute ? AppColors.accentText : AppColors.ink,
                  ),
                ),
              ),
              if (distance != null)
                Text(
                  '(${distance.round()} m)',
                  style: AppTypography.tabular(AppTypography.label),
                ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Sensor magnetometer tidak tersedia di perangkat ini.',
            style: AppTypography.caption,
          ),
        ],
      ),
    );
  }
}

class _DialSection extends StatelessWidget {
  final double? headingDegrees;
  final double? targetBearingDegrees;
  final double? targetDistanceMeters;
  final double dialSize;

  const _DialSection({
    required this.headingDegrees,
    required this.targetBearingDegrees,
    required this.targetDistanceMeters,
    required this.dialSize,
  });

  @override
  Widget build(BuildContext context) {
    final heading = headingDegrees;
    final textScaler = MediaQuery.textScalerOf(context);
    final scaleFactor = textScaler.scale(1.0).clamp(1.0, 2.0);
    final effectiveDialSize = dialSize * (0.75 + 0.25 * scaleFactor);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Center(
          child: SizedBox(
            width: effectiveDialSize,
            height: effectiveDialSize,
            child: Semantics(
              label: heading != null
                  ? 'Kompas menghadap ${CompassMath.formatBearing(heading)}'
                  : 'Menunggu bacaan kompas',
              child: CustomPaint(
                key: const ValueKey('compass_dial'),
                painter: _CompassDialPainter(
                  headingDegrees: heading ?? 0.0,
                  targetBearingDegrees: targetBearingDegrees,
                  hasHeading: heading != null,
                  textScaler: textScaler,
                ),
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.all(effectiveDialSize * 0.22),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            heading != null
                                ? '${CompassMath.normalizeDegrees(heading).round() % 360}°'
                                : '--°',
                            style: AppTypography.tabular(AppTypography.title),
                          ),
                          Text(
                            heading != null
                                ? CompassMath.cardinalFull(heading)
                                : 'Memuat',
                            style: AppTypography.caption,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (targetBearingDegrees != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.warnBg,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.navigation_rounded,
                  color: AppColors.accentText,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    targetDistanceMeters != null
                        ? 'Arah ke jalur: ${CompassMath.formatBearing(targetBearingDegrees!)} (${targetDistanceMeters!.round()} m)'
                        : 'Arah ke jalur: ${CompassMath.formatBearing(targetBearingDegrees!)}',
                    style: AppTypography.tabular(
                      AppTypography.label.copyWith(color: AppColors.accentText),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _CompassDialPainter extends CustomPainter {
  final double headingDegrees;
  final double? targetBearingDegrees;
  final bool hasHeading;
  final TextScaler textScaler;

  const _CompassDialPainter({
    required this.headingDegrees,
    required this.targetBearingDegrees,
    required this.hasHeading,
    required this.textScaler,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - 8;
    if (radius <= 24) return;

    final bgPaint = Paint()
      ..color = AppColors.bg
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, radius, bgPaint);

    final borderPaint = Paint()
      ..color = AppColors.divider
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawCircle(center, radius, borderPaint);

    // Garis acuan tetap di puncak dial (arah hadap ponsel)
    final lubberPaint = Paint()
      ..color = AppColors.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(center.dx, center.dy - radius - 5),
      Offset(center.dx, center.dy - radius + 7),
      lubberPaint,
    );

    final rotationRad = -CompassMath.normalizeDegrees(headingDegrees) *
        math.pi /
        180.0;

    // Tanda tick tiap 10° (lebih panjang tiap 30° & 90°)
    for (var deg = 0; deg < 360; deg += 10) {
      final isCardinal = deg % 90 == 0;
      final isMajor = deg % 30 == 0;
      final angle = deg * math.pi / 180.0 + rotationRad - math.pi / 2;
      final tickLen = isCardinal ? 10.0 : (isMajor ? 7.0 : 4.0);

      final outer = Offset(
        center.dx + math.cos(angle) * radius,
        center.dy + math.sin(angle) * radius,
      );
      final inner = Offset(
        center.dx + math.cos(angle) * (radius - tickLen),
        center.dy + math.sin(angle) * (radius - tickLen),
      );

      final tickPaint = Paint()
        ..color = isCardinal
            ? (deg == 0 ? AppColors.primary : AppColors.ink)
            : AppColors.ink2.withValues(alpha: isMajor ? 0.85 : 0.45)
        ..strokeWidth = isCardinal ? 2.2 : (isMajor ? 1.5 : 1.0)
        ..strokeCap = StrokeCap.round;

      canvas.drawLine(outer, inner, tickPaint);
    }

    // Huruf mata angin U, T, S, B ikut berputar sesuai arah utara
    const cardinals = [
      (0.0, 'U', true),
      (90.0, 'T', false),
      (180.0, 'S', false),
      (270.0, 'B', false),
    ];
    for (final (deg, label, isNorth) in cardinals) {
      final angle = deg * math.pi / 180.0 + rotationRad - math.pi / 2;
      final labelPos = Offset(
        center.dx + math.cos(angle) * (radius - 20),
        center.dy + math.sin(angle) * (radius - 20),
      );
      _drawText(
        canvas,
        label,
        labelPos,
        AppTypography.label.copyWith(
          color: isNorth ? AppColors.primaryText : AppColors.ink2,
          fontSize: 12,
        ),
      );
    }

    // Panah oranye ke titik terdekat rute saat kondisi keluar jalur (US-11 + US-06)
    if (hasHeading && targetBearingDegrees != null) {
      final relativeAngle = CompassMath.relativeAngleDegrees(
        targetBearingDegrees: targetBearingDegrees!,
        headingDegrees: headingDegrees,
      );
      final rad = relativeAngle * math.pi / 180.0 - math.pi / 2;
      final tip = Offset(
        center.dx + math.cos(rad) * (radius - 28),
        center.dy + math.sin(rad) * (radius - 28),
      );
      final leftWing = Offset(
        center.dx + math.cos(rad - 0.32) * (radius - 42),
        center.dy + math.sin(rad - 0.32) * (radius - 42),
      );
      final rightWing = Offset(
        center.dx + math.cos(rad + 0.32) * (radius - 42),
        center.dy + math.sin(rad + 0.32) * (radius - 42),
      );

      final arrowPath = Path()
        ..moveTo(tip.dx, tip.dy)
        ..lineTo(leftWing.dx, leftWing.dy)
        ..lineTo(rightWing.dx, rightWing.dy)
        ..close();

      final arrowPaint = Paint()
        ..color = AppColors.accent
        ..style = PaintingStyle.fill;
      canvas.drawPath(arrowPath, arrowPaint);
    }
  }

  void _drawText(Canvas canvas, String text, Offset center, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
    )..layout();
    painter.paint(
      canvas,
      Offset(center.dx - painter.width / 2, center.dy - painter.height / 2),
    );
  }

  @override
  bool shouldRepaint(covariant _CompassDialPainter oldDelegate) {
    return oldDelegate.headingDegrees != headingDegrees ||
        oldDelegate.targetBearingDegrees != targetBearingDegrees ||
        oldDelegate.hasHeading != hasHeading;
  }
}
