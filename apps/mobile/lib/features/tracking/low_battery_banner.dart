// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// Banner pengingat hemat baterai non-intrusif saat daya <= 15% (US-04).
class LowBatteryBanner extends StatelessWidget {
  final int levelPercent;
  final VoidCallback? onDismiss;

  const LowBatteryBanner({
    super.key,
    required this.levelPercent,
    this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
        decoration: BoxDecoration(
          color: AppColors.warnBg,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            ExcludeSemantics(
              child: Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: AppColors.accent,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.battery_alert_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Baterai tersisa $levelPercent%',
                    style: AppTypography.label.copyWith(
                      color: AppColors.accentText,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Hemat daya agar perekaman jalur tetap berjalan.',
                    style: AppTypography.caption.copyWith(
                      color: AppColors.ink,
                    ),
                  ),
                ],
              ),
            ),
            if (onDismiss != null) ...[
              const SizedBox(width: 4),
              IconButton(
                onPressed: onDismiss,
                tooltip: 'Tutup pengingat',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                icon: const Icon(
                  Icons.close_rounded,
                  color: AppColors.accentText,
                  size: 20,
                ),
              ),
            ] else
              const SizedBox(width: 8),
          ],
        ),
      ),
    );
  }
}
