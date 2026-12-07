import 'dart:async';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:geo_core/geo_core.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/database/sqlite_app_database.dart';
import '../../core/platform/gnss_channel.dart';
import '../../core/simulation/sim_joystick.dart';
import '../../core/simulation/simulation.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/confirm_sheet.dart';
import '../route/catalog.dart';
import '../gnss/gnss_service.dart';
import '../gnss/widgets/compass_widget.dart';
import '../tracking/session_assets.dart';
import '../tracking/summary_screen.dart';
import '../map/map_screen.dart';
import '../map/offline_package.dart';
import '../route/fix_log_recorder.dart';
import '../route/off_route_overlay.dart';
import '../tracking/tracking_controller.dart';
import '../tracking/tracking_controls_sheet.dart';
import '../tracking/tracking_models.dart';
import '../tracking/tracking_storage.dart';
import '../waypoint/mark_waypoint_button.dart';
import '../waypoint/waypoint_list_screen.dart';
import '../waypoint/waypoint_store.dart';
import 'descent_trail_picker_sheet.dart';
import 'hike_route_plan.dart';

/// Lokasi map.mbtiles paket jalur ini bila sudah diunduh (US-02, US-03).
Future<String?> offlineMapPath(Trail? trail) async {
  if (trail == null || !trail.packageAvailable) return null;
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

/// Layar 07 Navigasi. Peta bersih, satu pil status di atas, dan sheet yang
/// bisa ditarik: versi kecil berisi 3 angka + [Jeda][Tandai titik]; ditarik ke
/// atas berisi kompas dan alat (titik tersimpan, impor GPX, log & ekspor).
class NavigationScreen extends StatefulWidget {
  final String routeName;
  final List<GeoPoint> routePoints;
  final Trail? trail;
  final Trail? descentTrail;
  final GnssService? gnssService; // diisi di tes
  final TrackingStorage? storage; // diisi di tes
  final bool manageService; // false di tes (tanpa platform channel)
  final bool recordLog; // false di tes (tanpa SQLite)
  final Future<String?> Function(Trail? trail) findMap;

  const NavigationScreen({
    super.key,
    required this.routeName,
    this.routePoints = const [],
    this.trail,
    this.descentTrail,
    this.gnssService,
    this.storage,
    this.manageService = true,
    this.recordLog = true,
    this.findMap = offlineMapPath,
  });

  @override
  State<NavigationScreen> createState() => _NavigationScreenState();
}

class _NavigationScreenState extends State<NavigationScreen> {
  static const _minSheet = 0.32;
  static const _minSheetWithBatteryBanner = 0.43;

  late final bool _simulating;
  late final List<GeoPoint> _route;
  HikePlanController? _hikePlan;
  SimulatedJoystickGnss? _joystick;
  late final GnssService _service;
  late final bool _ownsService;
  late final TrackingController _controller;
  late final Future<String?> _mapPath;
  Future<void>? _simSrtmReady;
  // Tinggi isi sheet; sheet tidak boleh ditarik lebih tinggi dari isinya.
  final GlobalKey _sheetContentKey = GlobalKey();
  double _maxSheet = 0.85;

  void _fitSheetToContent(double screenHeight) {
    final box =
        _sheetContentKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final fit = (box.size.height / screenHeight).clamp(_minSheet, 0.85);
    if ((fit - _maxSheet).abs() > 0.005) setState(() => _maxSheet = fit);
  }

  final DraggableScrollableController _sheetController =
      DraggableScrollableController();
  late final FixGating _gating; // posisi untuk Tandai titik
  final FixLogRecorder _recorder = FixLogRecorder(appDatabase);
  StreamSubscription<GnssFix>? _fixSub;

  GnssFix? _lastFix;
  bool? _offline; // null = belum diketahui
  NavigationState? _nav; // dari OffRouteOverlay, untuk panah kompas
  bool _lowBatteryVisible = false;

  @override
  void initState() {
    super.initState();
    _simulating = simulationMode.value && widget.gnssService == null;
    _gating = createHikeGating(simulating: _simulating);
    // Rute selalu dari GPX (PRD: GPX-only).
    _route = widget.routePoints.isNotEmpty
        ? widget.routePoints
        : (widget.trail?.points ?? const []);
    if (_route.length >= 2) {
      _hikePlan = HikePlanController(
        ascentPoints: _route,
        ascentCheckpoints: widget.trail?.checkpoints ?? const [],
        summitPoint: widget.trail?.summitPoint,
        descentTrail: widget.descentTrail,
      );
    }
    _ownsService = widget.gnssService == null;
    if (_simulating && _route.length >= 2) {
      final elePoints = [..._route, ...?_hikePlan?.descentPoints];
      _joystick = SimulatedJoystickGnss(elePoints);
      _simSrtmReady = findOfflineAssetsForPoints(_route).then((assets) {
        if (assets.srtm != null) {
          _joystick?.setElevationProvider(assets.srtm);
        }
      });
    }
    _service =
        widget.gnssService ??
        (_joystick != null
            ? simulatedGnss(_joystick!)
            : GnssService(mode: GnssSourceMode.hardware));
    _controller = TrackingController(
      gnssService: _service,
      storage: widget.storage,
      gating: createHikeGating(simulating: _simulating),
      manageServiceLifecycle: widget.manageService && !_simulating,
    );
    _fixSub = _service.fixStream.listen((fix) {
      _gating.evaluate(fix);
      _hikePlan?.onFix(fix);
      if (mounted) setState(() => _lastFix = fix);
    });
    if (widget.recordLog) {
      _recorder.start(_service.fixStream); // log US-10 ke SQLite
      waypointStore.load();
    }
    _mapPath = widget.findMap(widget.trail);
    _mapPath.then((p) {
      if (mounted) setState(() => _offline = p != null);
    });
    _startRecording();
  }

  /// "Mulai pendakian" di layar 06 langsung memulai rekaman, kecuali ada
  /// rekaman lama yang bisa dilanjutkan (sheet menawarkan pilihannya).
  Future<void> _startRecording() async {
    if (_simSrtmReady != null) await _simSrtmReady;
    if (!mounted) return;
    final old = await _controller.checkRecoverableSession();
    if (!mounted) return;
    if (old == null) {
      await _controller.startRecording(routeName: widget.routeName);
    } else {
      // Rekaman lama tidak dibuang: dilanjutkan, atau disimpan ke Riwayat.
      final resume = await showConfirmSheet(
        context,
        icon: Icons.history_rounded,
        title: 'Ada rekaman yang belum diakhiri',
        message:
            '${old.routeName ?? 'Tanpa nama jalur'} · '
            '${TrackingControlsSheet.formatDistance(old.distanceMeters)}. '
            'Lanjutkan rekaman itu, atau mulai baru (rekaman lama disimpan ke Riwayat).',
        cancelLabel: 'Mulai baru',
        confirmLabel: 'Lanjutkan',
      );
      await _controller.resumeRecoveredSession();
      if (!resume) {
        await _controller.stopRecording();
        await _controller.startRecording(routeName: widget.routeName);
      }
    }
    if (_simulating) {
      // Perekam tidak menyalakan GPS saat simulasi, jadi dimulai di sini.
      await startSimulationSensors();
      await _service.start();
    }
  }

  @override
  void dispose() {
    _fixSub?.cancel();
    _recorder.stop();
    _sheetController.dispose();
    _controller.dispose();
    if (_simulating) stopSimulationSensors();
    _joystick?.dispose();
    _hikePlan?.dispose();
    if (_ownsService) _service.dispose();
    super.dispose();
  }

  Future<void> _changeDescentTrail() async {
    final plan = _hikePlan;
    final ascentTrail = widget.trail;
    if (plan == null || !plan.canChangeDescentTrail || ascentTrail == null) {
      return;
    }
    final mountainTrails =
        catalog.mountainNamed(ascentTrail.mountainName)?.trails ??
        [ascentTrail];
    final res = await showDescentTrailPicker(
      context,
      ascentTrail: ascentTrail,
      selectedDescent: plan.descentTrail,
      mountainTrails: mountainTrails,
    );
    if (!res.confirmed || !mounted) return;
    plan.setDescentTrail(res.descentTrail);
  }

  void _onLowBatteryVisibilityChanged(bool visible) {
    if (!mounted || _lowBatteryVisible == visible) return;
    setState(() => _lowBatteryVisible = visible);
    if (!_sheetController.isAttached) return;
    final target = visible ? _minSheetWithBatteryBanner : _minSheet;
    final current = _sheetController.size;
    if ((visible && current < target) || (!visible && current <= 0.41)) {
      _sheetController.animateTo(
        target,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    }
  }

  void _openSummary(TrackingSessionSnapshot session) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => SummaryScreen(session: session)),
    );
  }

  void _push(Widget screen) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _fitSheetToContent(height),
    );
    final top = MediaQuery.paddingOf(context).top;
    final offRoute = _nav?.isOffRoute ?? false;
    final minSheet = _lowBatteryVisible
        ? _minSheetWithBatteryBanner
        : _minSheet;
    return TrackingBackGuard(
      controller: _controller, // keluar lewat Kembali harus lewat Akhiri
      child: Scaffold(
        body: Stack(
          children: [
            // Area peta berhenti di atas sheet kecil, supaya tombol pusatkan,
            // banner, dan pil "Mengerti" tidak tertutup sheet.
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              bottom: height * minSheet - 24,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: FutureBuilder<String?>(
                      future: _simSrtmReady == null
                          ? _mapPath
                          : _simSrtmReady!.then((_) => _mapPath),
                      builder: (context, snap) {
                        if (snap.connectionState != ConnectionState.done) {
                          return const _MapLoading();
                        }
                        return ListenableBuilder(
                          listenable: Listenable.merge([
                            _controller,
                            ?_hikePlan,
                          ]),
                          builder: (context, _) {
                            final plan = _hikePlan;
                            final descent =
                                plan != null && !plan.isSameRouteRoundTrip
                                ? plan.descentPoints
                                : const <GeoPoint>[];
                            return OfflineMapScreen(
                              gnssService: _service,
                              routePoints: _route,
                              descentRoutePoints: descent,
                              recordedTrackPoints: [
                                for (final tp in _controller.trackPoints)
                                  tp.point,
                              ],
                              checkpoints: plan?.activeCheckpoints ?? const [],
                              summitPoint: plan?.summitPoint,
                              simulating: _simulating,
                              mbtilesPath: snap.data,
                              navigationMode: true,
                            );
                          },
                        );
                      },
                    ),
                  ),
                  if (_route.length >= 2)
                    Positioned.fill(
                      child: ListenableBuilder(
                        listenable: Listenable.merge([?_hikePlan]),
                        builder: (context, _) => OffRouteOverlay(
                          fixes: _service.fixStream,
                          routePoints: _hikePlan?.activeRoutePoints ?? _route,
                          topPadding: (_offline == false && _lastFix != null)
                              ? 108
                              : 72,
                          bottomPadding: 40, // di atas tepi sheet
                          understandLeftPadding: _joystick != null ? 160 : 16,
                          gatingVMax: _simulating ? 100.0 : 5.0,
                          onState: (s) {
                            if (mounted) setState(() => _nav = s);
                          },
                        ),
                      ),
                    ),
                  if (_joystick != null) ...[
                    const Positioned(
                      left: 16,
                      bottom: 192,
                      child: SimSpeedPill(),
                    ),
                    Positioned(
                      left: 16,
                      bottom: 56,
                      child: SimJoystick(onChanged: _joystick!.setDirection),
                    ),
                  ],
                ],
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              top: top + 12,
              child: _StatusBar(
                title: widget.routeName,
                fix: _lastFix,
                offline: _offline,
                simulating: _simulating,
              ),
            ),
            // PRD US-02: tanpa paket peta, posisi juga ditampilkan sebagai koordinat.
            if (_offline == false && _lastFix != null)
              Positioned(
                left: 74, // sejajar pil status, di kanan tombol kembali
                top: top + 68,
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
                  child: Text(
                    '${_lastFix!.latitude.toStringAsFixed(5)}, '
                    '${_lastFix!.longitude.toStringAsFixed(5)}',
                    style: AppTypography.caption,
                  ),
                ),
              ),
            DraggableScrollableSheet(
              controller: _sheetController,
              initialChildSize: minSheet,
              minChildSize: minSheet,
              maxChildSize: _maxSheet < minSheet ? minSheet : _maxSheet,
              snap: true,
              builder: (context, scroll) => SingleChildScrollView(
                controller: scroll,
                child: TrackingControlsSheet(
                  key: _sheetContentKey,
                  controller: _controller,
                  routeName: widget.routeName,
                  markAction: MarkWaypointButton(gating: _gating),
                  targetSlot: _hikePlan == null
                      ? null
                      : ListenableBuilder(
                          listenable: _hikePlan!,
                          builder: (context, _) => _HikeTargetBar(
                            plan: _hikePlan!,
                            onChangeDescent: widget.trail == null
                                ? null
                                : _changeDescentTrail,
                          ),
                        ),
                  onLowBatteryVisibilityChanged: _onLowBatteryVisibilityChanged,
                  compassSlot: StreamBuilder<CompassReading>(
                    stream: _service.compassReadingStream,
                    initialData: _service.latestCompassReading,
                    builder: (context, snap) => CompassCard(
                      reading: snap.data,
                      dialSize: 140,
                      isOffRoute: offRoute,
                      targetBearingDegrees: offRoute
                          ? _nav?.distance?.bearing
                          : null,
                      targetDistanceMeters: offRoute
                          ? _nav?.distance?.meters
                          : null,
                    ),
                  ),
                  extraSlot: ListenableBuilder(
                    listenable: Listenable.merge([?_hikePlan]),
                    builder: (context, _) => _Tools(
                      onWaypoints: () =>
                          _push(WaypointListScreen(fixes: _service.fixStream)),
                      onMarkSummit:
                          _hikePlan != null &&
                              _hikePlan!.phase == HikePhase.ascending
                          ? _hikePlan!.markAtSummitManually
                          : null,
                    ),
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

/// Satu pil di atas peta: kembali, nama jalur, dan status GPS/peta/simulasi.
class _StatusBar extends StatelessWidget {
  final String title;
  final GnssFix? fix;
  final bool? offline;
  final bool simulating;

  const _StatusBar({
    required this.title,
    required this.fix,
    required this.offline,
    required this.simulating,
  });

  @override
  Widget build(BuildContext context) {
    final f = fix;
    final (gps, good) = f == null
        ? ('Mencari satelit…', false)
        : f.accuracy > 30
        ? ('Sinyal lemah ${f.accuracy.round()} m', false)
        : ('GPS ${f.accuracy.round()} m', true);
    final parts = [
      gps,
      if (offline == false) 'Tanpa peta',
      if (simulating) 'Simulasi',
    ];
    return Row(
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: const BoxDecoration(
            color: AppColors.surface,
            shape: BoxShape.circle,
            boxShadow: AppShadows.float,
          ),
          child: IconButton(
            tooltip: 'Kembali',
            icon: const Icon(Icons.arrow_back_rounded, color: AppColors.ink),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(999),
              boxShadow: AppShadows.float,
            ),
            child: Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: good ? AppColors.primary : AppColors.accent,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: AppTypography.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        parts.join(' · '),
                        style: AppTypography.caption,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Alat yang jarang dipakai saat berjalan, disembunyikan di sheet atas.
class _Tools extends StatelessWidget {
  final VoidCallback onWaypoints;
  final VoidCallback? onMarkSummit;

  const _Tools({required this.onWaypoints, this.onMarkSummit});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          if (onMarkSummit != null) ...[
            ListTile(
              leading: const Icon(
                Icons.flag_rounded,
                color: AppColors.primaryText,
              ),
              title: const Text('Tiba di puncak', style: AppTypography.body),
              subtitle: const Text(
                'Tandai sudah di puncak untuk memulai navigasi jalur turun.',
                style: AppTypography.caption,
              ),
              trailing: const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.ink2,
              ),
              onTap: onMarkSummit,
            ),
            const Divider(height: 1),
          ],
          ListTile(
            leading: const Icon(
              Icons.bookmark_border_rounded,
              color: AppColors.primaryText,
            ),
            title: const Text('Titik tersimpan', style: AppTypography.body),
            // Menjelaskan tombol "Tandai titik" di atas.
            subtitle: const Text(
              'Lokasi yang kamu simpan dengan "Tandai titik", mis. pos, '
              'sumber air, atau persimpangan. Bisa dicari lagi tanpa sinyal.',
              style: AppTypography.caption,
            ),
            trailing: const Icon(
              Icons.chevron_right_rounded,
              color: AppColors.ink2,
            ),
            onTap: onWaypoints,
          ),
        ],
      ),
    );
  }
}

class _HikeTargetBar extends StatelessWidget {
  final HikePlanController plan;
  final VoidCallback? onChangeDescent;

  const _HikeTargetBar({required this.plan, this.onChangeDescent});

  static String _fmt(double meters) {
    if (meters >= 1000) {
      return '${(meters / 1000).toStringAsFixed(2).replaceAll('.', ',')} km';
    }
    return '${meters.round()} m';
  }

  @override
  Widget build(BuildContext context) {
    final progress = plan.currentProgress;
    final nextCp = progress?.nextCheckpoint;
    final String targetLabel;
    if (plan.phase == HikePhase.atSummit) {
      targetLabel = 'Di puncak';
    } else if (plan.phase == HikePhase.descending) {
      final rem = progress?.remainingToSummitMeters ?? 0;
      final pct = (plan.descentProgress * 100).round();
      targetLabel = 'Turun $pct% · Basecamp ${_fmt(rem)} lagi';
    } else {
      final rem = progress?.remainingToSummitMeters;
      targetLabel = rem == null
          ? 'Menuju puncak'
          : 'Puncak · ${_fmt(rem)} lagi';
    }

    final descentName = plan.isSameRouteRoundTrip
        ? 'PP'
        : plan.descentTrail!.name;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (nextCp != null)
                  Text(
                    nextCp.reached
                        ? 'Tiba di ${nextCp.name}'
                        : '${nextCp.name} · ${_fmt(nextCp.remainingMeters)} lagi',
                    style: AppTypography.label.copyWith(
                      color: AppColors.primaryText,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                Text(
                  targetLabel,
                  style: nextCp == null
                      ? AppTypography.label
                      : AppTypography.caption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          // Tombol hilang otomatis saat jalur turun terkunci (>= 10%),
          // dan muncul kembali bila pendaki kembali ke area puncak.
          if (plan.canChangeDescentTrail && onChangeDescent != null)
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 170),
              child: Material(
                color: AppColors.tonal,
                borderRadius: BorderRadius.circular(999),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onChangeDescent,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.swap_calls_rounded,
                          size: 16,
                          color: AppColors.primaryText,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            'Turun: $descentName',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.caption.copyWith(
                              fontWeight: FontWeight.w700,
                              color: AppColors.primaryText,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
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
