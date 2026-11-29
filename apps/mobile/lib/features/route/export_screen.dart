import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:geo_core/geo_core.dart';

import '../../core/database/sqlite_app_database.dart';
import '../../core/theme/app_theme.dart';
import '../waypoint/waypoint_store.dart';

/// Menyimpan teks ke berkas lewat dialog "Simpan sebagai" Android.
/// Mengembalikan true bila pengguna jadi menyimpan.
Future<bool> saveTextFile(String fileName, String text) async {
  final uri = await FilePicker.saveFile(
    fileName: fileName,
    bytes: Uint8List.fromList(utf8.encode(text)),
    dialogTitle: 'Simpan $fileName',
  );
  return uri != null;
}

/// Layar "Log & ekspor" (US-10): jumlah data dan tombol ekspor CSV/GPX.
class ExportScreen extends StatefulWidget {
  final Future<List<LogRow>> Function()? loadLog; // null = dari database
  final WaypointStore? store;
  final Future<bool> Function(String fileName, String text) save;

  const ExportScreen({
    super.key,
    this.loadLog,
    this.store,
    this.save = saveTextFile,
  });

  @override
  State<ExportScreen> createState() => _ExportScreenState();
}

class _ExportScreenState extends State<ExportScreen> {
  late final Future<List<LogRow>> _log;

  @override
  void initState() {
    super.initState();
    _log = (widget.loadLog ?? appDatabase.loadFixLog)();
  }

  Future<void> _export(String fileName, String text) async {
    final saved = await widget.save(fileName, text);
    if (!mounted || !saved) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('$fileName disimpan.')));
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store ?? waypointStore;
    return Scaffold(
      appBar: AppBar(title: const Text('Log & ekspor')),
      body: FutureBuilder<List<LogRow>>(
        future: _log,
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final log = snapshot.data!;
          final hasLog = log.isNotEmpty;
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.tonal,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${log.length} fix', style: AppTypography.title),
                      Text(
                        '${store.waypoints.value.length} titik',
                        style: AppTypography.headline,
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Tersimpan hanya di perangkat ini. CSV berisi semua fix, '
                        'GPX berisi jejak fix yang lolos.',
                        style: AppTypography.caption,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                if (!hasLog)
                  const Text(
                    'Belum ada log. Buka peta untuk mulai mencatat.',
                    style: AppTypography.body,
                  ),
                const Spacer(),
                _Pill(
                  label: 'Ekspor CSV',
                  onPressed: hasLog
                      ? () => _export('hikenav-log.csv', fixLogToCsv(log))
                      : null,
                ),
                const SizedBox(height: 12),
                _Pill(
                  label: 'Ekspor GPX',
                  onPressed: hasLog
                      ? () => _export(
                          'hikenav-jejak.gpx',
                          fixLogToGpx(log, 'Jejak HikeNav'),
                        )
                      : null,
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;

  const _Pill({required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(shape: const StadiumBorder()),
        child: Text(label),
      ),
    );
  }
}
