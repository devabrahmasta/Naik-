import 'dart:convert';
import 'dart:io';

import 'package:geo_core/geo_core.dart';
import 'package:path_provider/path_provider.dart';

import 'tracking_models.dart';

/// Abstraksi penyimpanan persisten sesi rekaman jalur & log fix GNSS (US-04).
/// Memisahkan kontrak penyimpanan sehingga bisa didukung oleh file lokal sekarang
/// atau SQLite (`sqflite`) saat integrasi database bersama.
abstract class TrackingStorage {
  Future<TrackingSessionSnapshot?> loadActiveSession();

  Future<List<TrackingSessionSnapshot>> loadCompletedSessions();

  Future<void> saveSessionHeader(TrackingSessionSnapshot session);

  Future<void> appendTrackPoint(String sessionId, RecordedTrackPoint point);

  Future<void> appendFixLog(String sessionId, LogRow row);

  Future<void> markSessionDiscarded(String sessionId);
}

/// Penyimpanan di memori untuk unit test deterministik tanpa I/O disk.
class InMemoryTrackingStorage implements TrackingStorage {
  final Map<String, TrackingSessionSnapshot> _headers = {};
  final Map<String, List<RecordedTrackPoint>> _points = {};
  final Map<String, List<LogRow>> _logs = {};
  String? _activeSessionId;

  @override
  Future<void> saveSessionHeader(TrackingSessionSnapshot session) async {
    _headers[session.id] = session;
    _points.putIfAbsent(session.id, () => List.of(session.trackPoints));
    _logs.putIfAbsent(session.id, () => List.of(session.fixLogs));
    if (session.isRecoverable) {
      _activeSessionId = session.id;
    } else if (_activeSessionId == session.id) {
      _activeSessionId = null;
    }
  }

  @override
  Future<void> appendTrackPoint(
    String sessionId,
    RecordedTrackPoint point,
  ) async {
    _points.putIfAbsent(sessionId, () => []).add(point);
  }

  @override
  Future<void> appendFixLog(String sessionId, LogRow row) async {
    _logs.putIfAbsent(sessionId, () => []).add(row);
  }

  @override
  Future<TrackingSessionSnapshot?> loadActiveSession() async {
    final id = _activeSessionId;
    if (id == null) return null;
    return _hydrate(id);
  }

  @override
  Future<List<TrackingSessionSnapshot>> loadCompletedSessions() async {
    return _headers.values
        .where((s) => s.status == TrackingStatus.completed)
        .map((s) => _hydrate(s.id)!)
        .toList();
  }

  @override
  Future<void> markSessionDiscarded(String sessionId) async {
    _headers.remove(sessionId);
    _points.remove(sessionId);
    _logs.remove(sessionId);
    if (_activeSessionId == sessionId) {
      _activeSessionId = null;
    }
  }

  TrackingSessionSnapshot? _hydrate(String id) {
    final header = _headers[id];
    if (header == null) return null;
    return header.copyWith(
      trackPoints: List.unmodifiable(_points[id] ?? const []),
      fixLogs: List.unmodifiable(_logs[id] ?? const []),
    );
  }
}

/// Penyimpanan file lokal tahan-crash untuk US-04.
/// Header disimpan atomik per perubahan status/metrik; titik rekam & log fix
/// langsung di-append ke JSONL agar tidak hilang bila OS mematikan aplikasi.
class FileTrackingStorage implements TrackingStorage {
  final Future<Directory> Function()? _directoryProvider;

  FileTrackingStorage({this._directoryProvider});

