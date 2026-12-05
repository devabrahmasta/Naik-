// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/hike_widgets.dart';
import 'catalog.dart';

/// Kartu putih radius 20: foto 72 dp, nama, jarak/waktu/tanjakan, chip kesulitan.
class TrailRow extends StatelessWidget {
  final Trail trail;
  final VoidCallback onTap;
  final Widget? trailing;

  const TrailRow({
    super.key,
    required this.trail,
    required this.onTap,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                PhotoBox(photo: trail.photo, width: 72, height: 72, radius: 14),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(trail.name, style: AppTypography.headline),
                      const SizedBox(height: 2),
                      Text(
                        '${formatKm(trail.distanceKm)} km · ${trail.duration} · '
                        '+${formatMeters(trail.ascentMeters)} m',
                        style: AppTypography.caption,
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.tonal,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          trail.difficulty,
                          style: AppTypography.caption.copyWith(
                            color: AppColors.primaryText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                trailing ??
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: AppColors.ink2,
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
