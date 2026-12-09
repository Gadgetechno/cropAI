import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cropcare/core/config.dart';
import 'package:cropcare/core/strings.dart';
import 'package:cropcare/data/local_db.dart';
import 'package:cropcare/domain/knowledge_base.dart';
import 'package:cropcare/domain/label_map.dart';
import 'package:cropcare/ml/abstention.dart';
import 'package:cropcare/ml/ai_vision.dart';
import 'package:cropcare/ml/image_quality.dart';
import 'package:cropcare/ml/preprocess.dart';
import 'package:image/image.dart' as img;

class _FakeHttpAdapter implements HttpClientAdapter {
  _FakeHttpAdapter(this.handler);
  final Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) =>
      handler(options);

  @override
  void close({bool force = false}) {}
}

void main() {
  test('Abstention logic and 3-tier confidence classification', () {
    const goodQuality = QualityReport(
      width: 640,
      height: 640,
      brightness: 0.5,
      sharpness: 100.0,
      leafCoverage: 0.6,
      flags: [],
    );
    final probs = [0.1, 0.85, 0.05];
    final ok = decideAbstention(probs, 0.7, goodQuality);
    expect(ok.abstained, false);
    expect(ok.topIndex, 1);
    expect(confidenceTierOf(confidence: 0.85, abstained: false, probabilities: probs), ConfidenceTier.high);

    final similarProbs = [0.35, 0.48, 0.17];
    expect(confidenceTierOf(confidence: 0.58, abstained: false, probabilities: similarProbs), ConfidenceTier.medium);

    final lowConf = decideAbstention([0.4, 0.5, 0.1], 0.7, goodQuality);
    expect(lowConf.abstained, true);
    expect(lowConf.reason, 'low_confidence');
    expect(confidenceTierOf(confidence: 0.4, abstained: true, probabilities: [0.4, 0.3, 0.3]), ConfidenceTier.low);

    final top = topKPredictions(probs, k: 2);
    expect(top.length, 2);
    expect(top.first.$1, 1);
  });

  test('25-class PlantDoc label map and KnowledgeBase coverage behave cleanly', () {
    final lmRaw = File('assets/shared/label_map_plantdoc.json').readAsStringSync();
    final lm = LabelMap.fromJson(jsonDecode(lmRaw) as Map<String, dynamic>);
    expect(lm.classes.length, 25);

    final kbRaw = File('assets/shared/knowledge_base.json').readAsStringSync();
    final kb = KnowledgeBase.fromJson(jsonDecode(kbRaw) as Map<String, dynamic>);
    // Every diseased PlantDoc class should now have verified KB guidance
    for (final c in lm.classes) {
      if (!c.isHealthy) {
        expect(kb.byCode(c.code), isNotNull, reason: 'Missing KB guidance for ${c.code}');
      }
    }
    // ResultScreen must never show raw KB-missing dev warning
    final resultSrc = File('lib/screens/result_screen.dart').readAsStringSync();
    expect(resultSrc.contains('Crop Not Covered in Treatment Knowledge Base'), false);
    expect(resultSrc.contains('knowledge_base.json'), false);
    expect(S.appName, 'CropCare AI');
  });

  test('AI scan confirmation returns Not confirmed on disagreement or uncertainty', () {
    final scan = ScanRecord(
      clientId: 's1',
      cropCode: 'plantdoc',
      imagePath: '',
      predictedClass: 'tomato_early_blight',
      confidence: 0.86,
      abstained: false,
      qualityFlags: const [],
      probabilities: const [0.04, 0.86, 0.10],
      modelVersion: 'test',
      capturedAt: DateTime.now().toUtc(),
    );

    // Agree + confident
    final agreed = evaluateConfirmation(
      scan: scan,
      mlTier: ConfidenceTier.high,
      ai: const AiOpinion(
        status: 'ok',
        isPlantLeaf: true,
        crop: 'Tomato',
        condition: 'Early Blight',
        matchedClassCode: 'tomato_early_blight',
        confidence: 'high',
        agreesWithMl: true,
      ),
    );
    expect(agreed.confirmed, true);

    // Arbitrary untrained leaf (e.g., Mango) analyzed cleanly by AI even when local TFLite guessed tomato
    final untrainedLeaf = evaluateConfirmation(
      scan: scan,
      mlTier: ConfidenceTier.high,
      ai: const AiOpinion(
        status: 'ok',
        isPlantLeaf: true,
        crop: 'Mango',
        condition: 'Anthracnose Leaf Spot',
        matchedClassCode: null,
        confidence: 'high',
        agreesWithMl: false,
      ),
    );
    expect(untrainedLeaf.confirmed, true);
    expect(untrainedLeaf.headline, 'AI Leaf Analysis Complete');

    // Non-leaf / blurry photo -> prompt to retake
    final nonLeaf = evaluateConfirmation(
      scan: scan,
      mlTier: ConfidenceTier.high,
      ai: const AiOpinion(
        status: 'ok',
        isPlantLeaf: false,
        crop: 'Unknown',
        condition: 'Not a plant leaf',
        confidence: 'low',
      ),
    );
    expect(nonLeaf.confirmed, false);
    expect(nonLeaf.headline, 'Not a Plant Leaf');

    // AI unsure -> unclear leaf
    final aiUnsure = evaluateConfirmation(
      scan: scan,
      mlTier: ConfidenceTier.high,
      ai: const AiOpinion(
        status: 'ok',
        isPlantLeaf: true,
        crop: 'Tomato',
        condition: 'Uncertain',
        confidence: 'low',
      ),
    );
    expect(aiUnsure.confirmed, false);
    expect(aiUnsure.headline, 'Unclear Leaf Image');

    // AI offline/error -> ML scanning still works
    final aiOffline = evaluateConfirmation(
      scan: scan,
      mlTier: ConfidenceTier.high,
      ai: const AiOpinion(status: 'error', error: 'Offline'),
    );
    expect(aiOffline.confirmed, true);
    expect(aiOffline.headline, 'On-device scan only');
  });

  test('Private LAN HTTP allowed in release mode while public HTTP stays blocked', () {
    expect(AppConfig.isAllowedServerUrl('https://api.example.com', releaseMode: true), true);
    expect(AppConfig.isAllowedServerUrl('http://172.21.161.176:8000', releaseMode: true), true);
    expect(AppConfig.isAllowedServerUrl('http://192.168.1.42:8000', releaseMode: true), true);
    expect(AppConfig.isAllowedServerUrl('http://10.0.0.5:8000', releaseMode: true), true);
    expect(AppConfig.isAllowedServerUrl('http://public-site.com:8000', releaseMode: true), false);
    expect(AppConfig.isAllowedServerUrl('http://public-site.com:8000', releaseMode: false), true);
  });

  test('Antialiased preprocess produces expected NHWC tensor shape and values', () {
    final testImg = img.Image(width: 400, height: 300);
    for (var y = 0; y < 300; y++) {
      for (var x = 0; x < 400; x++) {
        testImg.setPixelRgb(x, y, 128, 128, 128);
      }
    }
    final tensor = toModelInput(
      testImg,
      size: 224,
      resizeShorterTo: 256,
      mean: const [0.485, 0.456, 0.406],
      std: const [0.229, 0.224, 0.225],
    );
    expect(tensor.length, 224 * 224 * 3);
    final expectedR = (128.0 / 255.0 - 0.485) / 0.229;
    expect((tensor[0] - expectedR).abs() < 0.01, true);
  });

  test('AiVisionService retries transient HTTP 521 and reports friendly offline error on persistent 521', () async {
    final lmRaw = File('assets/shared/label_map_plantdoc.json').readAsStringSync();
    final lm = LabelMap.fromJson(jsonDecode(lmRaw) as Map<String, dynamic>);
    final testImg = img.Image(width: 64, height: 64);
    final jpgBytes = Uint8List.fromList(img.encodeJpg(testImg));
    final scan = ScanRecord(
      clientId: 'ai1',
      cropCode: 'plantdoc',
      imagePath: '',
      predictedClass: 'tomato_healthy',
      confidence: 0.9,
      abstained: false,
      qualityFlags: const [],
      probabilities: const [0.9],
      modelVersion: 'test',
      capturedAt: DateTime.now().toUtc(),
    );

    // 1. First attempt returns 521, second attempt succeeds with 200
    var calls = 0;
    final dioRetry = Dio()
      ..httpClientAdapter = _FakeHttpAdapter((_) async {
        calls++;
        if (calls == 1) {
          return ResponseBody.fromString('error code: 521', 521);
        }
        return ResponseBody.fromString(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'content': jsonEncode({
                    'is_plant_leaf': true,
                    'crop': 'Mango',
                    'condition': 'Anthracnose Leaf Spot',
                    'health_status': 'Diseased',
                    'matched_class_code': null,
                    'is_healthy': false,
                    'confidence': 'high',
                    'agrees_with_ml': false,
                    'observations': ['Dark brown irregular necrotic patches near leaf tip'],
                    'likely_causes': ['Colletotrichum fungal leaf spot favored by humid foliage'],
                    'care_and_management': ['Remove and dispose of heavily blighted leaves'],
                    'prevention_tips': ['Improve canopy airflow and avoid overhead evening watering'],
                    'summary': 'Mango leaf showing dark necrotic spotting consistent with anthracnose.',
                  }),
                },
              },
            ],
          }),
          200,
          headers: {Headers.contentTypeHeader: ['application/json']},
        );
      });
    final svcOk = AiVisionService(
      dio: dioRetry,
      readBaseUrl: () => 'https://api.example.com/v1',
      readModel: () => 'test-model',
      readApiKey: () async => 'test-key',
    );
    final resOk = await svcOk.analyzeLeaf(imageBytes: jpgBytes, scan: scan, labels: lm);
    expect(calls, 2);
    expect(resOk.isOk, true);
    expect(resOk.crop, 'Mango');
    expect(resOk.causes.length, 1);
    expect(resOk.careSteps.length, 1);
    expect(resOk.preventionTips.length, 1);
    expect(resOk.matchedClassCode, null);

    // 2. Persistent 521 degrades gracefully without throwing
    final dio521 = Dio()
      ..httpClientAdapter = _FakeHttpAdapter((_) async => ResponseBody.fromString('error code: 521', 521));
    final svcDown = AiVisionService(
      dio: dio521,
      readBaseUrl: () => 'https://api.example.com/v1',
      readModel: () => 'test-model',
      readApiKey: () async => 'test-key',
    );
    final resDown = await svcDown.analyzeLeaf(imageBytes: jpgBytes, scan: scan, labels: lm);
    expect(resDown.status, 'error');
    expect(resDown.error!.contains('521'), true);
    expect(resDown.error!.contains('Settings'), true);
  });
}
