import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geo_core/geo_core.dart';

import '../../core/database/sqlite_app_database.dart';

/// Mencatat setiap fix ke tabel fix_log beserta lolos/gagal gating (US-10).
class FixLogRecorder {
  final SqliteAppDatabase db;
  final FixGating _gating = FixGating();
  StreamSubscription<GnssFix>? _subscription;

  FixLogRecorder(this.db);

  void start(Stream<GnssFix> fixes) {
    _subscription = fixes.listen(record);
  }

  Future<void> record(GnssFix fix) async {
    final passed = _gating.evaluate(fix).isAccepted;
    try {
      await db.insertFix(LogRow(fix, passed));
    } catch (e) {
      // Navigasi tetap jalan walau log gagal disimpan.
      debugPrint('Log fix gagal disimpan: $e');
    }
  }

  void stop() {
    _subscription?.cancel();
    _subscription = null;
  }
}