  Future<Directory> _rootDir() async {
    final base = await (_directoryProvider ?? getApplicationSupportDirectory)();
    final dir = Directory(
      '${base.path}${Platform.pathSeparator}hikenav_tracks',
    );
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  File _activePointerFile(Directory root) =>
      File('${root.path}${Platform.pathSeparator}active_session.txt');

  File _headerFile(Directory root, String id) =>
      File('${root.path}${Platform.pathSeparator}$id.header.json');

  File _pointsFile(Directory root, String id) =>
      File('${root.path}${Platform.pathSeparator}$id.points.jsonl');

  File _logsFile(Directory root, String id) =>
      File('${root.path}${Platform.pathSeparator}$id.fixes.jsonl');

  @override
  Future<void> saveSessionHeader(TrackingSessionSnapshot session) async {
    final root = await _rootDir();
    final headerFile = _headerFile(root, session.id);
    final tmpFile = File('${headerFile.path}.tmp');
    await tmpFile.writeAsString(
      jsonEncode(session.toHeaderJson()),
      flush: true,
    );
    await tmpFile.rename(headerFile.path);

    final pointer = _activePointerFile(root);
    if (session.isRecoverable) {
      await pointer.writeAsString(session.id, flush: true);
    } else if (await pointer.exists()) {
      final currentId = (await pointer.readAsString()).trim();
      if (currentId == session.id) {
        await pointer.delete();
      }
    }
  }

  @override
  Future<void> appendTrackPoint(
    String sessionId,
    RecordedTrackPoint point,
  ) async {
    final root = await _rootDir();
    await _pointsFile(root, sessionId).writeAsString(
      '${jsonEncode(point.toJson())}\n',
      mode: FileMode.append,
      flush: true,
    );
  }

  @override
  Future<void> appendFixLog(String sessionId, LogRow row) async {
    final root = await _rootDir();
    final payload = {'fix': row.fix.toMap(), 'passed': row.passed};
    await _logsFile(root, sessionId).writeAsString(
      '${jsonEncode(payload)}\n',
      mode: FileMode.append,
      flush: true,
    );
  }

  @override
  Future<TrackingSessionSnapshot?> loadActiveSession() async {
    final root = await _rootDir();
    final pointer = _activePointerFile(root);
    if (!await pointer.exists()) return null;

    final id = (await pointer.readAsString()).trim();
    if (id.isEmpty) return null;
    final snapshot = await _loadSessionById(root, id);
    if (snapshot == null || !snapshot.isRecoverable) return null;
    return snapshot;
  }

  @override
  Future<List<TrackingSessionSnapshot>> loadCompletedSessions() async {
    final root = await _rootDir();
    final sessions = <TrackingSessionSnapshot>[];
    await for (final entity in root.list()) {
      if (entity is File && entity.path.endsWith('.header.json')) {
        final name = entity.uri.pathSegments.last;
        final id = name.replaceFirst('.header.json', '');
        final loaded = await _loadSessionById(root, id);
        if (loaded != null && loaded.status == TrackingStatus.completed) {
          sessions.add(loaded);
        }
      }
    }
    sessions.sort((a, b) => b.startedAt.compareTo(a.startedAt));
    return sessions;
  }

  @override
  Future<void> markSessionDiscarded(String sessionId) async {
    final root = await _rootDir();
    final pointer = _activePointerFile(root);
    if (await pointer.exists()) {
      final currentId = (await pointer.readAsString()).trim();
      if (currentId == sessionId) {
        await pointer.delete();
      }
    }
    for (final file in [
      _headerFile(root, sessionId),
      _pointsFile(root, sessionId),
      _logsFile(root, sessionId),
    ]) {
      if (await file.exists()) {
        await file.delete();
      }
    }
  }

  Future<TrackingSessionSnapshot?> _loadSessionById(
    Directory root,
    String id,
  ) async {
    final headerFile = _headerFile(root, id);
    if (!await headerFile.exists()) return null;

    final headerJson =
        jsonDecode(await headerFile.readAsString()) as Map<String, dynamic>;
    final points = await _readPoints(_pointsFile(root, id));
    final logs = await _readLogs(_logsFile(root, id));

    return TrackingSessionSnapshot.fromHeaderJson(
      headerJson,
      trackPoints: points,
      fixLogs: logs,
    );
  }

  Future<List<RecordedTrackPoint>> _readPoints(File file) async {
    if (!await file.exists()) return const [];
    final points = <RecordedTrackPoint>[];
    for (final line in await file.readAsLines()) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;
      try {
        points.add(
          RecordedTrackPoint.fromJson(
            jsonDecode(trimmed) as Map<String, dynamic>,
          ),
        );
      } catch (_) {
        // Lewati baris terpotong jika crash terjadi tepat saat menulis baris terakhir.
      }
    }
    return points;
  }

  Future<List<LogRow>> _readLogs(File file) async {
    if (!await file.exists()) return const [];
    final rows = <LogRow>[];
    for (final line in await file.readAsLines()) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;
      try {
        final decoded = jsonDecode(trimmed) as Map<String, dynamic>;
        final fixMap = Map<String, dynamic>.from(decoded['fix'] as Map);
        final passed = decoded['passed'] as bool? ?? false;
        rows.add(LogRow(GnssFix.fromMap(fixMap), passed));
      } catch (_) {
        // Lewati baris terpotong jika crash terjadi tepat saat menulis baris terakhir.
      }
    }
    return rows;
  }
}
