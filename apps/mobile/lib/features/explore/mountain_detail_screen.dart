// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/hike_widgets.dart';
import 'catalog.dart';
import 'trail_detail_screen.dart';
import 'trail_row.dart';

/// Layar 03: foto header, badge tinggi, daftar jalur.
class MountainDetailScreen extends StatelessWidget {
  final Mountain mountain;

  const MountainDetailScreen({super.key, required this.mountain});

  @override
  Widget build(BuildContext context) {
    return PhotoHeaderPage(
      photo: mountain.photo,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(mountain.name, style: AppTypography.title),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(
                        Icons.place_outlined,
                        size: 16,
                        color: AppColors.ink2,
                      ),
                      const SizedBox(width: 4),
                      Text(mountain.province, style: AppTypography.caption),
                    ],
                  ),
                ],
              ),
            ),
            NumberBadge(
              number: formatMeters(mountain.heightMeters),
              unit: 'mdpl',
            ),
          ],
        ),
        const SizedBox(height: 20),
        const Text('Pilih jalur', style: AppTypography.headline),
        Text(
          '${mountain.trails.length} jalur tersedia',
          style: AppTypography.caption,
        ),
        const SizedBox(height: 12),
        for (final trail in mountain.trails)
          TrailRow(
            trail: trail,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => TrailDetailScreen(trail: trail),
              ),
            ),
          ),
      ],
    );
  }
}
