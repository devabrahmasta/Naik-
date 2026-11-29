import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:geo_core/geo_core.dart';

import '../../core/theme/app_theme.dart';
import 'waypoint_store.dart';

/// Daftar titik dengan jarak dan arah dari posisi sekarang (US-07).
class WaypointListScreen extends StatefulWidget {
  final Stream<GnssFix> fixes;
  final WaypointStore? store;

  const WaypointListScreen({super.key, required this.fixes, this.store});

  @override
  State<WaypointListScreen> createState() => _WaypointListScreenState();
}

class _WaypointListScreenState extends State<WaypointListScreen> {
  StreamSubscription<GnssFix>? _subscription;
  GnssFix? _position;

  @override
  void initState() {
    super.initState();
    _subscription = widget.fixes.listen((fix) {
      if (!mounted) return;
      setState(() => _position = fix);
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  String _distanceText(Waypoint wp) {
    final p = _position;
    if (p == null) return 'Menunggu posisi GPS';
    final d = distanceToWaypoint(p.latitude, p.longitude, wp);
    // Arah dalam derajat, sama dengan panah kompas di Figma.
    return '${d.meters.round()} m · ${d.bearing.round()}°';
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store ?? waypointStore;
    return Scaffold(
      appBar: AppBar(title: const Text('Titik tersimpan')),
      body: ValueListenableBuilder<List<Waypoint>>(
        valueListenable: store.waypoints,
        builder: (context, list, _) {
          if (list.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Belum ada titik. Ketuk "Tandai titik" saat mendaki.',
                  textAlign: TextAlign.center,
                  style: AppTypography.body,
                ),
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: list.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (context, i) {
              final wp = list[i];
              return Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: AppShadows.card,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: const BoxDecoration(
                        color: AppColors.tonal,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.flag_rounded,
                        color: AppColors.primaryText,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(wp.name, style: AppTypography.headline),
                          Text(_distanceText(wp), style: AppTypography.caption),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
