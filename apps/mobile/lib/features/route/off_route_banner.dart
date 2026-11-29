// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/notifications/device_alert_service.dart';
import '../../core/theme/app_theme.dart';

/// Banner melayang di atas peta (Figma Screens v2, layar 08; docs/design.md).
class OffRouteBanner extends StatelessWidget {
  final IconData icon;
  final String title;
  final String sentence;

  const OffRouteBanner({
    super.key,
    required this.icon,
    required this.title,
    required this.sentence,
  });

  /// "Anda keluar jalur / 42 m dari jalur. Ikuti panah kompas."
  factory OffRouteBanner.offRoute(double meters) {
    return OffRouteBanner(
      key: const ValueKey('off-route'),
      icon: Icons.warning_amber_rounded,
      title: 'Anda keluar jalur',
      sentence: offRouteSentence(meters),
    );
  }

  /// Saat sinyal lemah, peringatan keluar jalur ditunda (PRD L3).
  factory OffRouteBanner.weakSignal() {
    return const OffRouteBanner(
      key: ValueKey('weak-signal'),
      icon: Icons.gps_not_fixed_rounded,
      title: 'Sinyal GPS lemah',
      sentence: 'Peringatan keluar jalur ditunda sampai sinyal membaik.',
    );
  }

  @override
  Widget build(BuildContext context) {
    // liveRegion: pembaca layar membacakan banner begitu muncul.
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.warnBg,
          borderRadius: BorderRadius.circular(20),
          boxShadow: AppShadows.float,
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: const BoxDecoration(
                color: AppColors.accent,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: Colors.white, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTypography.headline.copyWith(
                      color: AppColors.accentText,
                    ),
                  ),
                  Text(sentence, style: AppTypography.body),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pil oranye lebar penuh di bawah layar (Figma layar 08).
class UnderstoodPill extends StatelessWidget {
  final VoidCallback onPressed;

  const UnderstoodPill({super.key, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.accent,
          foregroundColor: Colors.white,
          shape: const StadiumBorder(),
          textStyle: AppTypography.label,
        ),
        child: const Text('Mengerti'),
      ),
    );
  }
}
