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
    this.isPlantLeaf,
    this.crop,
    this.condition,
    this.healthStatus,
    this.matchedClassCode,
    this.isHealthy,
    this.confidence = 'low',
    this.agreesWithMl,
    this.observations = const [],
    this.causes = const [],
    this.careSteps = const [],
    this.preventionTips = const [],
    this.summary,
    this.error,
    this.modelName,
  });

  final String status; // 'ok' | 'unconfigured' | 'error'
  final bool? isPlantLeaf;
  final String? crop;
  final String? condition;
  final String? healthStatus; // 'Healthy' | 'Diseased' | 'Stressed' | 'Unclear'
  final String? matchedClassCode;
  final bool? isHealthy;
  final String confidence; // 'low' | 'medium' | 'high'
  final bool? agreesWithMl;
  final List<String> observations;
  final List<String> causes;
  final List<String> careSteps;
  final List<String> preventionTips;
  final String? summary;
  final String? error;
  final String? modelName;

  bool get isOk => status == 'ok';

  bool get isUnsure {
    if (!isOk) return true;
    if (isPlantLeaf == false) return true;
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

  String get resolvedHealthBadge {
    if (healthStatus != null && healthStatus!.trim().isNotEmpty) return healthStatus!.trim();
    if (isHealthy == true) return 'Healthy';
    if (isHealthy == false) return 'Diseased';
    return isUnsure ? 'Unclear' : 'Analyzed';
  }

  Map<String, dynamic> toJson() => {
        'status': status,
        if (isPlantLeaf != null) 'is_plant_leaf': isPlantLeaf,
        if (crop != null) 'crop': crop,
        if (condition != null) 'condition': condition,
        if (healthStatus != null) 'health_status': healthStatus,
        if (matchedClassCode != null) 'matched_class_code': matchedClassCode,
        if (isHealthy != null) 'is_healthy': isHealthy,
        'confidence': confidence,
        if (agreesWithMl != null) 'agrees_with_ml': agreesWithMl,
        'observations': observations,
        'likely_causes': causes,
        'care_and_management': careSteps,
        'prevention_tips': preventionTips,
        if (summary != null) 'summary': summary,
        if (error != null) 'error': error,
        if (modelName != null) 'model_name': modelName,
      };

  static List<String> _strList(Object? raw) => [
        for (final item in (raw as List? ?? const []))
          if (item != null && item.toString().trim().isNotEmpty) item.toString().trim(),
      ];

  factory AiOpinion.fromJson(Map<String, dynamic> j) => AiOpinion(
        status: (j['status'] as String?) ?? 'error',
        isPlantLeaf: j['is_plant_leaf'] is bool ? j['is_plant_leaf'] as bool : null,
        crop: j['crop'] as String?,
        condition: j['condition'] as String?,
        healthStatus: j['health_status'] as String?,
        matchedClassCode: j['matched_class_code'] as String?,
        isHealthy: j['is_healthy'] is bool ? j['is_healthy'] as bool : null,
        confidence: ((j['confidence'] as String?) ?? 'low').toLowerCase(),
        agreesWithMl: j['agrees_with_ml'] is bool ? j['agrees_with_ml'] as bool : null,
        observations: _strList(j['observations']),
        causes: _strList(j['likely_causes']),
        careSteps: _strList(j['care_and_management']),
        preventionTips: _strList(j['prevention_tips']),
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

/// Evaluates diagnostic readiness combining AI Vision (which supports arbitrary plant species)
/// and on-device TFLite (which supports offline 25-class screening).
ScanConfirmation evaluateConfirmation({
  required ScanRecord scan,
  required ConfidenceTier mlTier,
  AiOpinion? ai,
}) {
  if (ai != null && ai.isOk) {
    if (ai.isPlantLeaf == false) {
      return const ScanConfirmation(
        confirmed: false,
        headline: 'Not a Plant Leaf',
        reason: 'AI vision could not detect a plant leaf clearly. Please capture a single clear leaf.',
      );
    }
    if (ai.isUnsure) {
      return ScanConfirmation(
        confirmed: false,
        headline: 'Unclear Leaf Image',
        reason: (ai.summary != null && ai.summary!.isNotEmpty)
            ? ai.summary!
            : 'AI vision was uncertain from this photo. Retake in bright natural light.',
      );
    }
    final agreed = ai.matchedClassCode != null &&
        ai.matchedClassCode == scan.predictedClass &&
        !scan.abstained &&
        mlTier != ConfidenceTier.low;
    return ScanConfirmation(
      confirmed: true,
      headline: agreed ? 'Confirmed by AI & On-Device Model' : 'AI Leaf Analysis Complete',
      reason: agreed
          ? 'Both AI vision and the on-device model identified the same condition.'
          : 'Analyzed directly from leaf visual symptoms by AI Vision.',
    );
  }

  final mlUnsure = scan.abstained || mlTier == ConfidenceTier.low;
  if (mlUnsure) {
    return const ScanConfirmation(
      confirmed: false,
      headline: 'Not confirmed',
      reason: 'On-device scan confidence is low and AI vision is offline/unavailable.',
    );
  }
  return const ScanConfirmation(
    confirmed: true,
    headline: 'On-device scan only',
    reason: 'AI opinion is unavailable; showing verified on-device model output.',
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

    final prompt = '''You are an expert agronomist and plant pathologist inspecting this uploaded leaf photo.
Analyze the ACTUAL leaf shown in the image directly—the plant species does NOT have to be in the local 25-class list below. Ignore the local model guess whenever the photo shows a different plant or condition.

Local 25-class on-device screening hint (for reference only):
- Top class: ${scan.predictedClass ?? 'none'} ($topLabel) at ${(scan.confidence * 100).toStringAsFixed(1)}%
- Abstained: ${scan.abstained}
- Top 3: $top3
Known local class codes (only set matched_class_code if the photo genuinely matches one): $allowedCodes

Rules:
1. Reply strictly with one valid JSON object (no markdown fences).
2. Keys:
   - "is_plant_leaf": boolean (false if not foliage / unrecognizable blur)
   - "crop": string (plant/crop species visible, e.g. "Mango", "Rose", "Tomato", or "Unknown leaf")
   - "condition": string (clear concise condition, e.g. "Anthracnose Leaf Spot", "Powdery Mildew", "Healthy Foliage", or "Unclear image")
   - "health_status": "Healthy" | "Diseased" | "Stressed" | "Unclear"
   - "matched_class_code": matching string from Known local class codes OR null
   - "is_healthy": boolean or null
   - "confidence": "low" | "medium" | "high"
   - "agrees_with_ml": boolean
   - "summary": 2-3 clear factual sentences describing what the image shows
   - "observations": array of 3-4 concrete visible leaf features/symptoms (spot shape, margins, halos, discoloration, pests)
   - "likely_causes": array of 2-3 likely biotic or abiotic causes & favorable conditions (worded honestly without overclaiming)
   - "care_and_management": array of 3-4 practical safe cultural/sanitation/biocontrol actions (NEVER invent pesticide brand names or chemical dosages)
   - "prevention_tips": array of 2-3 prevention practices and when to consult a local agricultural officer / KVK
3. If blurry or not a leaf, set "confidence": "low" and explain clearly in "summary".''';

    final base = baseUrl.replaceAll(RegExp(r'/+$'), '');
    final payload = {
      'model': modelName,
      'temperature': 0.1,
      'max_tokens': 750,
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

    for (var attempt = 0; attempt < 3; attempt++) {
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
          isPlantLeaf: parsed['is_plant_leaf'] is bool ? parsed['is_plant_leaf'] as bool : null,
          crop: parsed['crop']?.toString(),
          condition: parsed['condition']?.toString(),
          healthStatus: parsed['health_status']?.toString(),
          matchedClassCode: validCode,
          isHealthy: parsed['is_healthy'] is bool ? parsed['is_healthy'] as bool : null,
          confidence: (parsed['confidence']?.toString() ?? 'low').toLowerCase(),
          agreesWithMl: parsed['agrees_with_ml'] is bool ? parsed['agrees_with_ml'] as bool : null,
          observations: AiOpinion._strList(parsed['observations']).take(5).toList(),
          causes: AiOpinion._strList(parsed['likely_causes']).take(4).toList(),
          careSteps: AiOpinion._strList(parsed['care_and_management']).take(5).toList(),
          preventionTips: AiOpinion._strList(parsed['prevention_tips']).take(4).toList(),
          summary: parsed['summary']?.toString(),
          modelName: modelName,
        );
      } on DioException catch (e) {
        final code = e.response?.statusCode;
        if (attempt < 2 && code != null && _transientStatusCodes.contains(code)) {
          await Future<void>.delayed(Duration(milliseconds: 900 * (attempt + 1)));
          continue;
        }
        if (code != null && (code == 521 || code == 522 || code == 524 || code == 502 || code == 503)) {
          return AiOpinion(
            status: 'error',
            error: 'AI provider (${uri.host}) returned HTTP $code — origin server is down/overloaded right now. Tap Retry shortly or switch AI URL in Profile -> Settings.',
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
