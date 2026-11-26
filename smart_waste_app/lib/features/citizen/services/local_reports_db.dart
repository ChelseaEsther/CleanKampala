import 'package:path/path.dart' as p;
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../models/backend_report.dart';
import '../models/my_report.dart';

abstract interface class ReportSyncStore {
  Future<List<MyReport>> getAll();
  Future<void> recordUploadAttempt(String id, DateTime at);
  Future<void> setSyncError(String id, String code, {bool permanent = false});
  Future<void> markSynced(String id, BackendReport report);
  Future<void> confirmLocationSource(String id, String source);
  Future<void> updateBackendStatus(String id, BackendReport report);
  Future<void> updateBackendAiStatus(String id, String aiStatus);
}

class LocalReportsDb implements ReportSyncStore {
  LocalReportsDb._();
  static final LocalReportsDb instance = LocalReportsDb._();

  Database? _db;

  Future<Database> get _database async => _db ??= await _open();

  Future<Database> _open() async {
    final dir = await getDatabasesPath();
    return openDatabase(
      p.join(dir, 'smart_waste.db'),
      version: 4,
      onCreate: (db, version) => db.execute("""
        CREATE TABLE my_reports (
          id TEXT PRIMARY KEY,
          photo_path TEXT NOT NULL,
          latitude REAL NOT NULL,
          longitude REAL NOT NULL,
          place_name TEXT NOT NULL DEFAULT '',
          landmark TEXT NOT NULL DEFAULT '',
          contact_name TEXT,
          contact_phone TEXT,
          blocks_access INTEGER NOT NULL,
          gps_accuracy REAL,
          reported_at INTEGER NOT NULL,
          status TEXT NOT NULL,
          client_report_uuid TEXT,
          backend_reference_code TEXT,
          backend_report_id TEXT,
          backend_status TEXT,
          sync_state TEXT NOT NULL DEFAULT 'local_only',
          last_upload_attempt INTEGER,
          location_source TEXT,
          sync_error_code TEXT,
          backend_ai_status TEXT
        )
      """),
      onUpgrade: (db, oldVersion, _) => _upgradeSchema(db, oldVersion),
    );
  }

  @visibleForTesting
  static Future<void> upgradeForTesting(Database db, int oldVersion) =>
      _upgradeSchema(db, oldVersion);

  static Future<void> _upgradeSchema(Database db, int oldVersion) async {
    if (oldVersion < 2) {
      await db.execute(
        "ALTER TABLE my_reports ADD COLUMN place_name TEXT NOT NULL DEFAULT ''",
      );
      await db.execute('ALTER TABLE my_reports ADD COLUMN contact_name TEXT');
      await db.execute('ALTER TABLE my_reports ADD COLUMN contact_phone TEXT');
      // Version 1 kept the automatic place name in "landmark".
      await db.execute(
        "UPDATE my_reports SET place_name = landmark, landmark = ''",
      );
    }
    if (oldVersion < 3) {
      await db.execute(
        'ALTER TABLE my_reports ADD COLUMN client_report_uuid TEXT',
      );
      await db.execute(
        'ALTER TABLE my_reports ADD COLUMN backend_reference_code TEXT',
      );
      await db.execute(
        'ALTER TABLE my_reports ADD COLUMN backend_report_id TEXT',
      );
      await db.execute('ALTER TABLE my_reports ADD COLUMN backend_status TEXT');
      await db.execute(
        "ALTER TABLE my_reports ADD COLUMN sync_state TEXT NOT NULL DEFAULT 'local_only'",
      );
      await db.execute(
        'ALTER TABLE my_reports ADD COLUMN last_upload_attempt INTEGER',
      );
      await db.execute(
        "UPDATE my_reports SET sync_state = 'local_only' WHERE sync_state IS NULL OR sync_state = ''",
      );
    }
    if (oldVersion < 4) {
      await db.execute(
        'ALTER TABLE my_reports ADD COLUMN location_source TEXT',
      );
      await db.execute(
        'ALTER TABLE my_reports ADD COLUMN sync_error_code TEXT',
      );
      await db.execute(
        'ALTER TABLE my_reports ADD COLUMN backend_ai_status TEXT',
      );
      await db.execute(
        "UPDATE my_reports SET sync_error_code = 'location_source_unknown' "
        "WHERE sync_state = 'pending' AND (location_source IS NULL OR location_source = '')",
      );
    }
  }

