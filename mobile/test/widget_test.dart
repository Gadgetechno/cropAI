import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:cropcare/core/strings.dart';
import 'package:cropcare/domain/decision_engine.dart';
import 'package:cropcare/domain/knowledge_base.dart';
import 'package:cropcare/domain/label_map.dart';
import 'package:cropcare/ml/abstention.dart';
import 'package:cropcare/ml/image_quality.dart';
import 'package:cropcare/ml/preprocess.dart';
import 'package:image/image.dart' as img;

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

    // Visually similar classes -> medium confidence
    final similarProbs = [0.35, 0.48, 0.17];
    expect(confidenceTierOf(confidence: 0.58, abstained: false, probabilities: similarProbs), ConfidenceTier.medium);

    final lowConf = decideAbstention([0.4, 0.5, 0.1], 0.7, goodQuality);
    expect(lowConf.abstained, true);
    expect(lowConf.reason, 'low_confidence');
    expect(confidenceTierOf(confidence: 0.4, abstained: true, probabilities: [0.4, 0.3, 0.3]), ConfidenceTier.low);

    final top = topKPredictions(probs, k: 2);
    expect(top.length, 2);
    expect(top.first.$1, 1);

    // 11th class (index 10) "not_a_tomato_leaf" must always abstain cleanly
    final probs11 = [0.02, 0.02, 0.02, 0.02, 0.02, 0.02, 0.02, 0.02, 0.02, 0.02, 0.80];
    final nonLeaf = decideAbstention(probs11, 0.7, goodQuality);
    expect(nonLeaf.abstained, true);
    expect(nonLeaf.topIndex, 10);
    expect(nonLeaf.reason, 'not_a_tomato_leaf');
    expect(S.abstainReasons.containsKey('not_a_tomato_leaf'), true);
  });

  test('LabelMap and DecisionEngine work consistently', () {
    final labels = LabelMap(
      cropCode: 'tomato',
      displayName: 'Tomato',
      version: 'tomato-v1',
      classes: const [
        LabelClass(0, 'tomato_healthy', 'Healthy', true),
        LabelClass(1, 'tomato_late_blight', 'Late blight', false),
      ],
    );
    expect(
      DecisionEngine.diagnosisState(
        hasScan: true,
        abstained: false,
        predictedClass: 'tomato_healthy',
        labels: labels,
      ),
      'healthy',
    );
    expect(
      DecisionEngine.diagnosisState(
        hasScan: true,
        abstained: false,
        predictedClass: 'tomato_late_blight',
        labels: labels,
      ),
      'disease',
    );
    expect(S.appName, 'CropCare AI');
  });

  test('KnowledgeBase offline RAG resolves active diagnosis and follow-up', () {
    final raw = File('assets/shared/knowledge_base.json').readAsStringSync();
    final kb = KnowledgeBase.fromJson(jsonDecode(raw) as Map<String, dynamic>);

    final ans = kb.answerOffline(
      message: 'How can I treat it?',
      predictedClass: 'tomato_early_blight',
      confidence: 0.82,
      abstained: false,
    );
    expect(ans.topic, 'tomato_early_blight');
    expect(ans.reply.contains('Treatment'), true);
    expect(ans.sources.isNotEmpty, true);

    final uncertain = kb.answerOffline(
      message: 'What disease is this?',
      abstained: true,
      confidence: 0.32,
    );
    expect(uncertain.topic, 'uncertain_diagnosis');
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
    // Uniform gray (128/255 = 0.50196) should normalize cleanly without aliasing
    final expectedR = (128.0 / 255.0 - 0.485) / 0.229;
    expect((tensor[0] - expectedR).abs() < 0.01, true);
  });
}
