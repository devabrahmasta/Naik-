import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:geo_core/geo_core.dart';

import '../../core/simulation/simulation.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/hike_widgets.dart';
import '../route/catalog.dart';
import '../gnss/gnss_service.dart';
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
    widget.findMap(widget.trail).then((path) {
      if (mounted) setState(() => _offlineMap = path != null);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    if (_ownsService) _service.dispose();
    super.dispose();
  }

  bool get _gpsOk =>
      _simulating || (_fix != null && _fix!.accuracy <= FixGating().aMax);
  bool get _mapChecked => _offlineMap != null;

  int get _doneCount =>
      [_gpsOk, _mapChecked, _battery, _toldSomeone].where((d) => d).length;

  void _start() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => NavigationScreen(
          routeName: '${widget.trail.mountainName} via ${widget.trail.name}',
          routePoints: widget.trail.points, // garis rute dari GPX (US-05)
          trail: widget.trail,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fix = _fix;
    final ready = _doneCount == 4;
    return PhotoHeaderPage(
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
                loading: !_mapChecked,
                loadingText: 'Memeriksa paket offline…',
                doneText: _offlineMap == true
                    ? 'Paket offline siap'
                    : 'Peta offline belum diunduh',
                warn: _offlineMap == false,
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
                Icons.check_circle_rounded,
                key: const ValueKey('done'),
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
