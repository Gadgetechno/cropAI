import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../data/local_db.dart';
import '../ml/classifier.dart';
import '../ml/storage.dart';
import 'services.dart';

const _uuid = Uuid();

/// Runs the full scan pipeline: quality check → inference → save to local DB.
Future<ScanRecord> runScanPipeline({
  required Uint8List imageBytes,
  required Classifier classifier,
  required LocalDb db,
  required String cropCode,
  String? farmId,
}) async {
  final clientId = _uuid.v4().replaceAll('-', '');
  final result = await classifier.classify(imageBytes);

  // Save a privacy-safe copy (no EXIF, capped to 1024 px).
  final safe = await compute(privacySafeJpeg, imageBytes);
  final dir = await getApplicationDocumentsDirectory();
  final scanDir = Directory('${dir.path}/scans');
  if (!scanDir.existsSync()) scanDir.createSync(recursive: true);
  final imagePath = '${scanDir.path}/$clientId.jpg';
  if (safe != null) {
    await File(imagePath).writeAsBytes(safe);
  }

  final record = ScanRecord(
    clientId: clientId,
    cropCode: cropCode,
    farmId: farmId,
    imagePath: imagePath,
    predictedClass: result.topClass,
    confidence: result.confidence,
    abstained: result.abstained,
    abstainReason: result.abstainReason,
    qualityFlags: result.quality.flags,
    probabilities: result.probabilities,
    modelVersion: result.modelVersion,
    capturedAt: DateTime.now().toUtc(),
  );
  await db.insertScan(record);
  return record;
}

/// Deletes all locally stored scan images and DB records.
Future<void> deleteLocalScans(AppServices s) async {
  await s.db.deleteAllScans();
  try {
    final dir = await getApplicationDocumentsDirectory();
    final scanDir = Directory('${dir.path}/scans');
    if (scanDir.existsSync()) await scanDir.delete(recursive: true);
  } catch (_) {}
}
