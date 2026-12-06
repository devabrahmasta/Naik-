import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:geo_core/geo_core.dart';

import '../../core/simulation/simulation.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/hike_widgets.dart';
import '../map/package_catalog.dart';
import '../map/package_download_screen.dart';
import '../route/catalog.dart';
import '../gnss/gnss_service.dart';
import 'descent_trail_picker_sheet.dart';
import 'navigation_screen.dart';

/// Layar 06 Persiapan mendaki. "Mulai pendakian" baru aktif setelah semua
/// butir wajib tercentang: GPS dan peta dicek otomatis (dengan loading),
/// baterai dan rencana pendakian dicentang sendiri oleh pengguna.
class PrepareScreen extends StatefulWidget {
  final Trail trail;
  final GnssService? gnssService; // diisi di tes
  final Future<String?> Function(Trail? trail) findMap; // diisi di tes

  const PrepareScreen({
    super.key,
    required this.trail,
    this.gnssService,
    this.findMap = offlineMapPath,
  });

  @override
  State<PrepareScreen> createState() => _PrepareScreenState();
}

class _PrepareScreenState extends State<PrepareScreen> {
  late final GnssService _service;
  late final bool _ownsService;
  late final bool _simulating;
  StreamSubscription<GnssFix>? _sub;
  GnssFix? _fix;
  bool? _offlineMap; // null = masih memeriksa
  bool _battery = false;
  bool _toldSomeone = false;
  Trail? _descentTrail; // null = Pulang-Pergi (jalur yang sama)

  @override
  void initState() {
    super.initState();
    _simulating = simulationMode.value && widget.gnssService == null;
    _ownsService = widget.gnssService == null;
    _service = widget.gnssService ?? GnssService(mode: GnssSourceMode.hardware);
    if (!_simulating) {
      _sub = _service.fixStream.listen((fix) {
        if (mounted) setState(() => _fix = fix);
      });
      _service.start();
    }
    _loadOfflineMap();
  }

