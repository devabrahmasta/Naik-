import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:hikenav_mobile/core/platform/gnss_channel.dart';
import 'package:hikenav_mobile/core/theme/app_theme.dart';
import 'package:hikenav_mobile/core/widgets/confirm_sheet.dart';

import 'low_battery_banner.dart';
import 'tracking_controller.dart';
import 'tracking_models.dart';

/// Pembungkus navigasi yang menjaga perekaman agar tidak berhenti mendadak
/// ketika tombol Back ditekan saat sesi pendakian masih aktif (US-04 UX).
class TrackingBackGuard extends StatelessWidget {
  final TrackingController controller;
  final Widget child;
  final Future<void> Function(TrackingSessionSnapshot? completed)? onEnded;

  const TrackingBackGuard({
    super.key,
    required this.controller,
    required this.child,
    this.onEnded,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        return PopScope(
          canPop: !controller.isActive,
          onPopInvokedWithResult: (didPop, _) async {
            if (didPop || !controller.isActive) return;
            // Dua pilihan saja: rekaman jalan terus sampai diakhiri dengan sadar.
            final stop = await showConfirmSheet(
              context,
              icon: Icons.warning_amber_rounded,
              title: 'Akhiri rekaman?',
              message: 'Rekaman sedang berjalan. Keluar dari layar ini akan mengakhiri rekaman dan menyimpannya ke Riwayat.',
              cancelLabel: 'Lanjut mendaki',
              confirmLabel: 'Akhiri rekaman',
              danger: true,
            );
            if (!context.mounted || !stop) return;
            final completed = await controller.stopRecording();
            if (onEnded != null) {
              await onEnded!(completed);
            }
            if (context.mounted) {
              Navigator.of(context).pop();
            }
          },
          child: child,
        );
      },
    );
  }
}

/// Sheet kontrol & metrik perekaman jalur pendakian offline (US-04).
class TrackingControlsSheet extends StatefulWidget {
  final TrackingController controller;
  final String? routeName;
  final Widget? compassSlot;
  final Future<void> Function(TrackingSessionSnapshot completed)? onCompleted;

  /// Bila diisi (layar Navigasi): saat merekam tombolnya [Jeda][markAction],
  /// dan "Akhiri" baru muncul setelah dijeda agar tidak tertekan tak sengaja.
  final Widget? markAction;

  /// Isi ringkas di antara metrik dan tombol aksi (mis. jarak pos/puncak).
  final Widget? targetSlot;

  /// Isi tambahan di bagian bawah sheet (terlihat saat sheet ditarik ke atas).
  final Widget? extraSlot;

  /// Override pembacaan baterai untuk unit/widget test deterministik.
  final Future<BatteryState?> Function()? batteryReader;

  /// Override aliran perubahan baterai untuk unit/widget test deterministik.
  final Stream<BatteryState>? batteryStream;

  /// Dipanggil saat visibilitas banner baterai rendah berubah (mis. untuk menyesuaikan tinggi sheet).
  final ValueChanged<bool>? onLowBatteryVisibilityChanged;

  const TrackingControlsSheet({
    super.key,
    required this.controller,
    this.routeName,
    this.compassSlot,
    this.onCompleted,
    this.markAction,
    this.targetSlot,
    this.extraSlot,
    this.batteryReader,
    this.batteryStream,
    this.onLowBatteryVisibilityChanged,
  });

  static String formatDuration(Duration duration) {
    final totalSeconds = duration.inSeconds;
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:$mm:$ss';
    }
    return '$mm:$ss';
  }

  static String formatDistance(double meters) {
    if (meters >= 1000) {
      return '${(meters / 1000).toStringAsFixed(2)} km';
    }
    return '${meters.round()} m';
  }

  @override
  State<TrackingControlsSheet> createState() => _TrackingControlsSheetState();
}

class _TrackingControlsSheetState extends State<TrackingControlsSheet> {
  StreamSubscription<BatteryState>? _batterySub;
  BatteryState? _battery;
  bool _batteryBannerDismissed = false;
  bool? _lastNotifiedBannerVisible;

  @override
  void initState() {
    super.initState();
    _initBatteryMonitoring();
  }

