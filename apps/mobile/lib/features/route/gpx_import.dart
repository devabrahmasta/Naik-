import 'dart:convert';

import 'package:file_picker/file_picker.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:geo_core/geo_core.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/hike_widgets.dart';
import 'catalog.dart';

/// Membaca teks GPX (US-05). Rute valid diteruskan ke [onRoute];
/// galat ditampilkan sebagai pesan dari GpxError.
void openGpxText(
  BuildContext context,
  String text,
  void Function(List<GeoPoint> points) onRoute,
) {
  switch (parseGpx(text)) {
    case GpxOk():
      onRoute(routePoints(text));
    case GpxError(:final message):
      _showMessage(context, message);
  }
}

/// Membuka pemilih berkas Android, lalu membaca berkas GPX yang dipilih.
Future<void> pickGpxFile(
  BuildContext context,
  void Function(List<GeoPoint> points) onRoute,
) async {
  final picked = await _pickText(context);
  if (picked == null || !context.mounted) return;
  openGpxText(context, picked.text, onRoute);
}

/// Alur impor ke katalog gunung lokal (PRD US-05):
/// pilih berkas → cek GPX → sheet "Simpan jalur" → simpan.
/// [mountainName] mengisi pilihan gunung lebih dulu (dari Detail gunung).
/// Mengembalikan jalur yang tersimpan, atau null bila batal/galat.
Future<Trail?> importGpxToCatalog(
  BuildContext context, {
  String? mountainName,
}) async {
  final picked = await _pickText(context);
  if (picked == null || !context.mounted) return null;

  final String? gpxName;
  switch (parseGpx(picked.text)) {
    case GpxOk(:final route):
      gpxName = route.name;
    case GpxError(:final message):
      _showMessage(context, message);
      return null;
  }

  final choice = await showModalBottomSheet<RouteChoice>(
    context: context,
    isScrollControlled: true, // sheet naik saat keyboard muncul
    showDragHandle: true,
    backgroundColor: AppColors.bg,
    builder: (_) => ImportRouteSheet(
      mountainNames: catalog.mountainNames,
      initialMountain: mountainName,
      initialRouteName: (gpxName != null && gpxName.trim().isNotEmpty)
          ? gpxName.trim()
          : _withoutExtension(picked.fileName),
    ),
  );
  if (choice == null) return null; // pengguna batal

  final trail = await catalog.save(
    mountainName: choice.mountainName,
    routeName: choice.routeName,
    gpx: picked.text,
  );
  if (context.mounted && trail != null) {
    _showMessage(context, 'Jalur disimpan di ${trail.mountainName}.');
  }
  return trail;
}

/// Pilihan pengguna di sheet "Simpan jalur".
class RouteChoice {
  final String mountainName;
  final String routeName;
  const RouteChoice(this.mountainName, this.routeName);
}

/// Sheet "Simpan jalur": nama jalur, lalu pilih gunung yang sudah ada
/// atau ketik nama gunung baru.
class ImportRouteSheet extends StatefulWidget {
  final List<String> mountainNames;
  final String? initialMountain;
  final String initialRouteName;

  const ImportRouteSheet({
    super.key,
    required this.mountainNames,
    required this.initialRouteName,
    this.initialMountain,
  });

  @override
  State<ImportRouteSheet> createState() => _ImportRouteSheetState();
}

class _ImportRouteSheetState extends State<ImportRouteSheet> {
  late final TextEditingController _routeName = TextEditingController(
    text: widget.initialRouteName,
  );
  final TextEditingController _newMountain = TextEditingController();

  /// Gunung lama yang dipilih; null berarti "Gunung baru".
  String? _selected;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialMountain;
    if (initial != null && widget.mountainNames.contains(initial)) {
      _selected = initial;
    }
  }

  @override
  void dispose() {
    _routeName.dispose();
    _newMountain.dispose();
    super.dispose();
  }

  String get _mountain =>
      (_selected ?? _newMountain.text).trim();

  bool get _canSave =>
      _routeName.text.trim().isNotEmpty && _mountain.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Simpan jalur', style: AppTypography.title),
            const SizedBox(height: 16),
            TextField(
              controller: _routeName,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: 'Nama jalur'),
            ),
            const SizedBox(height: 20),
            const Text('Gunung', style: AppTypography.headline),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final name in widget.mountainNames)
                  ChoiceChip(
                    label: Text(name),
                    selected: _selected == name,
                    onSelected: (_) => setState(() => _selected = name),
                  ),
                ChoiceChip(
                  label: const Text('Gunung baru'),
                  selected: _selected == null,
                  onSelected: (_) => setState(() => _selected = null),
                ),
              ],
            ),
            if (_selected == null) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _newMountain,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Nama gunung baru',
                  hintText: 'contoh: Gunung Merbabu',
                ),
              ),
            ],
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: PillButton(
                label: 'Simpan',
                icon: Icons.check_rounded,
                onPressed: _canSave
                    ? () => Navigator.of(context).pop(
                        RouteChoice(_mountain, _routeName.text.trim()),
                      )
                    : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Isi berkas yang dipilih pengguna; null bila batal atau gagal dibaca.
Future<({String fileName, String text})?> _pickText(
  BuildContext context,
) async {
  try {
    final file = await FilePicker.pickFile(dialogTitle: 'Pilih berkas GPX');
    if (file == null) return null; // pengguna batal
    final text = utf8.decode(await file.readAsBytes(), allowMalformed: true);
    return (fileName: file.name, text: text);
  } catch (e) {
    // PRD US-05: berkas bermasalah memberi pesan, tidak crash.
    if (context.mounted) _showMessage(context, 'Berkas tidak bisa dibuka.');
    return null;
  }
}

String _withoutExtension(String fileName) {
  final dot = fileName.lastIndexOf('.');
  return dot > 0 ? fileName.substring(0, dot) : fileName;
}

void _showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}
