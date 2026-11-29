// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:geo_core/geo_core.dart';

import '../../core/platform/gnss_channel.dart';
import '../gnss/gnss_service.dart';
import '../gnss/widgets/compass_widget.dart';
import '../history/summary_screen.dart';
import '../map/map_screen.dart';
import '../tracking/tracking_controller.dart';
import '../tracking/tracking_controls_sheet.dart';
import '../tracking/tracking_models.dart';
import '../tracking/tracking_storage.dart';

/// Layar 07 Navigasi (layar penuh, tanpa bottom nav): peta di atas, sheet
/// detail pendakian dengan kompas di bawah. Banner keluar jalur (08) dan
/// tombol Tandai titik (09) sudah ada di dalam layar peta.
class NavigationScreen extends StatefulWidget {
  final String routeName;
  final List<GeoPoint> routePoints;
  final GnssService? gnssService; // diisi di tes
  final TrackingStorage? storage; // diisi di tes
  final bool manageService; // false di tes (tanpa platform channel)

  const NavigationScreen({
    super.key,
    required this.routeName,
    this.routePoints = const [],
    this.gnssService,
    this.storage,
    this.manageService = true,
  });

  @override
  State<NavigationScreen> createState() => _NavigationScreenState();
}

class _NavigationScreenState extends State<NavigationScreen> {
  late final GnssService _service;
  late final bool _ownsService;
  late final TrackingController _controller;

  @override
  void initState() {
    super.initState();
    _ownsService = widget.gnssService == null;
    _service = widget.gnssService ?? GnssService(mode: GnssSourceMode.hardware);
    _controller = TrackingController(
      gnssService: _service,
      storage: widget.storage,
      manageServiceLifecycle: widget.manageService,
    );
    _startRecording();
  }

  /// "Mulai pendakian" di layar 06 langsung memulai rekaman, kecuali ada
  /// rekaman lama yang bisa dilanjutkan (sheet menawarkan pilihannya).
  Future<void> _startRecording() async {
    final old = await _controller.checkRecoverableSession();
    if (old == null && mounted) {
      await _controller.startRecording(routeName: widget.routeName);
    }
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
    final maxSheet = MediaQuery.sizeOf(context).height * 0.55;
    return TrackingBackGuard(
      controller: _controller, // keluar lewat Kembali: ringkasan ada di Riwayat
      child: Scaffold(
        body: Column(
          children: [
            Expanded(
              child: OfflineMapScreen(
                gnssService: _service,
                routePoints: widget.routePoints,
              ),
            ),
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxSheet),
              child: SingleChildScrollView(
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
                        CompassCard(reading: snap.data, dialSize: 120),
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
