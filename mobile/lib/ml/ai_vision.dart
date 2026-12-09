import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../core/config.dart';
import '../data/local_db.dart';
import '../domain/label_map.dart';
import 'abstention.dart';
import 'storage.dart';

class AiOpinion {
  const AiOpinion({
    required this.status,
    this.crop,
    this.condition,
    this.matchedClassCode,
    this.isHealthy,
    this.confidence = 'low',
    this.agreesWithMl,
    this.observations = const [],
    this.summary,
    this.error,
    this.modelName,
  });

  final String status; // 'ok' | 'unconfigured' | 'error'
  final String? crop;
  final String? condition;
  final String? matchedClassCode;
  final bool? isHealthy;
  final String confidence; // 'low' | 'medium' | 'high'
  final bool? agreesWithMl;
  final List<String> observations;
  final String? summary;
  final String? error;
  final String? modelName;

  bool get isOk => status == 'ok';

  bool get isUnsure {
    if (!isOk) return true;
    final confL = confidence.toLowerCase();
    if (confL == 'low' || confL == 'unknown' || confL == 'uncertain') return true;
    final condL = (condition ?? '').toLowerCase();
    if (condL.isEmpty ||
        condL.contains('uncertain') ||
        condL.contains('unsure') ||
        condL.contains('unknown') ||
        condL.contains('cannot tell')) {
      return true;
    }
    return false;
  }

  Map<String, dynamic> toJson() => {
        'status': status,
        if (crop != null) 'crop': crop,
        if (condition != null) 'condition': condition,
        if (matchedClassCode != null) 'matched_class_code': matchedClassCode,
        if (isHealthy != null) 'is_healthy': isHealthy,
        'confidence': confidence,
        if (agreesWithMl != null) 'agrees_with_ml': agreesWithMl,
        'observations': observations,
        if (summary != null) 'summary': summary,
        if (error != null) 'error': error,
        if (modelName != null) 'model_name': modelName,
      };

  factory AiOpinion.fromJson(Map<String, dynamic> j) => AiOpinion(
        status: (j['status'] as String?) ?? 'error',
        crop: j['crop'] as String?,
        condition: j['condition'] as String?,
        matchedClassCode: j['matched_class_code'] as String?,
        isHealthy: j['is_healthy'] as bool?,
        confidence: ((j['confidence'] as String?) ?? 'low').toLowerCase(),
        agreesWithMl: j['agrees_with_ml'] is bool ? j['agrees_with_ml'] as bool : null,
        observations: [
          for (final item in (j['observations'] as List? ?? const [])) item.toString(),
        ],
        summary: j['summary'] as String?,
        error: j['error'] as String?,
        modelName: j['model_name'] as String?,
      );

  static AiOpinion? tryDecode(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      return AiOpinion.fromJson((jsonDecode(raw) as Map).cast<String, dynamic>());
    } catch (_) {
      return null;
    }
  }
}

class ScanConfirmation {
  const ScanConfirmation({
    required this.confirmed,
    required this.headline,
    required this.reason,
  });

  final bool confirmed;
  final String headline;
  final String reason;
}

/// Evaluates whether On-device ML and AI opinion confirm a single finding.
/// If they disagree or either is unsure, returns `confirmed: false` with `"Not confirmed"`.
ScanConfirmation evaluateConfirmation({
  required ScanRecord scan,
  required ConfidenceTier mlTier,
  AiOpinion? ai,
}) {
  final mlUnsure = scan.abstained || mlTier == ConfidenceTier.low;
  if (ai == null || !ai.isOk) {
    if (mlUnsure) {
      return const ScanConfirmation(
        confirmed: false,
        headline: 'Not confirmed',
        reason: 'On-device scan is unsure and AI verification is unavailable.',
      );
    }
    return const ScanConfirmation(
      confirmed: true,
      headline: 'On-device scan only',
      reason: 'AI opinion is unavailable; showing verified on-device model output.',
    );
  }

  if (mlUnsure) {
    return const ScanConfirmation(
      confirmed: false,
      headline: 'Not confirmed',
      reason: 'On-device model confidence is too low to confirm a condition.',
    );
  }

  if (ai.isUnsure) {
    return const ScanConfirmation(
      confirmed: false,
      headline: 'Not confirmed',
      reason: 'AI opinion is unsure about the leaf condition.',
    );
  }

  final codeDisagrees = ai.matchedClassCode != null &&
      ai.matchedClassCode!.isNotEmpty &&
      scan.predictedClass != null &&
      ai.matchedClassCode != scan.predictedClass;
  if (ai.agreesWithMl == false || codeDisagrees) {
    return const ScanConfirmation(
      confirmed: false,
      headline: 'Not confirmed',
      reason: 'On-device result and AI opinion disagree. Please retake a clearer photo or consult an expert.',
    );
  }

  return const ScanConfirmation(
    confirmed: true,
    headline: 'Confirmed by On-device & AI',
    reason: 'Both on-device model and AI visual check agree.',
  );
}

