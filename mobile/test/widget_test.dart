import 'package:flutter_test/flutter_test.dart';
import 'package:cropcare/core/strings.dart';
import 'package:cropcare/domain/decision_engine.dart';
import 'package:cropcare/domain/label_map.dart';
import 'package:cropcare/ml/abstention.dart';
import 'package:cropcare/ml/image_quality.dart';

void main() {
  test('Abstention logic rejects low confidence and poor quality', () {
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

    final lowConf = decideAbstention([0.4, 0.5, 0.1], 0.7, goodQuality);
    expect(lowConf.abstained, true);
    expect(lowConf.reason, 'low_confidence');

    const badQuality = QualityReport(
      width: 640,
      height: 640,
      brightness: 0.05,
      sharpness: 100.0,
      leafCoverage: 0.6,
      flags: ['too_dark'],
    );
    final dark = decideAbstention(probs, 0.7, badQuality);
    expect(dark.abstained, true);
    expect(dark.reason, 'poor_image_quality');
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
}
