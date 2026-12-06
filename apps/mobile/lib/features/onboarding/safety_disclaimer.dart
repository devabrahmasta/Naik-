import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/widgets/confirm_sheet.dart';

/// Penyimpanan status apakah peringatan alat bantu sudah ditampilkan (PRD Security).
class FileDisclaimerStorage {
  final Future<Directory> Function()? directoryProvider;

  const FileDisclaimerStorage({this.directoryProvider});

  Future<File> _markerFile() async {
    final dir = await (directoryProvider ?? getApplicationSupportDirectory)();
    return File('${dir.path}${Platform.pathSeparator}disclaimer_seen.txt');
  }

  Future<bool> hasSeen() async {
    try {
      final file = await _markerFile();
      return await file.exists();
    } on MissingPluginException {
      // Lingkungan widget test tanpa plugin penyimpanan: lewati otomatis.
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> markSeen() async {
    try {
      final file = await _markerFile();
      await file.parent.create(recursive: true);
      await file.writeAsString('seen');
    } catch (_) {
      // Abaikan jika penyimpanan tidak tersedia di lingkungan tes.
    }
  }
}

/// Menampilkan peringatan satu kali di awal bahwa HikeNav adalah alat bantu
/// navigasi (PRD Security & Privacy).
Future<void> showSafetyDisclaimerIfNeeded(
  BuildContext context, {
  Future<bool> Function()? hasSeen,
  Future<void> Function()? markSeen,
}) async {
  final storage = const FileDisclaimerStorage();
  final seen = await (hasSeen ?? storage.hasSeen)();
  if (seen || !context.mounted) return;

  await showInfoSheet(
    context,
    icon: Icons.health_and_safety_outlined,
    title: 'Alat bantu navigasi',
    message:
        'HikeNav adalah alat bantu navigasi berbasis GPS dan data offline. '
        'Tetap bawa peta cetak serta kompas fisik, dan utamakan keselamatan '
        'di lapangan.',
  );

  await (markSeen ?? storage.markSeen)();
}
