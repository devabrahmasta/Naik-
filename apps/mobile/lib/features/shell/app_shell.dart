// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../explore/explore_screen.dart';
import '../explore/home_screen.dart';
import '../history/history_screen.dart';
import '../settings/settings_screen.dart';
import '../tracking/tracking_models.dart';

/// Bottom nav 5 tujuan: Beranda, Unduhan, Jelajah (tengah), Riwayat, Pengaturan.
class AppShell extends StatefulWidget {
  final Future<List<TrackingSessionSnapshot>> Function() loadHistory;

  const AppShell({super.key, this.loadHistory = loadSavedHikes});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _tab = 0;
  int _historyVersion = 0; // naik tiap tab Riwayat dibuka, supaya dimuat ulang

  void _select(int i) => setState(() {
    if (i == 3) _historyVersion++;
    _tab = i;
  });

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeScreen(onSearch: () => _select(2)),
      const DownloadsScreen(),
      const ExploreScreen(),
      HistoryScreen(key: ValueKey(_historyVersion), load: widget.loadHistory),
      const SettingsScreen(),
    ];
    return Scaffold(
      body: IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: _BottomNav(selected: _tab, onSelect: _select),
    );
  }
}

class _BottomNav extends StatelessWidget {
  final int selected;
  final ValueChanged<int> onSelect;

  const _BottomNav({required this.selected, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    Widget item(int i, IconData icon, String label) {
      final active = selected == i;
      return Expanded(
        child: InkWell(
          onTap: () => onSelect(i),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: active ? AppColors.ink : AppColors.ink2),
                Text(
                  label,
                  style: AppTypography.caption.copyWith(
                    color: active ? AppColors.ink : AppColors.ink2,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
            color: Color(0x141F2A1C),
            offset: Offset(0, -6),
            blurRadius: 24,
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            item(0, Icons.home_outlined, 'Beranda'),
            item(1, Icons.download_outlined, 'Unduhan'),
            Expanded(
              child: InkWell(
                onTap: () => onSelect(2),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: const BoxDecoration(
                          color: AppColors.primary,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.explore_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                      Text(
                        'Jelajah',
                        style: AppTypography.caption.copyWith(
                          color: AppColors.ink,
                          fontWeight: selected == 2
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            item(3, Icons.history_rounded, 'Riwayat'),
            item(4, Icons.settings_outlined, 'Pengaturan'),
          ],
        ),
      ),
    );
  }
}
