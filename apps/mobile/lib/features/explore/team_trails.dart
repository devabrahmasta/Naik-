// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/hike_widgets.dart';
import '../map/offline_package.dart';
import '../map/offline_package_manager.dart';
import '../map/package_catalog.dart';
import '../route/catalog.dart';
import '../route/team_trail_download.dart';
import 'home_screen.dart';

/// Halaman khusus unduh jalur terverifikasi, dibuka dari tombol
/// "Cari jalur pendakian" di Beranda.
class VerifiedTrailsScreen extends StatelessWidget {
  const VerifiedTrailsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Unduh jalur')),
      body: RefreshIndicator(
        onRefresh: packageCatalog.load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: const [TeamTrailsSection()],
        ),
      ),
    );
  }
}

void openVerifiedTrails(BuildContext context) {
  Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const VerifiedTrailsScreen()));
}

/// Bagian "Jalur terverifikasi" di halaman Unduh jalur: jalur GPX dari
/// `catalog.json` tim, dikelompokkan per gunung. Satu ketukan membuka sheet
/// "Unduh untuk offline" (GPX + peta + SRTM sekaligus).
class TeamTrailsSection extends StatelessWidget {
  const TeamTrailsSection({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([packageCatalog, catalog]),
      builder: (context, _) {
        final trails = packageCatalog.trails;
        final byMountain = <String, List<TeamTrail>>{};
        for (final t in trails) {
          byMountain.putIfAbsent(t.mountainName, () => []).add(t);
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.verified_rounded, color: AppColors.primaryText),
                SizedBox(width: 8),
                Text('Jalur terverifikasi', style: AppTypography.headline),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              'Jalur, peta offline, dan data elevasi sudah dicek tim HikeNav.',
              style: AppTypography.caption,
            ),
            const SizedBox(height: 12),
            if (packageCatalog.loading && trails.isEmpty)
              const LinearProgressIndicator()
            else if (trails.isEmpty)
              _CatalogUnavailable(offline: packageCatalog.message != null),
            for (final entry in byMountain.entries) ...[
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 8),
                child: Text(entry.key, style: AppTypography.label),
              ),
              for (final t in entry.value)
                TeamTrailCard(key: ValueKey(t.id), team: t),
            ],
          ],
        );
      },
    );
  }
}

/// Katalog tim kosong: belum ada internet, atau tim belum merilis jalur.
class _CatalogUnavailable extends StatelessWidget {
  final bool offline;
  const _CatalogUnavailable({required this.offline});

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            offline
                ? 'Daftar jalur tim butuh internet. Jalur yang sudah diunduh '
                      'tetap bisa dipakai.'
                : 'Belum ada jalur terverifikasi.',
            style: AppTypography.body,
          ),
          const SizedBox(height: 12),
          PillButton(
            label: 'Coba lagi',
            icon: Icons.refresh_rounded,
            style: PillStyle.tonal,
            onPressed: packageCatalog.load,
          ),
        ],
      ),
    );
  }
}

/// Kartu satu jalur tim. Status: "Siap offline" bila jalur tersimpan dan
/// paket areanya sudah di HP; selain itu chip ukuran unduhan.
class TeamTrailCard extends StatefulWidget {
  final TeamTrail team;
  const TeamTrailCard({super.key, required this.team});

  @override
  State<TeamTrailCard> createState() => _TeamTrailCardState();
}

class _TeamTrailCardState extends State<TeamTrailCard> {
  bool _packageReady = false;

  @override
  void initState() {
    super.initState();
    _checkPackage();
  }

  Future<void> _checkPackage() async {
    final ready = await OfflinePackageManager().isReady(widget.team.package);
    if (mounted) setState(() => _packageReady = ready);
  }

  Future<void> _onTap() async {
    final saved = savedTeamTrail(widget.team);
    if (saved != null && _packageReady) {
      openTrail(context, saved);
      return;
    }
    final trail = await showTeamTrailSheet(
      context,
      widget.team,
      packageReady: _packageReady,
    );
    await _checkPackage();
    if (trail != null && mounted) openTrail(context, trail);
  }

