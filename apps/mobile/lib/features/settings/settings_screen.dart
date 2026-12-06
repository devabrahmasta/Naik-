// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/simulation/simulation.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/confirm_sheet.dart';
import '../explore/explore_screen.dart';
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
                icon: Icons.download_outlined,
                title: 'Paket offline',
                onTap: () => _push(context, const DownloadsScreen()),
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
          const _GroupTitle('Pengujian'),
          _Group(
            children: [
              ValueListenableBuilder<bool>(
                valueListenable: simulationMode,
                builder: (context, on, _) => Column(
                  children: [
                    SwitchListTile(
                      secondary: const Icon(
                        Icons.route_outlined,
                        color: AppColors.primaryText,
                      ),
                      title: const Text(
                        'Mode simulasi',
                        style: AppTypography.body,
                      ),
                      subtitle: const Text(
                        'GPS buatan digerakkan dengan joystick di layar navigasi, untuk mencoba navigasi di rumah.',
                        style: AppTypography.caption,
                      ),
                      value: on,
                      onChanged: (v) => simulationMode.value = v,
                    ),
                    if (on)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                        child: ValueListenableBuilder<double>(
                          valueListenable: simulationSpeedMps,
                          builder: (context, speed, _) {
                            final clamped = speed.clamp(1.0, 30.0);
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Text(
                                      'Kecepatan simulasi',
                                      style: AppTypography.label,
                                    ),
                                    Text(
                                      '${clamped.round()} m/s',
                                      style: AppTypography.label.copyWith(
                                        color: AppColors.primaryText,
                                      ),
                                    ),
                                  ],
                                ),
                                Slider(
                                  value: clamped,
                                  min: 1,
                                  max: 30,
                                  divisions: 29,
                                  activeColor: AppColors.primary,
                                  onChanged: (v) => simulationSpeedMps.value = v
                                      .roundToDouble(),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                  ],
                ),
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
                onTap: () => showInfoSheet(
                  context,
                  icon: Icons.photo_outlined,
                  title: 'Atribusi foto',
                  message:
                      'Foto dari Wikimedia Commons, lisensi CC BY-SA 4.0: '
                      'Win.ther story, Eonk e, Satriakresnomukti, Hanivpranawa, '
                      '69farhan_, dan Apri DAV.',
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
