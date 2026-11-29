import 'dart:convert';

import 'package:file_picker/file_picker.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:geo_core/geo_core.dart';

/// Membaca teks GPX (US-05). Rute valid diteruskan ke [onRoute];
/// galat ditampilkan sebagai pesan dari GpxError.
void openGpxText(
  BuildContext context,
  String text,
  void Function(List<GeoPoint> points) onRoute,
) {
  switch (parseGpx(text)) {
    case GpxOk(:final route):
      // shortcut: semua segmen digabung jadi satu garis karena layar peta
      // hanya menerima satu daftar titik; ubah bila layar peta mendukung segmen.
      onRoute([for (final segment in route.segments) ...segment]);
    case GpxError(:final message):
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
  }
}

/// Membuka pemilih berkas Android, lalu membaca berkas GPX yang dipilih.
Future<void> pickGpxFile(
  BuildContext context,
  void Function(List<GeoPoint> points) onRoute,
) async {
  final String text;
  try {
    final file = await FilePicker.pickFile(dialogTitle: 'Pilih berkas GPX');
    if (file == null) return; // pengguna batal
    text = utf8.decode(await file.readAsBytes(), allowMalformed: true);
  } catch (e) {
    // PRD US-05: berkas bermasalah memberi pesan, tidak crash.
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Berkas tidak bisa dibuka.')),
      );
    }
    return;
  }
  if (!context.mounted) return;
  openGpxText(context, text, onRoute);
}
