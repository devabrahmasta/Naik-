// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:hikenav_mobile/core/theme/app_theme.dart';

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
            final action = await showDialog<_BackAction>(
              context: context,
              builder: (dialogContext) {
                return AlertDialog(
                  title: const Text('Perekaman jalur aktif'),
                  content: const Text(
                    'Perekaman tetap berjalan di latar belakang bila Anda keluar tanpa mengakhirinya.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () =>
                          Navigator.of(dialogContext).pop(_BackAction.cancel),
                      child: const Text('Lanjut mendaki'),
                    ),
                    TextButton(
                      onPressed: () =>
                          Navigator.of(dialogContext).pop(_BackAction.keepRunning),
                      child: const Text('Tetap rekam & keluar'),
                    ),
                    FilledButton(
                      onPressed: () =>
                          Navigator.of(dialogContext).pop(_BackAction.stopAndExit),
                      child: const Text('Akhiri rekaman'),
                    ),
                  ],
                );
              },
            );

            if (!context.mounted || action == null || action == _BackAction.cancel) {
              return;
            }
            if (action == _BackAction.stopAndExit) {
              final completed = await controller.stopRecording();
              if (onEnded != null) {
                await onEnded!(completed);
              }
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

enum _BackAction { cancel, keepRunning, stopAndExit }

/// Sheet kontrol & metrik perekaman jalur pendakian offline (US-04).
class TrackingControlsSheet extends StatelessWidget {
  final TrackingController controller;
  final String? routeName;
  final Widget? compassSlot;
  final Future<void> Function(TrackingSessionSnapshot completed)? onCompleted;

  const TrackingControlsSheet({
    super.key,
    required this.controller,
    this.routeName,
    this.compassSlot,
    this.onCompleted,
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

  Future<void> _confirmAndStop(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Akhiri rekaman jalur?'),
          content: const Text(
            'Jalur yang terekam akan disimpan sebagai riwayat pendakian.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Akhiri'),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;
    final completed = await controller.stopRecording();
    if (completed != null && onCompleted != null) {
      await onCompleted!(completed);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final pendingRecovery = controller.pendingRecoverySession;
        final status = controller.status;
        final metrics = controller.metrics;

        return Container(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
          decoration: const BoxDecoration(
            color: AppColors.bg,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            boxShadow: AppShadows.float,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (pendingRecovery != null && !controller.isActive) ...[
                _RecoveryBanner(
                  session: pendingRecovery,
                  onResume: controller.resumeRecoveredSession,
                  onDiscard: controller.discardRecoveredSession,
                ),
                const SizedBox(height: 12),
              ],
              _HeaderRow(status: status, routeName: routeName),
              const SizedBox(height: 12),
              _MetricRow(metrics: metrics),
              if (compassSlot != null) ...[
                const SizedBox(height: 12),
                compassSlot!,
              ],
              const SizedBox(height: 16),
              _ActionButtons(
                status: status,
                onStart: () => controller.startRecording(routeName: routeName),
                onPause: controller.pauseRecording,
                onResume: controller.resumeRecording,
                onStop: () => _confirmAndStop(context),
              ),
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
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                ),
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

  const _HeaderRow({required this.status, this.routeName});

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
        Expanded(
          child: Text(
            routeName ?? 'Rekam jalur pendakian',
            style: AppTypography.headline,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 8),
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

class _ActionButtons extends StatelessWidget {
  final TrackingStatus status;
  final VoidCallback onStart;
  final VoidCallback onPause;
  final VoidCallback onResume;
  final VoidCallback onStop;

  const _ActionButtons({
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
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 52,
            child: FilledButton.icon(
              onPressed: isPaused ? onResume : onPause,
              style: FilledButton.styleFrom(
                backgroundColor: isPaused ? AppColors.primary : AppColors.tonal,
                foregroundColor: isPaused ? Colors.white : AppColors.primaryText,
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
                backgroundColor: AppColors.accent,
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
