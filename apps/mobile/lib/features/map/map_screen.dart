import 'dart:async';
import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geo_core/geo_core.dart';
import 'package:latlong2/latlong.dart';

import '../../core/simulation/simulation.dart';
import '../../core/theme/app_theme.dart';
import '../gnss/gnss_service.dart';
import '../route/map_actions.dart';
import '../route/off_route_overlay.dart';
import 'offline_map_tile_provider.dart';

class OfflineMapScreen extends StatefulWidget {
  final GnssService? gnssService;
  final String? mbtilesPath;
  final List<GeoPoint> routePoints;
  final List<GeoPoint> descentRoutePoints;
  final List<GeoPoint> recordedTrackPoints;
  final List<GpxCheckpoint> checkpoints;
  final GeoPoint? summitPoint;
  final bool simulating;

  /// true di layar Navigasi: bilah atas, koordinat, tombol tambahan, dan
  /// banner diurus layar Navigasi, jadi peta hanya menampilkan peta.
  final bool navigationMode;

  const OfflineMapScreen({
    super.key,
    this.gnssService,
    this.mbtilesPath,
    this.routePoints = const [],
    this.descentRoutePoints = const [],
    this.recordedTrackPoints = const [],
    this.checkpoints = const [],
    this.summitPoint,
    this.simulating = false,
    this.navigationMode = false,
  });

  @override
  State<OfflineMapScreen> createState() => _OfflineMapScreenState();
}

