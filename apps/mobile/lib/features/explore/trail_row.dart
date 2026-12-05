// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/hike_widgets.dart';
import '../route/catalog.dart';
import 'home_screen.dart';

/// Kartu putih radius 20: ikon, nama jalur, ringkasan angka GPX, tanggal impor.
/// Tanggal impor membantu memilih versi GPX yang lebih baru (PRD US-05).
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
                const PhotoBox(photo: '', width: 72, height: 72, radius: 14),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(trail.name, style: AppTypography.headline),
                      const SizedBox(height: 2),
                      Text(trailSummary(trail), style: AppTypography.caption),
                      const SizedBox(height: 2),
                      Text(
                        'Diimpor ${formatDate(trail.importedAt)}',
                        style: AppTypography.caption,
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