  Future<void> insert(MyReport report) async {
    final db = await _database;
    await db.insert('my_reports', report.toMap());
  }

  @override
  Future<List<MyReport>> getAll() async {
    final db = await _database;
    final rows = await db.query('my_reports', orderBy: 'reported_at DESC');
    return rows.map(MyReport.fromMap).toList();
  }

  @override
  Future<void> recordUploadAttempt(String id, DateTime at) async {
    final db = await _database;
    await db.update(
      'my_reports',
      {'last_upload_attempt': at.millisecondsSinceEpoch},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  @override
  Future<void> setSyncError(
    String id,
    String code, {
    bool permanent = false,
  }) async {
    final db = await _database;
    await db.update(
      'my_reports',
      {
        'sync_error_code': code,
        if (permanent) 'sync_state': ReportSyncState.failed.databaseValue,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  @override
  Future<void> markSynced(String id, BackendReport report) async {
    final db = await _database;
    await db.update(
      'my_reports',
      {
        'backend_reference_code': report.referenceCode,
        'backend_report_id': report.id,
        'backend_status': report.collectionStatus,
        'backend_ai_status': report.aiStatus,
        'status': ReportStatus.fromBackend(
          report.collectionStatus,
          aiStatus: report.aiStatus,
        ).name,
        'sync_state': ReportSyncState.synced.databaseValue,
        'sync_error_code': null,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  @override
  Future<void> confirmLocationSource(String id, String source) async {
    if (!const {'gps', 'last_known', 'manual_pin'}.contains(source)) {
      throw ArgumentError.value(
        source,
        'source',
        'Unsupported location source',
      );
    }
    final db = await _database;
    await db.update(
      'my_reports',
      {'location_source': source, 'sync_error_code': null},
      where: 'id = ? AND sync_state = ?',
      whereArgs: [id, ReportSyncState.pending.databaseValue],
    );
  }

  @override
  Future<void> updateBackendStatus(String id, BackendReport report) async {
    final db = await _database;
    await db.update(
      'my_reports',
      {
        'backend_status': report.collectionStatus,
        'backend_ai_status': report.aiStatus,
        'status': ReportStatus.fromBackend(
          report.collectionStatus,
          aiStatus: report.aiStatus,
        ).name,
      },
      where: 'id = ? AND sync_state = ?',
      whereArgs: [id, ReportSyncState.synced.databaseValue],
    );
  }

  @override
  Future<void> updateBackendAiStatus(String id, String aiStatus) async {
    const supported = {
      'queued',
      'processing',
      'succeeded',
      'needs_review',
      'failed',
      'unavailable',
    };
    if (!supported.contains(aiStatus)) return;
    final db = await _database;
    final rows = await db.query(
      'my_reports',
      columns: ['backend_status'],
      where: 'id = ? AND sync_state = ?',
      whereArgs: [id, ReportSyncState.synced.databaseValue],
      limit: 1,
    );
    if (rows.isEmpty) return;
    final collectionStatus = rows.single['backend_status'] as String?;
    await db.update(
      'my_reports',
      {
        'backend_ai_status': aiStatus,
        'status': ReportStatus.fromBackend(
          collectionStatus,
          aiStatus: aiStatus,
        ).name,
      },
      where: 'id = ? AND sync_state = ?',
      whereArgs: [id, ReportSyncState.synced.databaseValue],
    );
  }

  Future<void> delete(String id) async {
    final db = await _database;
    await db.delete('my_reports', where: 'id = ?', whereArgs: [id]);
  }
}