class _OfflineMapScreenState extends State<OfflineMapScreen>
    with WidgetsBindingObserver {
  late final GnssService _service;
  late final bool _ownsService;
  final MapController _mapController = MapController();
  late final FixGating _gating;

  StreamSubscription<GnssFix>? _fixSubscription;
  StreamSubscription<GnssReadiness>? _readinessSubscription;
  StreamSubscription<double>? _compassSubscription;

  /// Arah hadap HP dari kompas (0 = utara); null bila HP tanpa magnetometer.
  double? _heading;

  /// Putaran peta dalam derajat; 0 = utara di atas.
  double _mapRotation = 0;
  OfflineMapPackage? _mapPackage;

  GnssFix? _acceptedFix;
  GnssFix? _latestRawFix;
  GnssReadiness _readiness = const GnssReadiness(
    state: GnssReadinessState.checking,
  );
  bool _followingPosition = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _gating = createHikeGating(simulating: widget.simulating);
    _ownsService = widget.gnssService == null;
    _service = widget.gnssService ?? GnssService(mode: GnssSourceMode.hardware);

    _mapPackage = OfflineMapPackage.open(widget.mbtilesPath);
    _readinessSubscription = _service.readinessStream.listen((value) {
      if (!mounted) return;
      setState(() => _readiness = value);
    });
    _fixSubscription = _service.fixStream.listen((fix) {
      final result = _gating.evaluate(fix);
      if (!mounted) return;
      setState(() {
        _latestRawFix = fix;
        if (result.isAccepted) {
          _acceptedFix = fix;
        } else {
          _acceptedFix = null;
        }
      });

      if (result.isAccepted && _followingPosition) {
        _mapController.move(
          LatLng(fix.latitude, fix.longitude),
          _mapController.camera.zoom,
        );
      }
    });

    _compassSubscription = _service.compassStream.listen((degrees) {
      // Abaikan getaran kecil kompas supaya layar tidak terus digambar ulang.
      if (!mounted) return;
      final old = _heading;
      if (old != null && (degrees - old).abs() < 2) return;
      setState(() => _heading = degrees);
    });

    _initialize();
  }

  Future<void> _initialize() async {
    await _service.start();
    if (!mounted) return;
    setState(() => _readiness = _service.currentReadiness);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _service.mode == GnssSourceMode.hardware) {
      _initialize();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _fixSubscription?.cancel();
    _readinessSubscription?.cancel();
    _compassSubscription?.cancel();
    _mapPackage?.dispose();
    _mapController.dispose();
    if (_ownsService) _service.dispose();
    super.dispose();
  }

  LatLng get _initialCenter {
    if (_acceptedFix != null) {
      return LatLng(_acceptedFix!.latitude, _acceptedFix!.longitude);
    }
    if (widget.routePoints.isNotEmpty) {
      final first = widget.routePoints.first;
      return LatLng(first.lat, first.lon);
    }
    return const LatLng(-7.4532, 110.4385);
  }

  String get _gpsStatus {
    if (_readiness.state == GnssReadinessState.permissionDenied) {
      return 'Izin lokasi diperlukan';
    }
    if (_readiness.state == GnssReadinessState.gpsDisabled) {
      return 'GPS perangkat mati';
    }
    if (_latestRawFix != null &&
        !_latestRawFix!.isMock &&
        _latestRawFix!.accuracy > 30) {
      return 'Sinyal GPS lemah';
    }
    if (_acceptedFix == null) {
      if (_readiness.state == GnssReadinessState.checking) {
        return 'Memeriksa GNSS';
      }
      return 'Mencari satelit';
    }
    if (_acceptedFix!.accuracy > 30) {
      return 'Sinyal GPS lemah';
    }
    return '${_acceptedFix!.accuracy.toStringAsFixed(1)} m akurasi';
  }

  void _recenter() {
    final fix = _acceptedFix;
    if (fix == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Belum ada posisi GPS yang valid')),
      );
      return;
    }
    setState(() => _followingPosition = true);
    _mapController.move(
      LatLng(fix.latitude, fix.longitude),
      _mapController.camera.zoom < 15 ? 15 : _mapController.camera.zoom,
    );
  }

  void _openLocationSettings() {
    _service.openLocationSettings();
  }

  @override
  Widget build(BuildContext context) {
    final route = widget.routePoints
        .map((point) => LatLng(point.lat, point.lon))
        .toList(growable: false);
    final descentRoute = widget.descentRoutePoints
        .map((point) => LatLng(point.lat, point.lon))
        .toList(growable: false);
    final track = widget.recordedTrackPoints
        .map((point) => LatLng(point.lat, point.lon))
        .toList(growable: false);
    final accepted = _acceptedFix;

    return Scaffold(
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _initialCenter,
              initialZoom: widget.navigationMode
                  ? 17.0
                  : (route.isNotEmpty ? 14 : 12),
              minZoom: 12,
              maxZoom: 19,
              // PRD US-02: tanpa paket offline, peta berupa kanvas polos.
              // Tidak ada tile yang dimuat dari internet.
              backgroundColor: AppColors.bg,
              onPositionChanged: (camera, hasGesture) {
                if (hasGesture && _followingPosition) {
                  setState(() => _followingPosition = false);
                }
              },
              onMapEvent: (event) {
                final r = event.camera.rotation % 360;
                if ((r - _mapRotation).abs() > 0.5) {
                  setState(() => _mapRotation = r);
                }
              },
            ),
            children: [
              if (_mapPackage != null)
                TileLayer(
                  tileProvider: _mapPackage!.provider,
                  minNativeZoom: 12,
                  maxNativeZoom: 16,
                  maxZoom: 19,
                ),
              if (descentRoute.isNotEmpty)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: descentRoute,
                      strokeWidth: 3.5,
                      color: AppColors.accent,
                      borderColor: Colors.white,
                      borderStrokeWidth: 1.0,
                      pattern: StrokePattern.dashed(segments: const [8, 6]),
                    ),
                  ],
                ),
              if (route.isNotEmpty)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: route,
                      strokeWidth: 4,
                      // Biru + tepi putih: kontras di atas peta MBTiles oranye.
                      color: AppColors.track,
                      borderColor: Colors.white,
                      borderStrokeWidth: 1.5,
                      pattern: const StrokePattern.dotted(),
                    ),
                  ],
                ),
              if (track.length >= 2)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: track,
                      strokeWidth: 4.5,
                      color: AppColors.primary,
                      borderColor: Colors.white,
                      borderStrokeWidth: 1.2,
                    ),
                  ],
                ),
              if (widget.checkpoints.isNotEmpty || widget.summitPoint != null)
                MarkerLayer(
                  markers: [
                    for (final cp in widget.checkpoints)
                      Marker(
                        point: LatLng(cp.point.lat, cp.point.lon),
                        width: 110,
                        height: 36,
                        alignment: Alignment.topCenter,
                        child: _CheckpointPin(label: cp.name, isSummit: false),
                      ),
                    if (widget.summitPoint != null)
                      Marker(
                        point: LatLng(
                          widget.summitPoint!.lat,
                          widget.summitPoint!.lon,
                        ),
                        width: 110,
                        height: 40,
                        alignment: Alignment.topCenter,
                        child: const _CheckpointPin(
                          label: 'Puncak',
                          isSummit: true,
                        ),
                      ),
                  ],
                ),
              if (accepted != null)
                CircleLayer(
                  circles: [
                    CircleMarker(
                      point: LatLng(accepted.latitude, accepted.longitude),
                      radius: accepted.accuracy,
                      useRadiusInMeter: true,
                      color: AppColors.track.withValues(alpha: 0.16),
                      borderColor: AppColors.track.withValues(alpha: 0.55),
                      borderStrokeWidth: 1.5,
                    ),
                  ],
                ),
              if (accepted != null)
                MarkerLayer(
                  markers: [
                    Marker(
                      point: LatLng(accepted.latitude, accepted.longitude),
                      width: 72,
                      height: 72,
                      alignment: Alignment.center,
                      // Marker ikut berputar bersama peta, jadi kerucut cukup
                      // diputar sebesar arah kompas (terhadap utara peta).
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          if (_heading != null)
                            Transform.rotate(
                              angle: _heading! * math.pi / 180,
                              child: const CustomPaint(
                                size: Size(72, 72),
                                painter: _HeadingCone(),
                              ),
                            ),
                          Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                              color: AppColors.track,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 4),
                              boxShadow: AppShadows.float,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
            ],
          ),
          if (_mapPackage == null && !widget.navigationMode)
            Positioned(
              left: 16,
              top: MediaQuery.paddingOf(context).top + 72,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: AppShadows.card,
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.map_outlined, size: 16, color: AppColors.ink2),
                    SizedBox(width: 6),
                    Text(
                      'Peta offline belum diunduh',
                      style: AppTypography.caption,
                    ),
                  ],
                ),
              ),
            ),
          if (!widget.navigationMode)
            Positioned(
              left: 16,
              right: 16,
              top: MediaQuery.paddingOf(context).top + 12,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _IconButton(
                    tooltip: 'Kembali',
                    icon: Icons.arrow_back_rounded,
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 52),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: AppShadows.float,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Navigasi', style: AppTypography.caption),
                          Text(
                            _gpsStatus,
                            style: AppTypography.label,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Positioned(
            right: 16,
            bottom: widget.navigationMode ? 40 : (accepted == null ? 72 : 112),
            child: _IconButton(
              tooltip: 'Pusatkan posisi',
              icon: _followingPosition
                  ? Icons.my_location_rounded
                  : Icons.location_searching_rounded,
              iconColor: _followingPosition ? AppColors.primary : AppColors.ink,
              onPressed: _recenter,
            ),
          ),
          // Seperti Google Maps: tombol kompas muncul saat peta diputar,
          // jarumnya menunjuk utara; ketuk untuk mengembalikan utara ke atas.
          if (_mapRotation > 1 && _mapRotation < 359)
            Positioned(
              right: 16,
              bottom:
                  (widget.navigationMode ? 40 : (accepted == null ? 72 : 112)) +
                  60,
              child: _IconButton(
                tooltip: 'Arahkan peta ke utara',
                icon: Icons.navigation_rounded,
                iconAngle: -_mapRotation * math.pi / 180,
                onPressed: () => _mapController.rotate(0),
              ),
            ),
          if (accepted != null && !widget.navigationMode)
            Positioned(
              left: 16,
              right: 76,
              bottom: 32,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: AppShadows.card,
                ),
                child: Text(
                  '${accepted.latitude.toStringAsFixed(5)}, '
                  '${accepted.longitude.toStringAsFixed(5)}',
                  style: AppTypography.label,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          if (_readiness.state == GnssReadinessState.permissionDenied)
            Positioned(
              left: 16,
              right: 16,
              bottom: 32,
              child: FilledButton(
                onPressed: _openLocationSettings,
                child: const Text('Buka Pengaturan Lokasi'),
              ),
            ),
          // Atribusi hanya tampil bila tile OSM dari paket offline sedang dipakai.
          if (_mapPackage != null)
            Positioned(
              left: 16,
              // Di layar Navigasi, 24 px bawah peta tertutup tepi sheet.
              bottom: widget.navigationMode ? 32 : 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.surface.withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  '© OpenStreetMap contributors',
                  style: TextStyle(color: AppColors.ink2, fontSize: 10),
                ),
              ),
            ),
          if (!widget.navigationMode)
            MapActions(gating: _gating, fixes: _service.fixStream),
          if (widget.routePoints.length >= 2 && !widget.navigationMode)
            OffRouteOverlay(
              fixes: _service.fixStream,
              routePoints: widget.routePoints,
            ),
        ],
      ),
    );
  }
}

