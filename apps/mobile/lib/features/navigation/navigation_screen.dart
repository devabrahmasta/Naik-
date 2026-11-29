import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:geo_core/geo_core.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/platform/gnss_channel.dart';
import '../../core/simulation/simulation.dart';
import '../../core/theme/app_theme.dart';
import '../explore/catalog.dart';
import '../gnss/gnss_service.dart';
import '../gnss/widgets/compass_widget.dart';
import '../history/summary_screen.dart';
import '../map/map_screen.dart';
import '../map/offline_package.dart';
import '../tracking/tracking_controller.dart';
import '../tracking/tracking_controls_sheet.dart';
import '../tracking/tracking_models.dart';
import '../tracking/tracking_storage.dart';

/// Lokasi map.mbtiles paket jalur ini bila sudah diunduh (US-02, US-03).
Future<String?> offlineMapPath(Trail? trail) async {
  if (trail == null) return null;
  try {
    final docs = await getApplicationDocumentsDirectory();
    if (!await isPackageReady(docs, trail.package)) return null;
    final path =
        '${docs.path}/packages/${trail.package.packageId}'
        '/v${trail.package.version}/map.mbtiles';
    return File(path).existsSync() ? path : null;
  } catch (_) {
    return null; // path_provider tidak ada (tes) atau paket rusak
  }
}

/// Layar 07 Navigasi (layar penuh, tanpa bottom nav): peta penuh dengan
/// sheet detail pendakian yang bisa ditarik. Banner keluar jalur (08) dan
/// Tandai titik (09) ada di dalam layar peta.
class NavigationScreen extends StatefulWidget {
  final String routeName;
  final List<GeoPoint> routePoints;
  final Trail? trail;
  final GnssService? gnssService; // diisi di tes
  final TrackingStorage? storage; // diisi di tes
  final bool manageService; // false di tes (tanpa platform channel)
  final Future<String?> Function(Trail? trail) findMap;

  const NavigationScreen({
    super.key,
    required this.routeName,
    this.routePoints = const [],
    this.trail,
    this.gnssService,
    this.storage,
    this.manageService = true,
    this.findMap = offlineMapPath,
  });

  @override
  State<NavigationScreen> createState() => _NavigationScreenState();
}

class _NavigationScreenState extends State<NavigationScreen> {
  late final bool _simulating;
  late final List<GeoPoint> _route;
  late final GnssService _service;
  late final bool _ownsService;
  late final TrackingController _controller;
  late final Future<String?> _mapPath;

  @override
  void initState() {
    super.initState();
    _simulating = simulationMode.value && widget.gnssService == null;
    // Di mode simulasi, jalur katalog diberi garis buatan supaya banner
    // keluar jalur bisa dicoba. Di luar simulasi hanya GPX asli yang dipakai.
    _route = widget.routePoints.isNotEmpty
        ? widget.routePoints
        : (_simulating && widget.trail != null
              ? widget.trail!.simulatedRoute
              : const []);
    _ownsService = widget.gnssService == null;
    _service =
        widget.gnssService ??
        (_simulating && _route.length >= 2
            ? simulatedGnss(_route)
            : GnssService(mode: GnssSourceMode.hardware));
    _controller = TrackingController(
      gnssService: _service,
      storage: widget.storage,
      manageServiceLifecycle: widget.manageService && !_simulating,
    );
    _mapPath = widget.findMap(widget.trail);
    _startRecording();
  }

  /// "Mulai pendakian" di layar 06 langsung memulai rekaman, kecuali ada
  /// rekaman lama yang bisa dilanjutkan (sheet menawarkan pilihannya).
  Future<void> _startRecording() async {
    final old = await _controller.checkRecoverableSession();
    if (old == null && mounted) {
      await _controller.startRecording(routeName: widget.routeName);
    }
    // Mode simulasi: perekam tidak menyalakan GPS, jadi aliran dimulai di sini.
    if (_simulating) await _service.start();
  }

  @override
  void dispose() {
    _controller.dispose();
    if (_ownsService) _service.dispose();
    super.dispose();
  }

  void _openSummary(TrackingSessionSnapshot session) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => SummaryScreen(session: session)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    const minSheet = 0.30;
    return TrackingBackGuard(
      controller: _controller, // keluar lewat Kembali harus lewat Akhiri
      child: Scaffold(
        body: Stack(
          children: [
            // Peta berhenti di atas sheet versi kecil, supaya tombol peta
            // (pusatkan, Tandai titik, banner) tidak tertutup.
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              bottom: height * minSheet - 24,
              child: FutureBuilder<String?>(
                future: _mapPath,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const _MapLoading();
                  }
                  return OfflineMapScreen(
                    gnssService: _service,
                    routePoints: _route,
                    mbtilesPath: snap.data,
                  );
                },
              ),
            ),
            if (_simulating)
              Positioned(
                right: 16,
                top: MediaQuery.paddingOf(context).top + 72,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.warnBg,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'Mode simulasi',
                    style: AppTypography.caption.copyWith(
                      color: AppColors.accentText,
                    ),
                  ),
                ),
              ),
            DraggableScrollableSheet(
              initialChildSize: minSheet,
              minChildSize: minSheet,
              maxChildSize: 0.85,
              snap: true,
              builder: (context, scroll) => SingleChildScrollView(
                controller: scroll,
                child: TrackingControlsSheet(
                  controller: _controller,
                  routeName: widget.routeName,
                  compassSlot: StreamBuilder<CompassReading>(
                    stream: _service.compassReadingStream,
                    initialData: _service.latestCompassReading,
                    // shortcut: panah oranye ke jalur belum diisi karena status
                    // keluar jalur ada di dalam layar peta; sambungkan bila layar
                    // peta mengeluarkan NavigationState.
                    builder: (context, snap) =>
                        CompassCard(reading: snap.data, dialSize: 140),
                  ),
                  onCompleted: (session) async => _openSummary(session),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MapLoading extends StatelessWidget {
  const _MapLoading();

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: AppColors.tonal,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 12),
            Text('Membuka peta…', style: AppTypography.label),
          ],
        ),
      ),
    );
  }
}
