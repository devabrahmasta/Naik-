import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:geo_core/geo_core.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/hike_widgets.dart';
import '../explore/catalog.dart';
import '../gnss/gnss_service.dart';
import '../map/offline_package_manager.dart';
import 'navigation_screen.dart';

/// Layar 06 Persiapan mendaki: status GPS, daftar periksa, pil "Mulai pendakian".
class PrepareScreen extends StatefulWidget {
  final Trail trail;
  final GnssService? gnssService; // diisi di tes
  final Future<bool> Function()? packageReady; // diisi di tes

  const PrepareScreen({
    super.key,
    required this.trail,
    this.gnssService,
    this.packageReady,
  });

  @override
  State<PrepareScreen> createState() => _PrepareScreenState();
}

class _PrepareScreenState extends State<PrepareScreen> {
  late final GnssService _service;
  late final bool _ownsService;
  StreamSubscription<GnssFix>? _sub;
  GnssFix? _fix;
  bool _packageReady = false;

  @override
  void initState() {
    super.initState();
    _ownsService = widget.gnssService == null;
    _service = widget.gnssService ?? GnssService(mode: GnssSourceMode.hardware);
    _sub = _service.fixStream.listen((fix) {
      if (mounted) setState(() => _fix = fix);
    });
    _service.start();
    _checkPackage();
  }

  Future<void> _checkPackage() async {
    bool ready;
    try {
      final check =
          widget.packageReady ??
          () => OfflinePackageManager().isReady(widget.trail.package);
      ready = await check();
    } catch (_) {
      ready = false; // pemeriksaan gagal dianggap belum siap
    }
    if (mounted) setState(() => _packageReady = ready);
  }

  @override
  void dispose() {
    _sub?.cancel();
    if (_ownsService) _service.dispose();
    super.dispose();
  }

  bool get _gpsGood => _fix != null && _fix!.accuracy <= FixGating().aMax;

  Future<void> _start() async {
    if (!_gpsGood) {
      // UX kondisi khusus: Mulai tetap bisa ditekan setelah konfirmasi.
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('GPS belum akurat'),
          content: const Text(
            'Posisi belum terkunci dengan akurasi 30 m. Tetap mulai pendakian?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Tunggu'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Tetap mulai'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => NavigationScreen(
          routeName: '${widget.trail.mountainName} via ${widget.trail.name}',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fix = _fix;
    return PhotoHeaderPage(
      photo: widget.trail.photo,
      bottom: SizedBox(
        width: double.infinity,
        child: PillButton(
          label: 'Mulai pendakian',
          icon: Icons.hiking_rounded,
          onPressed: _start,
        ),
      ),
      children: [
        const Text('Siap mendaki?', style: AppTypography.title),
        const SizedBox(height: 4),
        Text(
          '${widget.trail.name} · Gunung ${widget.trail.mountainName}',
          style: AppTypography.caption,
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: _gpsGood ? AppColors.tonal : AppColors.warnBg,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            children: [
              Icon(
                _gpsGood
                    ? Icons.gps_fixed_rounded
                    : Icons.gps_not_fixed_rounded,
                color: _gpsGood ? AppColors.primaryText : AppColors.accentText,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _gpsGood ? 'GPS siap' : 'Mencari satelit',
                      style: AppTypography.headline,
                    ),
                    Text(
                      fix == null
                          ? 'Belum ada posisi'
                          : '${fix.satellitesUsed} satelit · akurasi '
                                '${fix.accuracy.toStringAsFixed(0)} m',
                      style: AppTypography.caption,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const Text('Daftar periksa', style: AppTypography.headline),
        const SizedBox(height: 8),
        SurfaceCard(
          child: Column(
            children: [
              _CheckRow(
                done: _packageReady,
                label: 'Paket peta offline',
                detail: _packageReady ? 'Siap offline' : 'Belum diunduh',
              ),
              _CheckRow(
                done: _gpsGood,
                label: 'Posisi GPS (akurasi ≤ 30 m)',
                detail: _gpsGood ? 'Terkunci' : 'Menunggu',
              ),
              // shortcut: baterai belum dibaca dari sistem (perlu paket baru);
              // tambahkan battery_plus bila ambang baterai rendah sudah diputuskan.
              const _CheckRow(
                done: false,
                label: 'Baterai dan power bank',
                detail: 'Periksa sendiri',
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

class _CheckRow extends StatelessWidget {
  final bool done;
  final String label;
  final String detail;

  const _CheckRow({
    required this.done,
    required this.label,
    required this.detail,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(
            done ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
            color: done ? AppColors.primary : AppColors.ink2,
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(label, style: AppTypography.label)),
          Text(detail, style: AppTypography.caption),
        ],
      ),
    );
  }
}