  @override
  void didUpdateWidget(covariant TrackingControlsSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.batteryStream != widget.batteryStream ||
        oldWidget.batteryReader != widget.batteryReader) {
      unawaited(_batterySub?.cancel());
      _batterySub = null;
      _initBatteryMonitoring();
    }
  }

  @override
  void dispose() {
    unawaited(_batterySub?.cancel());
    super.dispose();
  }

  void _initBatteryMonitoring() {
    final reader = widget.batteryReader ?? GnssChannel.getBatteryState;
    reader().then((state) {
      if (!mounted || state == null) return;
      _applyBatteryState(state);
    }, onError: (Object _) {});

    final stream = widget.batteryStream ?? GnssChannel.batteryStream;
    _batterySub = stream.listen((state) {
      if (!mounted) return;
      _applyBatteryState(state);
    }, onError: (Object _) {});
  }

  void _applyBatteryState(BatteryState next) {
    setState(() {
      _battery = next;
      if (!next.isLow) {
        _batteryBannerDismissed = false;
      }
    });
  }

  void _notifyBannerVisibility(bool visible) {
    if (_lastNotifiedBannerVisible == visible) return;
    _lastNotifiedBannerVisible = visible;
    final callback = widget.onLowBatteryVisibilityChanged;
    if (callback == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) callback(visible);
    });
  }

  Future<void> _confirmAndStop(BuildContext context) async {
    final confirmed = await showConfirmSheet(
      context,
      icon: Icons.stop_circle_outlined,
      title: 'Akhiri rekaman jalur?',
      message: 'Jalur yang terekam disimpan sebagai riwayat pendakian.',
      confirmLabel: 'Akhiri',
      danger: true,
    );
    if (confirmed != true) return;
    final completed = await widget.controller.stopRecording();
    if (completed != null && widget.onCompleted != null) {
      await widget.onCompleted!(completed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final pendingRecovery = controller.pendingRecoverySession;
        final status = controller.status;
        final metrics = controller.metrics;
        final battery = _battery;
        final showLowBattery =
            controller.isActive &&
            battery != null &&
            battery.isLow &&
            !_batteryBannerDismissed;
        _notifyBannerVisibility(showLowBattery);

        return Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
          decoration: const BoxDecoration(
            color: AppColors.bg,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            boxShadow: AppShadows.float,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Pegangan: tanda sheet bisa ditarik ke atas.
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: AppColors.divider,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              if (showLowBattery) ...[
                LowBatteryBanner(
                  levelPercent: battery.levelPercent,
                  onDismiss: () {
                    setState(() => _batteryBannerDismissed = true);
                  },
                ),
                const SizedBox(height: 12),
              ],
              if (pendingRecovery != null && !controller.isActive) ...[
                _RecoveryBanner(
                  session: pendingRecovery,
                  onResume: controller.resumeRecoveredSession,
                  onDiscard: controller.discardRecoveredSession,
                ),
                const SizedBox(height: 12),
              ],
              // Sheet kecil (layar Navigasi): nama jalur sudah ada di pil atas,
              // jadi baris status hanya muncul saat dijeda.
              if (widget.markAction == null ||
                  status == TrackingStatus.paused) ...[
                _HeaderRow(
                  status: status,
                  routeName: widget.markAction != null
                      ? null
                      : widget.routeName,
                  showTitle: widget.markAction == null,
                ),
                const SizedBox(height: 12),
              ],
              widget.markAction != null
                  ? _CompactMetrics(metrics: metrics)
                  : _MetricRow(metrics: metrics),
              if (widget.targetSlot != null) ...[
                const SizedBox(height: 10),
                widget.targetSlot!,
              ],
              const SizedBox(height: 12),
              _ActionButtons(
                markAction: widget.markAction,
                status: status,
                onStart: () =>
                    controller.startRecording(routeName: widget.routeName),
                onPause: controller.pauseRecording,
                onResume: controller.resumeRecording,
                onStop: () => _confirmAndStop(context),
              ),
              if (widget.compassSlot != null) ...[
                const SizedBox(height: 16),
                widget.compassSlot!,
              ],
              if (widget.extraSlot != null) ...[
                const SizedBox(height: 12),
                widget.extraSlot!,
              ],
            ],
          ),
        );
      },
    );
  }
}

class _RecoveryBanner extends StatelessWidget {
  final TrackingSessionSnapshot session;
  final VoidCallback onResume;
  final VoidCallback onDiscard;

