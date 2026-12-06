import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
// Diberi awalan geo karena Flutter juga punya kelas bernama Route.
import 'package:geo_core/geo_core.dart' as geo;

import '../../core/notifications/alert_service.dart';
import '../../core/notifications/device_alert_service.dart';
import 'off_route_banner.dart';

/// Lapisan di atas peta: dengarkan fix -> NavigationMonitor -> banner + alarm.
/// Cukup ditaruh sebagai anak terakhir di Stack layar peta.
class OffRouteOverlay extends StatefulWidget {
  final Stream<geo.GnssFix> fixes;
  final List<geo.GeoPoint> routePoints; // minimal 2 titik
  final AlertService? alerts; // null = getar + notifikasi sungguhan
  final double topPadding; // jarak banner dari atas (di bawah bilah status)
  final double bottomPadding; // jarak pil Mengerti dari bawah
  final double understandLeftPadding;
  final double gatingVMax;
  final ValueChanged<geo.NavigationState>? onState; // untuk panah kompas

  const OffRouteOverlay({
    super.key,
    required this.fixes,
    required this.routePoints,
    this.alerts,
    this.topPadding = 8,
    this.bottomPadding = 16,
    this.understandLeftPadding = 16,
    this.gatingVMax = 5.0,
    this.onState,
  });

  @override
  State<OffRouteOverlay> createState() => _OffRouteOverlayState();
}

class _OffRouteOverlayState extends State<OffRouteOverlay> {
  late geo.NavigationMonitor _monitor;
  late final AlertService _alerts;
  StreamSubscription<geo.GnssFix>? _subscription;

  bool _isOffRoute = false;
  bool _isWeakSignal = false;
  double _meters = 0; // jarak terakhir yang diketahui
  bool _understood = false; // pil Mengerti ditekan

  @override
  void initState() {
    super.initState();
    _monitor = geo.NavigationMonitor(
      geo.Route(null, [widget.routePoints]),
      gating: geo.FixGating(vMax: widget.gatingVMax),
    );
    _alerts = widget.alerts ?? DeviceAlertService();
    _subscription = widget.fixes.listen(_onFix);
  }

  @override
  void didUpdateWidget(covariant OffRouteOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.routePoints, widget.routePoints) ||
        oldWidget.gatingVMax != widget.gatingVMax) {
      _monitor = geo.NavigationMonitor(
        geo.Route(null, [widget.routePoints]),
        gating: geo.FixGating(vMax: widget.gatingVMax),
      );
      _isOffRoute = false;
      _isWeakSignal = false;
      _understood = false;
    }
  }

  void _onFix(geo.GnssFix fix) {
    final state = _monitor.onFix(fix);
    widget.onState?.call(state);
    final wasOffRoute = _isOffRoute;

    if (state.distance != null) _meters = state.distance!.meters;

    if (state.shouldAlarm) {
      _understood = false; // alarm baru: banner tampil lagi
      _alerts.triggerOffRouteAlert(
        distanceMeters: _meters,
        bearingDegrees: state.distance!.bearing,
      );
    }
    if (wasOffRoute && !state.isOffRoute) {
      _alerts.dismissOffRouteAlert(); // sudah kembali ke jalur
    }

    if (!mounted) return;
    setState(() {
      _isOffRoute = state.isOffRoute;
      _isWeakSignal = state.isWeakSignal;
    });
  }

  void _onUnderstood() {
    _alerts.dismissOffRouteAlert();
    setState(() => _understood = true);
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final showOffRoute = _isOffRoute && !_understood;
    final showWeakSignal = _isWeakSignal && !showOffRoute;

    Widget banner = const SizedBox.shrink();
    if (showOffRoute) {
      banner = OffRouteBanner.offRoute(_meters);
    } else if (showWeakSignal) {
      banner = OffRouteBanner.weakSignal();
    }

    return Stack(
      children: [
        Positioned(
          left: 16,
          right: 16,
          top: 0,
          child: SafeArea(
            child: Padding(
              padding: EdgeInsets.only(top: widget.topPadding),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                reverseDuration: const Duration(milliseconds: 130),
                child: banner,
              ),
            ),
          ),
        ),
        if (showOffRoute)
          Positioned(
            left: widget.understandLeftPadding,
            right: 16,
            bottom: 0,
            child: SafeArea(
              child: Padding(
                padding: EdgeInsets.only(bottom: widget.bottomPadding),
                child: UnderstoodPill(onPressed: _onUnderstood),
              ),
            ),
          ),
      ],
    );
  }
}
