// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Komponen kecil yang dipakai ulang di banyak layar (docs/design.md bagian 6).

/// Foto dari assets/photos. Bila gagal dimuat: blok tonal dengan ikon gunung.
class PhotoBox extends StatelessWidget {
  final String photo;
  final double? width;
  final double? height;
  final double radius;

  const PhotoBox({
    super.key,
    required this.photo,
    this.width,
    this.height,
    this.radius = 20,
  });

  @override
  Widget build(BuildContext context) {
    // Gunung hasil impor GPX tidak punya foto: tampil kotak tonal + ikon.
    if (photo.isEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: _placeholder(),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Image.asset(
        'assets/photos/$photo',
        width: width,
        height: height,
        fit: BoxFit.cover,
        // Foto muncul pelan setelah dimuat, latar tonal selama menunggu.
        frameBuilder: (context, child, frame, sync) => sync
            ? child
            : AnimatedOpacity(
                opacity: frame == null ? 0 : 1,
                duration: const Duration(milliseconds: 250),
                child: child,
              ),
        errorBuilder: (context, error, stack) => _placeholder(),
      ),
    );
  }

  Widget _placeholder() => Container(
    width: width,
    height: height,
    color: AppColors.tonal,
    child: const Icon(Icons.terrain_rounded, color: AppColors.primaryText),
  );
}

/// Tombol ikon bulat putih 48 dp dengan bayangan kartu.
class RoundIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  const RoundIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 48,
      height: 48,
      decoration: const BoxDecoration(
        color: AppColors.surface,
        shape: BoxShape.circle,
        boxShadow: AppShadows.card,
      ),
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(icon, color: AppColors.ink),
      ),
    );
  }
}

enum PillStyle { primary, tonal, dark }

/// Tombol pil tinggi 52, radius penuh.
class PillButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final PillStyle style;
  final IconData? icon;

  const PillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.style = PillStyle.primary,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (style) {
      PillStyle.primary => (AppColors.primary, Colors.white),
      PillStyle.tonal => (AppColors.tonal, AppColors.primaryText),
      PillStyle.dark => (AppColors.ink, Colors.white),
    };
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: bg,
        foregroundColor: fg,
        // Nonaktif tetap terbaca: abu-abu muda dengan teks gelap.
        disabledBackgroundColor: AppColors.divider,
        disabledForegroundColor: AppColors.ink2,
        minimumSize: const Size(48, 52),
        shape: const StadiumBorder(),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 20), const SizedBox(width: 8)],
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.label.copyWith(
                color: onPressed == null ? AppColors.ink2 : fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Lingkaran tonal 40 dp dengan ikon, label kecil, dan nilai tebal.
class InfoTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const InfoTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: const BoxDecoration(
            color: AppColors.tonal,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 20, color: AppColors.primaryText),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: AppTypography.caption),
              Text(value, style: AppTypography.label),
            ],
          ),
        ),
      ],
    );
  }
}

/// Kotak tonal radius 14: angka besar dan satuan ("3.145 mdpl").
class NumberBadge extends StatelessWidget {
  final String number;
  final String unit;

  const NumberBadge({super.key, required this.number, required this.unit});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.tonal,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Text(
            number,
            style: AppTypography.headline.copyWith(
              color: AppColors.primaryText,
            ),
          ),
          Text(unit, style: AppTypography.caption),
        ],
      ),
    );
  }
}

/// Halaman dengan foto header penuh lebar dan lembar krem radius 28 di atasnya.
class PhotoHeaderPage extends StatelessWidget {
  final String photo;
  final List<Widget> children;
  final Widget? bottom; // pil aksi utama yang menempel di bawah
  final bool showBack;

  const PhotoHeaderPage({
    super.key,
    required this.photo,
    required this.children,
    this.bottom,
    this.showBack = true,
  });

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              child: Stack(
                children: [
                  PhotoBox(
                    photo: photo,
                    height: 300,
                    width: double.infinity,
                    radius: 0,
                  ),
                  Container(
                    margin: const EdgeInsets.only(top: 272),
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
                    decoration: const BoxDecoration(
                      color: AppColors.bg,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(28),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: children,
                    ),
                  ),
                  if (showBack)
                    Positioned(
                      left: 16,
                      top: top + 12,
                      child: RoundIconButton(
                        icon: Icons.arrow_back_rounded,
                        tooltip: 'Kembali',
                        onPressed: () => Navigator.of(context).maybePop(),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (bottom != null)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: bottom,
              ),
            ),
        ],
      ),
    );
  }
}

/// Kartu putih radius 20 dengan bayangan lembut.
class SurfaceCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const SurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  @override
  Widget build(BuildContext context) {
    // Warna di Material (bukan Container) supaya efek ketuk ListTile terlihat.
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        boxShadow: AppShadows.card,
      ),
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

const _days = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'Mei',
  'Jun',
  'Jul',
  'Agu',
  'Sep',
  'Okt',
  'Nov',
  'Des',
];

/// "Sab, 29 Nov 2026 · 06.05"
String formatDateTime(DateTime t) =>
    '${_days[t.weekday - 1]}, ${t.day} ${_months[t.month - 1]} ${t.year} · '
    '${t.hour.toString().padLeft(2, '0')}.${t.minute.toString().padLeft(2, '0')}';