class AiVisionService {
  AiVisionService({
    Dio? dio,
    String? Function()? readBaseUrl,
    String? Function()? readModel,
    Future<String?> Function()? readApiKey,
  })  : _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 15),
              sendTimeout: const Duration(seconds: 25),
              receiveTimeout: const Duration(seconds: 35),
            )),
        _readBaseUrl = readBaseUrl,
        _readModel = readModel,
        _readApiKey = readApiKey;

  final Dio _dio;
  final String? Function()? _readBaseUrl;
  final String? Function()? _readModel;
  final Future<String?> Function()? _readApiKey;

  static const _transientStatusCodes = {429, 502, 503, 504, 520, 521, 522, 524};

  String get currentBaseUrl {
    final override = _readBaseUrl?.call()?.trim();
    return (override != null && override.isNotEmpty) ? override : AppConfig.aiBaseUrl.trim();
  }

  String get currentModel {
    final override = _readModel?.call()?.trim();
    return (override != null && override.isNotEmpty) ? override : AppConfig.aiModel.trim();
  }

  Future<String> _apiKey() async {
    final override = (await _readApiKey?.call())?.trim();
    return (override != null && override.isNotEmpty) ? override : AppConfig.aiApiKey.trim();
  }

  bool get isConfigured => currentBaseUrl.isNotEmpty && currentModel.isNotEmpty && (AppConfig.aiApiKey.isNotEmpty || _readApiKey != null);

  Future<String> testConnection() async {
    final key = await _apiKey();
    final base = currentBaseUrl.replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.tryParse(base);
    if (key.isEmpty || uri == null || uri.scheme != 'https') {
      return 'Missing HTTPS URL or API key.';
    }
    try {
      final resp = await _dio.get<dynamic>(
        '$base/models',
        options: Options(headers: {
          'Authorization': 'Bearer $key',
          'Accept': 'application/json',
          'User-Agent': 'CropCareAI/1.0',
        }),
      );
      return 'Connected (HTTP ${resp.statusCode}) to ${uri.host}.';
    } on DioException catch (e) {
      final code = e.response?.statusCode;
      if (code == 521 || code == 522 || code == 524) {
        return '${uri.host} origin server is down (HTTP $code). Retry later or switch AI URL.';
      }
      return code == null ? 'Offline or connection failed.' : '${uri.host} returned HTTP $code.';
    }
  }

  /// Strips all EXIF metadata from [imageBytes] and asks the configured multimodal model
  /// for a structured second opinion paired with the on-device ML result. Never sends/requests dosages.
  Future<AiOpinion> analyzeLeaf({
    required Uint8List imageBytes,
    required ScanRecord scan,
    required LabelMap labels,
  }) async {
    final key = await _apiKey();
    final baseUrl = currentBaseUrl;
    final modelName = currentModel;
    if (key.isEmpty || baseUrl.isEmpty || modelName.isEmpty) {
      return const AiOpinion(status: 'unconfigured', error: 'AI scan credentials are not configured.');
    }
    final uri = Uri.tryParse(baseUrl);
    if (uri == null || uri.scheme != 'https') {
      return const AiOpinion(status: 'error', error: 'AI endpoint must use HTTPS.');
    }

    final stripped = await compute(privacySafeJpeg, imageBytes);
    if (stripped == null) {
      return AiOpinion(status: 'error', error: 'Could not encode image for AI check.', modelName: modelName);
    }

    final b64 = base64Encode(stripped);
    final topLabel = scan.predictedClass == null ? 'uncertain' : labels.displayNameOf(scan.predictedClass);
    final allowedCodes = labels.codes.join(', ');
    final top3 = topKPredictions(scan.probabilities, k: 3)
        .map((e) => e.$1 < labels.codes.length
            ? '${labels.codes[e.$1]} (${(e.$2 * 100).toStringAsFixed(1)}%)'
            : 'class_${e.$1}')
        .join(', ');

    final prompt = '''Inspect this leaf photo carefully and compare with the on-device ML result.
On-device ML summary:
- Top class: ${scan.predictedClass ?? 'none'} ($topLabel)
- Confidence: ${(scan.confidence * 100).toStringAsFixed(1)}%
- Abstained (unsure): ${scan.abstained}
- Top 3 probabilities: $top3
Allowed class codes: $allowedCodes

Rules:
1. Reply strictly with one JSON object (no markdown fences).
2. Keys: "crop" (string), "condition" (string), "matched_class_code" (one of the allowed class codes, or null if unsure/other), "is_healthy" (boolean or null), "confidence" ("low"|"medium"|"high"), "agrees_with_ml" (boolean), "observations" (array of 2-3 short visual strings), "summary" (1-2 sentences).
3. If the leaf is unclear, blurry, or not clearly identifiable, set "confidence": "low".
4. Do NOT recommend pesticides, fungicides, chemicals, or dosages.''';

    final base = baseUrl.replaceAll(RegExp(r'/+$'), '');
    final payload = {
      'model': modelName,
      'temperature': 0.0,
      'max_tokens': 350,
      'messages': [
        {
          'role': 'user',
          'content': [
            {'type': 'text', 'text': prompt},
            {
              'type': 'image_url',
              'image_url': {'url': 'data:image/jpeg;base64,$b64'},
            },
          ],
        },
      ],
    };

    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final resp = await _dio.post<Map<String, dynamic>>(
          '$base/chat/completions',
          options: Options(headers: {
            'Authorization': 'Bearer $key',
            'Content-Type': 'application/json',
            'Accept': 'application/json',
            'User-Agent': 'CropCareAI/1.0',
          }),
          data: payload,
        );

        final choices = resp.data?['choices'] as List?;
        final content = (choices?.firstOrNull as Map?)?['message']?['content']?.toString() ?? '';
        final parsed = _extractJson(content);
        if (parsed == null) {
          return AiOpinion(
            status: 'error',
            error: 'AI returned an unreadable response.',
            modelName: modelName,
          );
        }

        final rawCode = parsed['matched_class_code']?.toString();
        final validCode = rawCode != null && labels.codes.contains(rawCode) ? rawCode : null;

        return AiOpinion(
          status: 'ok',
          crop: parsed['crop']?.toString(),
          condition: parsed['condition']?.toString(),
          matchedClassCode: validCode,
          isHealthy: parsed['is_healthy'] is bool ? parsed['is_healthy'] as bool : null,
          confidence: (parsed['confidence']?.toString() ?? 'low').toLowerCase(),
          agreesWithMl: parsed['agrees_with_ml'] is bool ? parsed['agrees_with_ml'] as bool : null,
          observations: [
            for (final o in (parsed['observations'] as List? ?? const []).take(4)) o.toString(),
          ],
          summary: parsed['summary']?.toString(),
          modelName: modelName,
        );
      } on DioException catch (e) {
        final code = e.response?.statusCode;
        if (attempt == 0 && code != null && _transientStatusCodes.contains(code)) {
          await Future<void>.delayed(const Duration(milliseconds: 900));
          continue;
        }
        if (code != null && (code == 521 || code == 522 || code == 524 || code == 502 || code == 503)) {
          return AiOpinion(
            status: 'error',
            error: 'AI cloud server (${uri.host}) is temporarily offline (HTTP $code). Showing on-device ML result — retry shortly or switch AI server in Settings.',
            modelName: modelName,
          );
        }
        return AiOpinion(
          status: 'error',
          error: code == null ? 'Offline or AI timeout.' : 'AI service returned HTTP $code.',
          modelName: modelName,
        );
      } catch (_) {
        return AiOpinion(
          status: 'error',
          error: 'AI check failed.',
          modelName: modelName,
        );
      }
    }
    return AiOpinion(status: 'error', error: 'AI service unavailable.', modelName: modelName);
  }

  static Map<String, dynamic>? _extractJson(String text) {
    final clean = text.trim();
    try {
      final decoded = jsonDecode(clean);
      if (decoded is Map) return decoded.cast<String, dynamic>();
    } catch (_) {}
    final start = clean.indexOf('{');
    final end = clean.lastIndexOf('}');
    if (start >= 0 && end > start) {
      try {
        final decoded = jsonDecode(clean.substring(start, end + 1));
        if (decoded is Map) return decoded.cast<String, dynamic>();
      } catch (_) {}
    }
    return null;
  }
}
