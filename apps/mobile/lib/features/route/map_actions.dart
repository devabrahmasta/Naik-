// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:geo_core/geo_core.dart';

import '../../core/database/sqlite_app_database.dart';
import '../../core/theme/app_theme.dart';
import '../navigation/navigation_screen.dart';
import '../waypoint/mark_waypoint_button.dart';
import '../waypoint/waypoint_list_screen.dart';
import '../waypoint/waypoint_store.dart';
import 'export_screen.dart';
import 'fix_log_recorder.dart';
import 'gpx_import.dart';

/// Tombol bagian Deva di layar peta: impor GPX, daftar titik, log & ekspor,
/// dan pil "Tandai titik". Selama tampil, setiap fix dicatat ke SQLite (US-10).
class MapActions extends StatefulWidget {
  final FixGating gating;
  final Stream<GnssFix> fixes;
  final bool recordLog; // false hanya di tes

  const MapActions({
    super.key,
    required this.gating,
    required this.fixes,
    this.recordLog = true,
  });

  @override
  State<MapActions> createState() => _MapActionsState();
}

class _MapActionsState extends State<MapActions> {
  final FixLogRecorder _recorder = FixLogRecorder(appDatabase);

  @override
  void initState() {
    super.initState();
    if (widget.recordLog) {
      _recorder.start(widget.fixes);
      waypointStore.load();
    }
  }

  @override
  void dispose() {
    _recorder.stop();
    super.dispose();
  }

  void _openRoute(BuildContext context, List<GeoPoint> points) {
    // Buka ulang layar navigasi dengan rute dari GPX. Rekaman yang sedang
    // berjalan ditawarkan untuk dilanjutkan oleh sheet rekaman.
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) =>
            NavigationScreen(routeName: 'Rute GPX', routePoints: points),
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
                    builder: (_) => WaypointListScreen(fixes: widget.fixes),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _RoundButton(
                tooltip: 'Log & ekspor',
                icon: Icons.save_alt_rounded,
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const ExportScreen()),
                ),
              ),
            ],
          ),
        ),
        Positioned(
          left: 16,
          right: 76, // sisakan tempat tombol pusatkan posisi
          bottom: 96, // di atas kotak koordinat
          child: MarkWaypointButton(gating: widget.gating),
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
