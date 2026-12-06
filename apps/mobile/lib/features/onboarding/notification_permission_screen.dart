import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/platform/gnss_channel.dart';
import '../../core/theme/app_theme.dart';
import 'onboarding_progress.dart';

/// Langkah 1 dari 2: izin notifikasi. Perekaman pendakian berjalan sebagai
/// foreground service, dan notifikasinya perlu izin ini (Android 13+).
/// Aplikasi baru lanjut ke langkah lokasi setelah izin diberikan.
class NotificationPermissionScreen extends StatefulWidget {
  final VoidCallback onGranted;

  /// Diganti di tes supaya tidak memakai platform channel.
  final Future<bool> Function() requestPermission;
  final Future<bool> Function() checkGranted;
  final Future<bool> Function() openSettings;

  const NotificationPermissionScreen({
    super.key,
    required this.onGranted,
    this.requestPermission = GnssChannel.requestNotificationPermission,
    this.checkGranted = checkNotificationGranted,
    this.openSettings = GnssChannel.openAppSettings,
  });

  @override
  State<NotificationPermissionScreen> createState() =>
      _NotificationPermissionScreenState();
}

/// true bila izin notifikasi sudah ada (atau tidak diperlukan, Android 12-).
Future<bool> checkNotificationGranted() async {
  try {
    final state = await GnssChannel.getGnssState();
    return state?.hasNotificationPermission ?? true;
  } catch (_) {
    return true; // tanpa platform channel (tes): jangan menahan pengguna
  }
}

class _NotificationPermissionScreenState
    extends State<NotificationPermissionScreen>
    with WidgetsBindingObserver {
  bool _denied = false; // sudah ditolak, tawarkan buka pengaturan
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Pengguna mungkin baru mengizinkan lewat Pengaturan: periksa lagi.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _denied) _recheck();
  }

  Future<void> _recheck() async {
    if (await widget.checkGranted() && mounted) widget.onGranted();
  }

  Future<void> _allow() async {
    setState(() => _busy = true);
    final granted = await widget.requestPermission();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _denied = !granted;
    });
    if (granted) widget.onGranted();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          child: Column(
            children: [
              const OnboardingProgress(step: 1),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          height: 240,
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: AppColors.tonal,
                            borderRadius: BorderRadius.circular(28),
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            _denied
                                ? Icons.notifications_off_rounded
                                : Icons.notifications_active_rounded,
                            size: 84,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          _denied
                              ? 'Notifikasi diperlukan'
                              : 'Izinkan notifikasi',
                          style: AppTypography.title,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _denied
                              ? 'Tanpa izin ini rekaman pendakian tidak bisa '
                                    'berjalan di latar belakang. Aktifkan '
                                    'notifikasi lewat Pengaturan Aplikasi.'
                              : 'Saat merekam, HikeNav menampilkan notifikasi '
                                    'agar rekaman tetap berjalan ketika layar '
                                    'mati, dan untuk peringatan keluar jalur '
                                    'serta baterai rendah.',
                          style: AppTypography.body,
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              // Tombol aksi selalu di bawah layar.
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _busy ? null : _allow,
                  icon: const Icon(Icons.notifications_rounded),
                  label: const Text('Izinkan Notifikasi'),
                ),
              ),
              if (_denied) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: widget.openSettings,
                    icon: const Icon(Icons.settings_rounded),
                    label: const Text('Buka Pengaturan Aplikasi'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
