// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'waypoint_store.dart';

/// Sheet layar 09 "Tandai titik": nama titik (bisa diubah) dan koordinat.
class WaypointSheet extends StatefulWidget {
  final WaypointStore store;
  final int index;

  const WaypointSheet({super.key, required this.store, required this.index});

  @override
  State<WaypointSheet> createState() => _WaypointSheetState();
}

class _WaypointSheetState extends State<WaypointSheet> {
  late final TextEditingController _name;

  @override
  void initState() {
    super.initState();
    final wp = widget.store.waypoints.value[widget.index];
    _name = TextEditingController(text: wp.name);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isNotEmpty) widget.store.rename(widget.index, name);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final wp = widget.store.waypoints.value[widget.index];
    return Padding(
      // Sheet ikut naik saat keyboard muncul.
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 12,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Titik ditandai', style: AppTypography.title),
          const SizedBox(height: 4),
          Text(
            '${wp.lat.toStringAsFixed(5)}, ${wp.lon.toStringAsFixed(5)}'
            ' · ${wp.altitude.round()} mdpl',
            style: AppTypography.caption,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'Nama titik'),
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _save(),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton(
              onPressed: _save,
              style: FilledButton.styleFrom(shape: const StadiumBorder()),
              child: const Text('Simpan'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Membuka sheet dengan gaya design.md: lembar krem, radius atas 28.
Future<void> showWaypointSheet(
  BuildContext context,
  WaypointStore store,
  int index,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.bg,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => WaypointSheet(store: store, index: index),
  );
}