  @override
  Widget build(BuildContext context) {
    final team = widget.team;
    final ready = _packageReady && savedTeamTrail(team) != null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: _onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: AppColors.tonal,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.route_rounded,
                    color: AppColors.primaryText,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(team.name, style: AppTypography.headline),
                      Text(
                        ready
                            ? 'Siap dipakai tanpa sinyal'
                            : 'Jalur + peta offline + elevasi',
                        style: AppTypography.caption,
                      ),
                    ],
                  ),
                ),
                _StatusChip(
                  ready: ready,
                  label: _downloadLabel(team, _packageReady),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Ukuran yang benar-benar akan diunduh: GPX saja bila paket sudah ada.
String _downloadLabel(TeamTrail team, bool packageReady) {
  final bytes = packageReady
      ? team.sizeBytes
      : team.package.estimatedBytes + team.sizeBytes;
  return OfflinePackageManifest.formatBytes(bytes);
}

class _StatusChip extends StatelessWidget {
  final bool ready;
  final String label;
  const _StatusChip({required this.ready, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: ready ? AppColors.tonal : AppColors.bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            ready ? Icons.check_circle_rounded : Icons.download_rounded,
            size: 16,
            color: AppColors.primaryText,
          ),
          const SizedBox(width: 4),
          Text(ready ? 'Siap offline' : label, style: AppTypography.caption),
        ],
      ),
    );
  }
}

/// Sheet pratinjau + tombol "Unduh untuk offline". Mengembalikan jalur yang
/// sudah tersimpan bila unduhan selesai, null bila ditutup atau gagal.
Future<Trail?> showTeamTrailSheet(
  BuildContext context,
  TeamTrail team, {
  required bool packageReady,
}) {
  return showModalBottomSheet<Trail>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: AppColors.bg,
    builder: (_) => TeamTrailSheet(team: team, packageReady: packageReady),
  );
}

class TeamTrailSheet extends StatefulWidget {
  final TeamTrail team;
  final bool packageReady;

  const TeamTrailSheet({
    super.key,
    required this.team,
    required this.packageReady,
  });

  @override
  State<TeamTrailSheet> createState() => _TeamTrailSheetState();
}

class _TeamTrailSheetState extends State<TeamTrailSheet> {
  final OfflinePackageManager _manager = OfflinePackageManager();
  bool _busy = false;
  OfflinePackageState? _state;
  String? _error;

  @override
  void dispose() {
    _manager.dispose();
    super.dispose();
  }

  Future<void> _download() async {
    setState(() {
      _busy = true;
      _error = null;
      _state = null;
    });
    try {
      final trail = await downloadTeamTrail(
        widget.team,
        manager: _manager,
        onState: (s) {
          if (mounted) setState(() => _state = s);
        },
      );
      if (mounted) Navigator.of(context).pop(trail);
    } on TeamTrailException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final team = widget.team;
    final size = _downloadLabel(team, widget.packageReady);
    final state = _state;
    return PopScope(
      canPop: !_busy, // jangan tertutup di tengah unduhan; pakai Batalkan
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(team.name, style: AppTypography.title),
              Text(team.mountainName, style: AppTypography.caption),
              const SizedBox(height: 16),
              const _Included(Icons.route_rounded, 'Jalur GPX'),
              _Included(
                Icons.map_outlined,
                widget.packageReady
                    ? 'Peta offline (sudah ada)'
                    : 'Peta offline',
              ),
              _Included(
                Icons.terrain_rounded,
                widget.packageReady
                    ? 'Data elevasi (sudah ada)'
                    : 'Data elevasi',
              ),
              const SizedBox(height: 12),
              const Text(
                'Unduh sekali saat ada internet. Setelah itu bisa dipakai '
                'tanpa sinyal.',
                style: AppTypography.caption,
              ),
              const SizedBox(height: 16),
              if (_busy) ...[
                LinearProgressIndicator(
                  value: state == null || state.totalBytes <= 0
                      ? null
                      : state.progress,
                ),
                const SizedBox(height: 8),
                Text(
                  state?.message ?? 'Menyiapkan...',
                  style: AppTypography.caption,
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: PillButton(
                    label: 'Batalkan',
                    style: PillStyle.tonal,
                    onPressed: _manager.cancel,
                  ),
                ),
              ] else ...[
                if (_error != null) ...[
                  Text(
                    _error!,
                    style: AppTypography.label.copyWith(
                      color: AppColors.danger,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                SizedBox(
                  width: double.infinity,
                  child: PillButton(
                    label: widget.packageReady
                        ? 'Simpan jalur ($size)'
                        : 'Unduh untuk offline ($size)',
                    icon: Icons.download_rounded,
                    onPressed: _download,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Included extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Included(this.icon, this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      children: [
        Icon(icon, size: 20, color: AppColors.primaryText),
        const SizedBox(width: 10),
        Text(text, style: AppTypography.body),
      ],
    ),
  );
}
