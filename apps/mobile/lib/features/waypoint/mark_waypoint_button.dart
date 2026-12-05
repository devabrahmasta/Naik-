// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geo_core/geo_core.dart';

import '../../core/theme/app_theme.dart';
import 'waypoint_sheet.dart';
import 'waypoint_store.dart';

/// Pil hijau "Tandai titik" (Figma layar 07).
class MarkWaypointButton extends StatelessWidget {
  final FixGating gating; // gating milik layar peta
  final WaypointStore? store; // null = daftar milik aplikasi

  const MarkWaypointButton({super.key, required this.gating, this.store});

  void _mark(BuildContext context) {
    final list = store ?? waypointStore;
    final wp = markWaypoint(gating, list.nextName());
    if (wp == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Belum ada posisi GPS yang akurat.')),
      );
      return;
    }
    list.add(wp);
    HapticFeedback.mediumImpact(); // getar singkat (design.md bagian 9)
    showWaypointSheet(context, list, list.waypoints.value.length - 1);
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: FilledButton.icon(
        onPressed: () => _mark(context),
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          shape: const StadiumBorder(),
          textStyle: AppTypography.label,
        ),
        icon: const Icon(Icons.flag_rounded),
        label: const Text('Tandai titik'),
      ),
    );
  }
}
