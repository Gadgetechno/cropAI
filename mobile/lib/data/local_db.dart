import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// One on-device scan. `predictedClass` is the model's top class and is kept locally for the record, but an
/// abstained scan is never shown or synced as a diagnosis.
class ScanRecord {
  const ScanRecord({
    required this.clientId,
    required this.cropCode,
    this.farmId,
    required this.imagePath,
    this.predictedClass,
    required this.confidence,
    required this.abstained,
    this.abstainReason,
    required this.qualityFlags,
    required this.probabilities,
    required this.modelVersion,
    required this.capturedAt,
    this.syncedAt,
    this.syncError,
    this.aiOpinionJson,
  });

  final String clientId;
  final String cropCode;
  final String? farmId;
  final String imagePath;
  final String? predictedClass;
  final double confidence;
  final bool abstained;
  final String? abstainReason;
  final List<String> qualityFlags;
  final List<double> probabilities;
  final String modelVersion;
  final DateTime capturedAt;
  final DateTime? syncedAt;
  final String? syncError;
  final String? aiOpinionJson;

  bool get pendingSync => syncedAt == null && syncError == null;

  Map<String, Object?> toRow() => {
        'client_id': clientId,
        'crop_code': cropCode,
        'farm_id': farmId,
        'image_path': imagePath,
        'predicted_class': predictedClass,
        'confidence': confidence,
        'abstained': abstained ? 1 : 0,
        'abstain_reason': abstainReason,
        'quality_flags': jsonEncode(qualityFlags),
        'probabilities': jsonEncode(probabilities),
        'model_version': modelVersion,
        'captured_at': capturedAt.toUtc().toIso8601String(),
        'synced_at': syncedAt?.toUtc().toIso8601String(),
        'sync_error': syncError,
        'ai_opinion': aiOpinionJson,
      };

  factory ScanRecord.fromRow(Map<String, Object?> r) => ScanRecord(
        clientId: r['client_id']! as String,
        cropCode: r['crop_code']! as String,
        farmId: r['farm_id'] as String?,
        imagePath: r['image_path']! as String,
        predictedClass: r['predicted_class'] as String?,
        confidence: (r['confidence']! as num).toDouble(),
        abstained: (r['abstained']! as int) == 1,
        abstainReason: r['abstain_reason'] as String?,
        qualityFlags: (jsonDecode(r['quality_flags']! as String) as List).cast<String>(),
        probabilities: [for (final v in jsonDecode(r['probabilities']! as String) as List) (v as num).toDouble()],
        modelVersion: r['model_version']! as String,
        capturedAt: DateTime.parse(r['captured_at']! as String),
        syncedAt: r['synced_at'] == null ? null : DateTime.parse(r['synced_at']! as String),
        syncError: r['sync_error'] as String?,
        aiOpinionJson: r['ai_opinion'] as String?,
      );

  /// Payload for POST /api/v1/diagnoses/sync. Photos are never uploaded; an abstained scan sends no class.
  Map<String, dynamic> toSyncJson() => {
        'client_id': clientId,
        'crop_code': cropCode,
        if (farmId != null) 'farm_id': farmId,
        'predicted_class': abstained ? null : predictedClass,
        'confidence': confidence.clamp(0.0, 1.0),
        'abstained': abstained,
        'abstain_reason': abstained ? abstainReason : null,
        'model_version': modelVersion,
        'quality_flags': qualityFlags.take(16).toList(),
        'captured_at': capturedAt.toUtc().toIso8601String(),
      };
}

class LocalDb {
  LocalDb(this._db);
  final Database _db;

  static const _pending = 'synced_at IS NULL AND sync_error IS NULL';

  static Future<LocalDb> open([String? path]) async {
    final db = await openDatabase(
      path ?? p.join(await getDatabasesPath(), 'cropcare.db'),
      version: 2,
      onCreate: (db, _) async {
        await db.execute('''
CREATE TABLE scans (
  client_id TEXT PRIMARY KEY,
  crop_code TEXT NOT NULL,
  farm_id TEXT,
  image_path TEXT NOT NULL,
  predicted_class TEXT,
  confidence REAL NOT NULL,
  abstained INTEGER NOT NULL,
  abstain_reason TEXT,
  quality_flags TEXT NOT NULL,
  probabilities TEXT NOT NULL,
  model_version TEXT NOT NULL,
  captured_at TEXT NOT NULL,
  synced_at TEXT,
  sync_error TEXT,
  ai_opinion TEXT
)''');
        await db.execute('CREATE INDEX ix_scans_captured ON scans(captured_at)');
        await db.execute('CREATE TABLE kv (key TEXT PRIMARY KEY, value TEXT NOT NULL, saved_at TEXT NOT NULL)');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('ALTER TABLE scans ADD COLUMN ai_opinion TEXT');
        }
      },
    );
    return LocalDb(db);
  }

  Future<void> insertScan(ScanRecord s) => _db.insert('scans', s.toRow(), conflictAlgorithm: ConflictAlgorithm.abort);

  Future<List<ScanRecord>> scans({int limit = 500}) async =>
      [for (final r in await _db.query('scans', orderBy: 'captured_at DESC', limit: limit)) ScanRecord.fromRow(r)];

  Future<ScanRecord?> scan(String clientId) async {
    final rows = await _db.query('scans', where: 'client_id = ?', whereArgs: [clientId], limit: 1);
    return rows.isEmpty ? null : ScanRecord.fromRow(rows.first);
  }

  Future<List<ScanRecord>> pendingScans() async =>
      [for (final r in await _db.query('scans', where: _pending, orderBy: 'captured_at ASC')) ScanRecord.fromRow(r)];

  Future<int> pendingCount() async =>
      Sqflite.firstIntValue(await _db.rawQuery('SELECT COUNT(*) FROM scans WHERE $_pending')) ?? 0;

  Future<void> markSynced(String clientId, DateTime at) => _db.update(
      'scans', {'synced_at': at.toUtc().toIso8601String(), 'sync_error': null},
      where: 'client_id = ?', whereArgs: [clientId]);

  Future<void> markRejected(String clientId, String error) =>
      _db.update('scans', {'sync_error': error}, where: 'client_id = ?', whereArgs: [clientId]);

  Future<void> saveAiOpinion(String clientId, String jsonStr) =>
      _db.update('scans', {'ai_opinion': jsonStr}, where: 'client_id = ?', whereArgs: [clientId]);

  Future<void> deleteScan(String clientId) => _db.delete('scans', where: 'client_id = ?', whereArgs: [clientId]);

  Future<void> deleteAllScans() => _db.delete('scans');

  Future<void> putJson(String key, Map<String, dynamic> value) => _db.insert(
        'kv',
        {'key': key, 'value': jsonEncode(value), 'saved_at': DateTime.now().toUtc().toIso8601String()},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

  Future<(Map<String, dynamic>, DateTime)?> getJson(String key) async {
    final rows = await _db.query('kv', where: 'key = ?', whereArgs: [key], limit: 1);
    if (rows.isEmpty) return null;
    final value = (jsonDecode(rows.first['value']! as String) as Map).cast<String, dynamic>();
    return (value, DateTime.parse(rows.first['saved_at']! as String));
  }

  Future<void> clearCache() => _db.delete('kv');
}