  const _RecoveryBanner({
    required this.session,
    required this.onResume,
    required this.onDiscard,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.warnBg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Rekaman sebelumnya masih tersimpan',
            style: AppTypography.label.copyWith(color: AppColors.accentText),
          ),
          const SizedBox(height: 4),
          Text(
            'Jarak ${TrackingControlsSheet.formatDistance(session.distanceMeters)} • '
            '${session.trackPoints.length} titik jejak',
            style: AppTypography.caption.copyWith(color: AppColors.ink),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                onPressed: onResume,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  minimumSize: const Size(0, 48),
                ),
                child: const Text('Lanjutkan rekaman'),
              ),
              OutlinedButton(
                onPressed: onDiscard,
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                child: const Text('Hapus'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeaderRow extends StatelessWidget {
  final TrackingStatus status;
  final String? routeName;
  final bool showTitle;

  const _HeaderRow({
    required this.status,
    this.routeName,
    this.showTitle = true,
  });

  @override
  Widget build(BuildContext context) {
    final (label, chipBg, chipFg) = switch (status) {
      TrackingStatus.recording => (
        'Merekam',
        AppColors.tonal,
        AppColors.primaryText,
      ),
      TrackingStatus.paused => (
        'Dijeda',
        AppColors.warnBg,
        AppColors.accentText,
      ),
      TrackingStatus.completed => (
        'Selesai',
        AppColors.tonal,
        AppColors.primaryText,
      ),
      TrackingStatus.idle => ('Siap rekam', AppColors.surface, AppColors.ink2),
    };

    return Row(
      children: [
        if (showTitle) ...[
          Expanded(
            child: Text(
              routeName ?? 'Rekam jalur pendakian',
              style: AppTypography.headline,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
        ],
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: chipBg,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            label,
            style: AppTypography.caption.copyWith(
              color: chipFg,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _MetricRow extends StatelessWidget {
  final TrackingMetrics metrics;

  const _MetricRow({required this.metrics});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _MetricCard(
            label: 'Durasi bergerak',
            value: TrackingControlsSheet.formatDuration(metrics.movingDuration),
            subtitle:
                'Total ${TrackingControlsSheet.formatDuration(metrics.totalDuration)}',
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _MetricCard(
            label: 'Jarak tempuh',
            value: TrackingControlsSheet.formatDistance(metrics.distanceMeters),
            subtitle: '+${metrics.totalAscentMeters.round()} m tanjakan',
          ),
        ),
      ],
    );
  }
}

class _MetricCard extends StatelessWidget {
  final String label;
  final String value;
  final String subtitle;

  const _MetricCard({
    required this.label,
    required this.value,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: AppShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppTypography.caption),
          const SizedBox(height: 4),
          Text(
            value,
            style: AppTypography.tabular(AppTypography.title),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: AppTypography.caption,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

/// Tiga angka sejajar tanpa kartu (waktu, jarak, naik) untuk sheet kecil.
class _CompactMetrics extends StatelessWidget {
  final TrackingMetrics metrics;

  const _CompactMetrics({required this.metrics});

  @override
  Widget build(BuildContext context) {
    Widget stat(String value, String label) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: AppTypography.tabular(AppTypography.title),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          Text(label, style: AppTypography.caption),
        ],
      ),
    );
    return Row(
      children: [
        stat(
          TrackingControlsSheet.formatDuration(metrics.movingDuration),
          'Waktu bergerak',
        ),
        stat(
          TrackingControlsSheet.formatDistance(metrics.distanceMeters),
          'Jarak',
        ),
        stat('+${metrics.totalAscentMeters.round()} m', 'Naik'),
      ],
    );
  }
}

class _ActionButtons extends StatelessWidget {
  final Widget? markAction;
  final TrackingStatus status;
  final VoidCallback onStart;
  final VoidCallback onPause;
  final VoidCallback onResume;
  final VoidCallback onStop;

  const _ActionButtons({
    this.markAction,
    required this.status,
    required this.onStart,
    required this.onPause,
    required this.onResume,
    required this.onStop,
  });

  @override
  Widget build(BuildContext context) {
    if (status == TrackingStatus.idle || status == TrackingStatus.completed) {
      return SizedBox(
        height: 52,
        child: FilledButton.icon(
          onPressed: onStart,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primary,
            shape: const StadiumBorder(),
          ),
          icon: const Icon(Icons.play_arrow_rounded),
          label: const Text('Mulai rekam jalur'),
        ),
      );
    }

    final isPaused = status == TrackingStatus.paused;
    if (markAction != null && !isPaused) {
      return Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 52,
              child: FilledButton.icon(
                onPressed: onPause,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.tonal,
                  foregroundColor: AppColors.primaryText,
                  shape: const StadiumBorder(),
                ),
                icon: const Icon(Icons.pause_rounded),
                label: const Text('Jeda'),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: markAction!),
        ],
      );
    }
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 52,
            child: FilledButton.icon(
              onPressed: isPaused ? onResume : onPause,
              style: FilledButton.styleFrom(
                backgroundColor: isPaused ? AppColors.primary : AppColors.tonal,
                foregroundColor: isPaused
                    ? Colors.white
                    : AppColors.primaryText,
                shape: const StadiumBorder(),
              ),
              icon: Icon(
                isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
              ),
              label: Text(isPaused ? 'Lanjut' : 'Jeda'),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: SizedBox(
            height: 52,
            child: FilledButton.icon(
              onPressed: onStop,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.danger,
                shape: const StadiumBorder(),
              ),
              icon: const Icon(Icons.stop_rounded),
              label: const Text('Akhiri'),
            ),
          ),
        ),
      ],
    );
  }
}
