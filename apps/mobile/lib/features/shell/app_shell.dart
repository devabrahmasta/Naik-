// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../explore/explore_screen.dart';
import '../explore/home_screen.dart';
import '../onboarding/safety_disclaimer.dart';
import '../tracking/history_screen.dart';
import '../settings/settings_screen.dart';
import '../tracking/tracking_models.dart';

/// Bottom nav 4 tujuan: Beranda, Jelajah, Riwayat, Pengaturan.
/// Paket offline (Unduhan) ada di Pengaturan.
class AppShell extends StatefulWidget {
  final Future<List<TrackingSessionSnapshot>> Function() loadHistory;
  final bool showStartupDisclaimer;

  const AppShell({
    super.key,
    this.loadHistory = loadSavedHikes,
    this.showStartupDisclaimer = true,
  });

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _tab = 0;
  int _historyVersion = 0; // naik tiap tab Riwayat dibuka, supaya dimuat ulang
  final FocusNode _searchFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    if (widget.showStartupDisclaimer) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showSafetyDisclaimerIfNeeded(context);
      });
    }
  }

  @override
  void dispose() {
    _searchFocus.dispose();
    super.dispose();
  }

  void _select(int i) => setState(() {
    if (i == 2) _historyVersion++;
    if (i != 1) _searchFocus.unfocus();
    _tab = i;
  });

  /// Kolom cari di Beranda: pindah ke Jelajah dan langsung buka keyboard.
  void _openSearch() {
    _select(1);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _searchFocus.requestFocus(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeScreen(onSearch: _openSearch),
      ExploreScreen(searchFocus: _searchFocus),
      HistoryScreen(key: ValueKey(_historyVersion), load: widget.loadHistory),
      const SettingsScreen(),
    ];
    return Scaffold(
      body: IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: NavigationBarTheme(
        data: NavigationBarThemeData(
          backgroundColor: AppColors.surface,
          indicatorColor: AppColors.tonal,
          labelTextStyle: WidgetStateProperty.resolveWith(
            (states) => AppTypography.caption.copyWith(
              color: states.contains(WidgetState.selected)
                  ? AppColors.ink
                  : AppColors.ink2,
              fontWeight: states.contains(WidgetState.selected)
                  ? FontWeight.w700
                  : FontWeight.w500,
            ),
          ),
          iconTheme: WidgetStateProperty.resolveWith(
            (states) => IconThemeData(
              color: states.contains(WidgetState.selected)
                  ? AppColors.primaryText
                  : AppColors.ink2,
            ),
          ),
        ),
        child: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: _select,
          height: 68,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: 'Beranda',
            ),
            NavigationDestination(
              icon: Icon(Icons.explore_outlined),
              selectedIcon: Icon(Icons.explore_rounded),
              label: 'Jelajah',
            ),
            NavigationDestination(
              icon: Icon(Icons.history_rounded),
              selectedIcon: Icon(Icons.history_rounded),
              label: 'Riwayat',
            ),
            NavigationDestination(
              icon: Icon(Icons.settings_outlined),
              selectedIcon: Icon(Icons.settings_rounded),
              label: 'Pengaturan',
            ),
          ],
        ),
      ),
    );
  }
}
