// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../route/catalog.dart';

/// Pilihan jalur turun yang dipakai di Persiapan dan di Layar Navigasi.
/// [descentTrail] == null berarti Pulang-Pergi (jalur yang sama dengan jalur naik).
Future<({bool confirmed, Trail? descentTrail})> showDescentTrailPicker(
  BuildContext context, {
  required Trail ascentTrail,
  required Trail? selectedDescent,
  required List<Trail> mountainTrails,
}) async {
  final others = [
    for (final t in mountainTrails)
      if (t.id != ascentTrail.id) t,
  ];
  var picked = false;
  Trail? result = selectedDescent;

  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.bg,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: AppColors.divider,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const Text('Pilih jalur turun', style: AppTypography.title),
            const SizedBox(height: 4),
            Text(
              'Naik lewat ${ascentTrail.name}. Anda bisa turun lewat jalur yang sama atau berbeda.',
              style: AppTypography.caption,
            ),
            const SizedBox(height: 16),
            _DescentOptionTile(
              title: 'Sama dengan jalur naik (Pulang-Pergi)',
              subtitle:
                  '${ascentTrail.name} · ${formatKm(ascentTrail.distanceKm)} km',
              selected: selectedDescent == null,
              onTap: () {
                picked = true;
                result = null;
                Navigator.of(ctx).pop();
              },
            ),
            for (final t in others) ...[
              const SizedBox(height: 8),
              _DescentOptionTile(
                title: t.name,
                subtitle:
                    '${formatKm(t.distanceKm)} km · ${t.pointCount} titik',
                selected: selectedDescent?.id == t.id,
                onTap: () {
                  picked = true;
                  result = t;
                  Navigator.of(ctx).pop();
                },
              ),
            ],
            if (others.isEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'Belum ada GPX jalur lain untuk ${ascentTrail.mountainName}. Impor GPX lain di halaman gunung bila ingin lintas jalur.',
                style: AppTypography.caption,
              ),
            ],
          ],
        ),
      ),
    ),
  );

  return (confirmed: picked, descentTrail: result);
}

class _DescentOptionTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  const _DescentOptionTile({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.tonal : AppColors.surface,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        onTap: onTap,
        leading: Icon(
          selected ? Icons.check_circle_rounded : Icons.route_rounded,
          color: selected ? AppColors.primary : AppColors.ink2,
        ),
        title: Text(title, style: AppTypography.label),
        subtitle: Text(subtitle, style: AppTypography.caption),
      ),
    );
  }
}
