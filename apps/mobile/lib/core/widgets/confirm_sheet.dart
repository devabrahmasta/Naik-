// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Pengganti dialog: bottom sheet dengan ikon, judul, satu kalimat, dan
/// paling banyak dua tombol. Aksi berbahaya ([danger]) berwarna merah.
/// Mengembalikan true bila pengguna menekan tombol aksi.
Future<bool> showConfirmSheet(
  BuildContext context, {
  required IconData icon,
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = 'Batal',
  bool danger = false,
}) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: AppColors.bg,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (context) => _SheetBody(
      icon: icon,
      title: title,
      message: message,
      danger: danger,
      actions: [
        Expanded(
          child: OutlinedButton(
            onPressed: () => Navigator.pop(context, false),
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
            child: Text(cancelLabel),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 52),
              backgroundColor: danger ? AppColors.danger : AppColors.primary,
            ),
            child: Text(confirmLabel),
          ),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Sheet informasi dengan satu tombol "Mengerti".
Future<void> showInfoSheet(
  BuildContext context, {
  required IconData icon,
  required String title,
  required String message,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: AppColors.bg,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (context) => _SheetBody(
      icon: icon,
      title: title,
      message: message,
      actions: [
        Expanded(
          child: FilledButton(
            onPressed: () => Navigator.pop(context),
            style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
            child: const Text('Mengerti'),
          ),
        ),
      ],
    ),
  );
}

class _SheetBody extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final bool danger;
  final List<Widget> actions;

  const _SheetBody({
    required this.icon,
    required this.title,
    required this.message,
    required this.actions,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) {
    final tint = danger ? AppColors.danger : AppColors.primaryText;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: danger ? const Color(0xFFF9DEDC) : AppColors.tonal,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: tint),
            ),
            const SizedBox(height: 16),
            Text(title, style: AppTypography.title),
            const SizedBox(height: 8),
            Text(
              message,
              style: AppTypography.body.copyWith(color: AppColors.ink2),
            ),
            const SizedBox(height: 24),
            Row(children: actions),
          ],
        ),
      ),
    );
  }
}
