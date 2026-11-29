import 'package:flutter/material.dart';
import 'package:geo_core/geo_core.dart';

import '../../core/theme/app_theme.dart';
import '../map/map_screen.dart';
import '../waypoint/mark_waypoint_button.dart';
import '../waypoint/waypoint_list_screen.dart';
import 'gpx_import.dart';

/// Tombol bagian Deva di layar peta: impor GPX, daftar titik, dan
/// pil "Tandai titik". Cukup ditaruh sebagai anak di Stack layar peta.
class MapActions extends StatelessWidget {
  final FixGating gating;
  final Stream<GnssFix> fixes;

  const MapActions({super.key, required this.gating, required this.fixes});

  void _openRoute(BuildContext context, List<GeoPoint> points) {
    // Buka ulang layar peta dengan rute dari GPX.
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => OfflineMapScreen(routePoints: points),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Stack(
      children: [
        Positioned(
          right: 16,
          top: top + 76, // di bawah baris kembali + status GPS
          child: Column(
            children: [
              _RoundButton(
                tooltip: 'Impor rute GPX',
                icon: Icons.upload_file_rounded,
                onPressed: () =>
                    pickGpxFile(context, (p) => _openRoute(context, p)),
              ),
              const SizedBox(height: 12),
              _RoundButton(
                tooltip: 'Titik tersimpan',
                icon: Icons.list_alt_rounded,
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => WaypointListScreen(fixes: fixes),
                  ),
                ),
              ),
            ],
          ),
        ),
        Positioned(
          left: 16,
          right: 76, // sisakan tempat tombol pusatkan posisi
          bottom: 96, // di atas kotak koordinat
          child: MarkWaypointButton(gating: gating),
        ),
      ],
    );
  }
}

/// Tombol ikon bulat putih 48 dp (design.md: Icon button).
class _RoundButton extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  const _RoundButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 48,
      height: 48,
      decoration: const BoxDecoration(
        color: AppColors.surface,
        shape: BoxShape.circle,
        boxShadow: AppShadows.card,
      ),
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(icon, color: AppColors.ink),
      ),
    );
  }
}
