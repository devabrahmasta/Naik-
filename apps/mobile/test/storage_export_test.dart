import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geo_core/geo_core.dart';
import 'package:hikenav_mobile/core/database/sqlite_app_database.dart';
import 'package:hikenav_mobile/features/route/export_screen.dart';
import 'package:hikenav_mobile/features/route/fix_log_recorder.dart';
import 'package:hikenav_mobile/features/waypoint/waypoint_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

final start = DateTime(2026, 1, 1, 8, 0, 0);

GnssFix fixAt(int second, {double accuracy = 8}) {
  return GnssFix(
    latitude: -7.45 + second * 0.00002,
    longitude: 110.43,
    altitude: 2600,
    accuracy: accuracy,
    speed: 1.2,
    bearing: 0,
    satellitesUsed: 9,
    satellitesVisible: 12,
    timestamp: start.add(Duration(seconds: second)),
  );
}

/// Database SQLite di berkas sementara, memakai SQLite versi laptop.
SqliteAppDatabase tempDatabase(String path) {
  return SqliteAppDatabase(factory: databaseFactoryFfi, fileName: path);
}

void main() {
  late String path;

  setUpAll(sqfliteFfiInit);
  setUp(() {
    final dir = Directory.systemTemp.createTempSync('hikenav_test');
    path = '${dir.path}${Platform.pathSeparator}test.db';
  });

  test('titik tetap ada setelah database ditutup dan dibuka lagi', () async {
    final db = tempDatabase(path);
    await db.insertWaypoint(Waypoint('Pos 1', -7.45, 110.43, 2600, start));
    await db.insertWaypoint(Waypoint('Pos 2', -7.44, 110.43, 2700, start));
    await db.close();

    final store = WaypointStore(db: tempDatabase(path));
    await store.load();
    expect(store.waypoints.value.map((w) => w.name), ['Pos 1', 'Pos 2']);
    expect(store.nextName(), 'Titik 3');
  });

  test('ubah nama titik tersimpan', () async {
    final db = tempDatabase(path);
    final id = await db.insertWaypoint(
      Waypoint('Titik 1', -7.45, 110.43, 2600, start),
    );
    await db.renameWaypoint(id, 'Sumber air');

    final saved = await db.loadWaypoints();
    expect(saved.single.$2.name, 'Sumber air');
  });

  test('log fix tersimpan beserta status gating', () async {
    final db = tempDatabase(path);
    await db.insertFix(LogRow(fixAt(0), true));
    await db.insertFix(LogRow(fixAt(2, accuracy: 40), false));
    await db.insertFix(LogRow(fixAt(4), true));

    final log = await db.loadFixLog();
    expect(log.length, 3);
    expect([for (final r in log) r.passed], [true, false, true]);
    expect(log[1].fix.accuracy, 40);
    expect(log[0].fix.timestamp, start);
  });

  test('recorder mencatat fix akurasi 40 m sebagai gagal', () async {
    final db = tempDatabase(path);
    final recorder = FixLogRecorder(db);
    await recorder.record(fixAt(0));
    await recorder.record(fixAt(2, accuracy: 40));

    final log = await db.loadFixLog();
    expect([for (final r in log) r.passed], [true, false]);
  });

  test('CSV dari database bisa dibaca lagi oleh parseFixLogCsv', () async {
    final db = tempDatabase(path);
    await db.insertFix(LogRow(fixAt(0), true));
    await db.insertFix(LogRow(fixAt(2, accuracy: 40), false));

    final again = parseFixLogCsv(fixLogToCsv(await db.loadFixLog()));
    expect(again.length, 2);
    expect(again[1].passed, isFalse);
  });

  testWidgets('layar ekspor: jumlah data dan ekspor CSV', (tester) async {
    final log = [
      LogRow(fixAt(0), true),
      LogRow(fixAt(2, accuracy: 40), false),
      LogRow(fixAt(4), true),
    ];
    final store = WaypointStore()
      ..add(Waypoint('Pos 1', -7.45, 110.43, 2600, start))
      ..add(Waypoint('Pos 2', -7.44, 110.43, 2700, start));

    String? savedName;
    String? savedText;
    await tester.pumpWidget(
      MaterialApp(
        home: ExportScreen(
          loadLog: () async => log,
          store: store,
          save: (name, text) async {
            savedName = name;
            savedText = text;
            return true;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('3 fix'), findsOneWidget);
    expect(find.text('2 titik'), findsOneWidget);

    await tester.tap(find.text('Ekspor CSV'));
    await tester.pumpAndSettle();
    expect(savedName, 'hikenav-log.csv');
    expect(parseFixLogCsv(savedText!).length, 3);
    expect(find.text('hikenav-log.csv disimpan.'), findsOneWidget);
  });
}
