// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../gnss/gnss_status_screen.dart';
import '../onboarding/location_permission_screen.dart';
import '../waypoint/waypoint_list_screen.dart';
import '../waypoint/waypoint_store.dart';

/// Layar 12 Pengaturan dan Tentang (atribusi peta, data tinggi, foto).
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  void _push(BuildContext context, Widget screen) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Pengaturan', style: AppTypography.title),
          const SizedBox(height: 16),
          const _GroupTitle('Umum'),
          _Group(
            children: [
              _Item(
                icon: Icons.location_on_outlined,
                title: 'Izin lokasi',
                onTap: () => _push(context, const LocationPermissionScreen()),
              ),
              _Item(
                icon: Icons.satellite_alt_outlined,
                title: 'Status GNSS dan satelit',
                onTap: () => _push(context, const GnssStatusScreen()),
              ),
              _Item(
                icon: Icons.bookmark_border_rounded,
                title: 'Titik tersimpan',
                onTap: () {
                  waypointStore.load();
                  // Di luar navigasi tidak ada aliran GPS, jadi jarak menunggu posisi.
                  _push(
                    context,
                    const WaypointListScreen(fixes: Stream.empty()),
                  );
                },
              ),
              const _Item(
                icon: Icons.straighten_rounded,
                title: 'Satuan',
                value: 'Metrik',
              ),
            ],
          ),
          const SizedBox(height: 16),
          const _GroupTitle('Tentang'),
          _Group(
            children: [
              const _Item(
                icon: Icons.map_outlined,
                title: 'Peta',
                value: '© OpenStreetMap contributors',
              ),
              const _Item(
                icon: Icons.terrain_outlined,
                title: 'Data tinggi',
                value: 'SRTM 1″ (NASA/USGS)',
              ),
              _Item(
                icon: Icons.photo_outlined,
                title: 'Foto',
                value: 'Wikimedia Commons',
                onTap: () => showDialog<void>(
                  context: context,
                  builder: (c) => AlertDialog(
                    title: const Text('Atribusi foto'),
                    content: const Text(
                      'Foto dari Wikimedia Commons, lisensi CC BY-SA 4.0:\n'
                      '• Win.ther story (Merbabu)\n'
                      '• Eonk e (Sabana Merbabu)\n'
                      '• Satriakresnomukti (Suwanting)\n'
                      '• Hanivpranawa (Merbabu)\n'
                      '• 69farhan_ (Sumbing)\n'
                      '• Apri DAV (Sindoro)',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(c),
                        child: const Text('Tutup'),
                      ),
                    ],
                  ),
                ),
              ),
              const _Item(
                icon: Icons.info_outline_rounded,
                title: 'Versi',
                value: '1.0.0',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _GroupTitle extends StatelessWidget {
  final String text;
  const _GroupTitle(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 4, bottom: 8),
    child: Text(text, style: AppTypography.label),
  );
}

class _Group extends StatelessWidget {
  final List<Widget> children;
  const _Group({required this.children});

  @override
  Widget build(BuildContext context) {
    // Warna di Material (bukan Container) supaya efek ketuk ListTile terlihat.
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        boxShadow: AppShadows.card,
      ),
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: Column(children: children),
      ),
    );
  }
}

class _Item extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? value;
  final VoidCallback? onTap;

  const _Item({
    required this.icon,
    required this.title,
    this.value,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: AppColors.primaryText),
      title: Text(title, style: AppTypography.body),
      trailing: value != null
          ? ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 170),
              child: Text(
                value!,
                textAlign: TextAlign.end,
                style: AppTypography.caption,
                overflow: TextOverflow.ellipsis,
              ),
            )
          : (onTap != null
                ? const Icon(Icons.chevron_right_rounded, color: AppColors.ink2)
                : null),
      onTap: onTap,
    );
  }
}
