// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../route/export_screen.dart';
import '../../core/widgets/hike_widgets.dart';
import '../tracking/tracking_controls_sheet.dart';
import '../tracking/tracking_models.dart';
import '../tracking/tracking_storage.dart';
import 'summary_screen.dart';

Future<List<TrackingSessionSnapshot>> loadSavedHikes() =>
    FileTrackingStorage().loadCompletedSessions();

/// Layar 11 Riwayat: kartu foto per pendakian, ketuk untuk membuka Ringkasan.
class HistoryScreen extends StatefulWidget {
  final Future<List<TrackingSessionSnapshot>> Function() load;

  const HistoryScreen({super.key, this.load = loadSavedHikes});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  late Future<List<TrackingSessionSnapshot>> _hikes = _load();

  Future<List<TrackingSessionSnapshot>> _load() async {
    try {
      final list = await widget.load();
      // Urutan berkas di folder tidak pasti, jadi diurutkan menurut waktu.
      return [...list]..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    } catch (_) {
      return []; // penyimpanan belum ada
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: () async {
          setState(() => _hikes = _load());
          await _hikes;
        },
        child: FutureBuilder<List<TrackingSessionSnapshot>>(
          future: _hikes,
          builder: (context, snap) {
            final hikes = snap.data ?? [];
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text('Riwayat', style: AppTypography.title),
                    ),
                    // US-10: log fix dan ekspor GPX/CSV ada di sini, bukan
                    // di layar navigasi.
                    TextButton.icon(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const ExportScreen(),
                        ),
                      ),
                      icon: const Icon(Icons.ios_share_rounded),
                      label: const Text('Log & ekspor'),
                    ),
                  ],
                ),
                const Text(
                  'Pendakian yang sudah direkam',
                  style: AppTypography.caption,
                ),
                const SizedBox(height: 16),
                if (snap.connectionState != ConnectionState.done)
                  const Padding(
                    padding: EdgeInsets.only(top: 48),
                    child: Column(
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 12),
                        Text('Memuat riwayat…', style: AppTypography.label),
                      ],
                    ),
                  ),
                if (snap.connectionState == ConnectionState.done &&
                    hikes.isEmpty)
                  const Text(
                    'Belum ada pendakian. Rekaman muncul di sini setelah Anda menekan Akhiri.',
                    style: AppTypography.body,
                  ),
                for (final hike in hikes) _HikeCard(hike: hike),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _HikeCard extends StatelessWidget {
  final TrackingSessionSnapshot hike;

  const _HikeCard({required this.hike});

  @override
  Widget build(BuildContext context) {
    final t = hike.startedAt;
    final end = hike.endedAt ?? t;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => SummaryScreen(session: hike)),
        ),
        child: Stack(
          children: [
            const PhotoBox(
              photo: 'merbabu-green.jpg',
              height: 140,
              width: double.infinity,
              radius: 24,
            ),
            Positioned(
              left: 12,
              top: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  formatDateTime(t),
                  style: AppTypography.caption.copyWith(color: AppColors.ink),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: const BoxDecoration(
                  borderRadius: BorderRadius.vertical(
                    bottom: Radius.circular(24),
                  ),
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [Color(0xB3000000), Color(0x00000000)],
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hike.routeName ?? 'Tanpa nama jalur',
                      style: AppTypography.headline.copyWith(
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      '${TrackingControlsSheet.formatDistance(hike.distanceMeters)} · '
                      '${TrackingControlsSheet.formatDuration(hike.movingDurationAt(end))}',
                      style: AppTypography.caption.copyWith(
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
