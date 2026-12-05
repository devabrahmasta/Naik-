// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:hikenav_mobile/core/theme/app_theme.dart';
import 'package:hikenav_mobile/features/gnss/gnss_service.dart';
import 'package:hikenav_mobile/features/onboarding/location_permission_screen.dart';
import 'package:hikenav_mobile/features/map/package_catalog.dart';
import 'package:hikenav_mobile/features/route/catalog.dart';
import 'package:hikenav_mobile/features/shell/app_shell.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Katalog gunung lokal (US-05) dimuat dari SQLite; layar ikut diperbarui
  // begitu selesai, jadi tidak perlu ditunggu di sini.
  catalog.load();
  // Katalog paket offline dari GitHub Releases (US-03): salinan lokal dulu,
  // lalu versi terbaru bila ada internet.
  packageCatalog.load();
  runApp(const HikeNavApp());
}

class HikeNavApp extends StatelessWidget {
  final Widget home;

  const HikeNavApp({super.key, this.home = const StartGate()});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'HikeNav',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: home,
    );
  }
}

/// Layar 01 Izin muncul bila izin lokasi belum ada; setelah "Lanjutkan"
/// aplikasi masuk ke Beranda dengan bottom nav.
class StartGate extends StatefulWidget {
  final GnssService? gnssService; // diisi di tes

  const StartGate({super.key, this.gnssService});

  @override
  State<StartGate> createState() => _StartGateState();
}

class _StartGateState extends State<StartGate> {
  late final GnssService _service =
      widget.gnssService ?? GnssService(mode: GnssSourceMode.hardware);
  bool? _ready;

  @override
  void initState() {
    super.initState();
    _check();
  }

  @override
  void dispose() {
    if (widget.gnssService == null) _service.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    bool ready;
    try {
      ready = (await _service.checkReadiness()).isReady;
    } catch (_) {
      ready = false;
    }
    if (mounted) setState(() => _ready = ready);
  }

  void _openShell() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => const AppShell()),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_ready == null) {
      return const Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 12),
              Text('Memeriksa izin lokasi…', style: AppTypography.label),
            ],
          ),
        ),
      );
    }
    if (_ready!) return const AppShell();
    return LocationPermissionScreen(
      gnssService: _service,
      onContinue: _openShell,
    );
  }
}