class _IconButton extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  final double iconAngle; // radian, untuk jarum kompas
  final Color iconColor;

  const _IconButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.iconAngle = 0,
    this.iconColor = AppColors.ink,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: tooltip,
      child: Container(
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
          icon: Transform.rotate(
            angle: iconAngle,
            child: Icon(icon, color: iconColor),
          ),
        ),
      ),
    );
  }
}

class _CheckpointPin extends StatelessWidget {
  final String label;
  final bool isSummit;

  const _CheckpointPin({required this.label, required this.isSummit});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: isSummit ? AppColors.accent : AppColors.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: isSummit ? Colors.white : AppColors.primary,
              width: 1.5,
            ),
            boxShadow: AppShadows.card,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isSummit ? Icons.flag_rounded : Icons.place_rounded,
                size: 13,
                color: isSummit ? Colors.white : AppColors.primary,
              ),
              const SizedBox(width: 3),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.caption.copyWith(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: isSummit ? Colors.white : AppColors.ink,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Kerucut arah hadap di sekitar titik posisi, mengarah ke atas (utara)
/// sebelum diputar.
class _HeadingCone extends CustomPainter {
  const _HeadingCone();

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final rect = Rect.fromCircle(center: c, radius: size.width / 2);
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [
          AppColors.track.withValues(alpha: 0.55),
          AppColors.track.withValues(alpha: 0.0),
        ],
      ).createShader(rect);
    // Busur 60° berpusat ke atas (-90° di sistem sudut Flutter).
    const sweep = math.pi / 3;
    canvas.drawArc(rect, -math.pi / 2 - sweep / 2, sweep, true, paint);
  }

  @override
  bool shouldRepaint(_HeadingCone oldDelegate) => false;
}
