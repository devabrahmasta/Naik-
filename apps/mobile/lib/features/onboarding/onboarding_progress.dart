// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// Bar progres di atas layar izin: "Langkah 1 dari 2".
class OnboardingProgress extends StatelessWidget {
  final int step; // mulai dari 1
  final int total;

  const OnboardingProgress({super.key, required this.step, this.total = 2});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: step / total,
            minHeight: 6,
            backgroundColor: AppColors.tonal,
            color: AppColors.primary,
          ),
        ),
        const SizedBox(height: 8),
        Text('Langkah $step dari $total', style: AppTypography.caption),
      ],
    );
  }
}