  @override
  void didUpdateWidget(covariant PrepareScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.trail.id != widget.trail.id ||
        oldWidget.findMap != widget.findMap) {
      _offlineMap = null;
      _loadOfflineMap();
    }
  }

  Future<void> _loadOfflineMap() async {
    final ascentPath = await widget.findMap(widget.trail);
    final descent = _descentTrail;
    var ok = ascentPath != null;
    if (ok && descent != null && descent.packageAvailable) {
      final descentPath = await widget.findMap(descent);
      ok = descentPath != null;
    }
    if (mounted) setState(() => _offlineMap = ok);
  }

  Future<void> _recheckOfflineMap() async {
    setState(() => _offlineMap = null);
    if (!widget.trail.packageAvailable) {
      await packageCatalog.load();
    }
    await _loadOfflineMap();
  }

  Future<void> _openPackageOrRecheck() async {
    if (widget.trail.packageAvailable) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => PackageDownloadScreen(manifest: widget.trail.package),
        ),
      );
      if (mounted) await _recheckOfflineMap();
      return;
    }
    await _recheckOfflineMap();
  }

  @override
  void dispose() {
    _sub?.cancel();
    if (_ownsService) _service.dispose();
    super.dispose();
  }

  bool get _gpsOk =>
      _simulating || (_fix != null && _fix!.accuracy <= FixGating().aMax);
  // Area tanpa paket offline: jalur tetap bisa dipakai di kanvas polos.
  bool get _noPackage => !widget.trail.packageAvailable;
  bool get _mapOk => _offlineMap == true || _noPackage;

  int get _doneCount =>
      [_gpsOk, _mapOk, _battery, _toldSomeone].where((d) => d).length;

  Future<void> _pickDescentTrail() async {
    final mountainTrails =
        catalog.mountainNamed(widget.trail.mountainName)?.trails ??
        [widget.trail];
    final res = await showDescentTrailPicker(
      context,
      ascentTrail: widget.trail,
      selectedDescent: _descentTrail,
      mountainTrails: mountainTrails,
    );
    if (!res.confirmed || !mounted) return;
    setState(() {
      _descentTrail = res.descentTrail;
      _offlineMap = null;
    });
    await _loadOfflineMap();
  }

  void _start() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => NavigationScreen(
          routeName: '${widget.trail.mountainName} via ${widget.trail.name}',
          routePoints: widget.trail.points, // garis rute dari GPX (US-05)
          trail: widget.trail,
          descentTrail: _descentTrail,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fix = _fix;
    final ready = _doneCount == 4;
    return ListenableBuilder(
      listenable: packageCatalog,
      builder: (context, _) => PhotoHeaderPage(
        photo: '', // gunung hasil impor GPX tidak punya foto
        bottom: SizedBox(
          width: double.infinity,
          child: PillButton(
            label: ready
                ? 'Mulai pendakian'
                : 'Lengkapi daftar periksa ($_doneCount/4)',
            icon: ready ? Icons.hiking_rounded : null,
            onPressed: ready ? _start : null,
          ),
        ),
        children: [
          const Text('Siap mendaki?', style: AppTypography.title),
          const SizedBox(height: 4),
          Text(
            '${widget.trail.name} · ${widget.trail.mountainName}',
            style: AppTypography.caption,
          ),
          const SizedBox(height: 20),
          const Text('Jalur turun', style: AppTypography.headline),
          const SizedBox(height: 8),
          SurfaceCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: ListTile(
              leading: const Icon(
                Icons.swap_calls_rounded,
                color: AppColors.primaryText,
              ),
              title: Text(
                _descentTrail == null
                    ? 'Sama dengan jalur naik (Pulang-Pergi)'
                    : 'Turun lewat ${_descentTrail!.name}',
                style: AppTypography.label,
              ),
              subtitle: Text(
                _descentTrail == null
                    ? '${widget.trail.name} · ketuk untuk pilih jalur lain'
                    : '${formatKm(_descentTrail!.distanceKm)} km · ketuk untuk ubah',
                style: AppTypography.caption,
              ),
              trailing: const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.ink2,
              ),
              onTap: _pickDescentTrail,
            ),
          ),
          const SizedBox(height: 20),
          const Text('Dicek otomatis', style: AppTypography.headline),
          const SizedBox(height: 8),
          SurfaceCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                _AutoCheck(
                  icon: Icons.gps_fixed_rounded,
                  title: 'Posisi GPS',
                  loading: !_gpsOk,
                  loadingText: fix == null
                      ? 'Mencari satelit…'
                      : 'Akurasi ${fix.accuracy.round()} m, menunggu ≤ 30 m…',
                  doneText: _simulating
                      ? 'Mode simulasi'
                      : '${fix?.satellitesUsed ?? 0} satelit · akurasi '
                            '${fix?.accuracy.round() ?? 0} m',
                ),
                _AutoCheck(
                  icon: Icons.map_outlined,
                  title: 'Peta',
                  loading: _offlineMap == null && !_noPackage,
                  loadingText: 'Memeriksa paket offline…',
                  doneText: _offlineMap == true
                      ? 'Paket offline siap'
                      : _noPackage
                      ? 'Tanpa peta offline: navigasi di kanvas polos'
                      : 'Peta offline belum diunduh. Unduh paket sebelum mulai.',
                  warn: _offlineMap == false && !_noPackage,
                ),
                if (_offlineMap == false && !_noPackage)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(56, 0, 16, 10),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: _openPackageOrRecheck,
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 48),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                        ),
                        icon: Icon(
                          widget.trail.packageAvailable
                              ? Icons.download_rounded
                              : Icons.refresh_rounded,
                          size: 18,
                        ),
                        label: Text(
                          widget.trail.packageAvailable
                              ? 'Unduh paket offline'
                              : 'Cek ulang paket',
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Text('Centang sendiri', style: AppTypography.headline),
          const SizedBox(height: 8),
          SurfaceCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                _ManualCheck(
                  title: 'Baterai penuh dan bawa power bank',
                  value: _battery,
                  onChanged: (v) => setState(() => _battery = v),
                ),
                _ManualCheck(
                  title: 'Rencana pendakian sudah dikabarkan ke keluarga atau basecamp',
                  value: _toldSomeone,
                  onChanged: (v) => setState(() => _toldSomeone = v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Rekaman tetap berjalan saat layar mati. Matikan data seluler untuk menghemat baterai.',
            style: AppTypography.caption,
          ),
        ],
      ),
    );
  }
}

class _AutoCheck extends StatelessWidget {
  final IconData icon;
  final String title;
  final bool loading;
  final String loadingText;
  final String doneText;
  final bool warn;

  const _AutoCheck({
    required this.icon,
    required this.title,
    required this.loading,
    required this.loadingText,
    required this.doneText,
    this.warn = false,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: AppColors.primaryText),
      title: Text(title, style: AppTypography.label),
      subtitle: AnimatedSwitcher(
        duration: const Duration(milliseconds: 200),
        // Rata kiri (bawaannya rata tengah).
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.centerLeft,
          children: [...previous, ?current],
        ),
        child: Text(
          loading ? loadingText : doneText,
          key: ValueKey(loading),
          style: AppTypography.caption.copyWith(
            color: warn ? AppColors.accentText : AppColors.ink2,
          ),
        ),
      ),
      trailing: AnimatedSwitcher(
        duration: const Duration(milliseconds: 200),
        child: loading
            ? const SizedBox(
                key: ValueKey('loading'),
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              )
            : Icon(
                warn ? Icons.warning_amber_rounded : Icons.check_circle_rounded,
                key: ValueKey(warn ? 'warn' : 'done'),
                color: warn ? AppColors.accent : AppColors.primary,
              ),
      ),
    );
  }
}

class _ManualCheck extends StatelessWidget {
  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _ManualCheck({
    required this.title,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return CheckboxListTile(
      value: value,
      onChanged: (v) => onChanged(v ?? false),
      title: Text(title, style: AppTypography.body),
      activeColor: AppColors.primary,
      controlAffinity: ListTileControlAffinity.trailing,
    );
  }
}
