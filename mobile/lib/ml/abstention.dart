import 'image_quality.dart';

enum ConfidenceTier { high, medium, low }

class AbstentionDecision {
  const AbstentionDecision({
    required this.topIndex,
    required this.confidence,
    required this.abstained,
    this.reason,
  });
  final int topIndex;
  final double confidence;
  final bool abstained;
  final String? reason;
}

/// Safe abstention: a class is only reported when image quality is acceptable AND the calibrated
/// confidence reaches the evidence-based threshold exported with the model.
AbstentionDecision decideAbstention(List<double> probs, double threshold, QualityReport quality) {
  var top = 0;
  for (var i = 1; i < probs.length; i++) {
    if (probs[i] > probs[top]) top = i;
  }
  final conf = probs.isEmpty ? 0.0 : probs[top];
  String? reason;
  if (quality.flags.contains('no_leaf_detected')) {
    reason = 'no_leaf_detected';
  } else if (quality.blocking) {
    reason = 'poor_image_quality';
  } else if (probs.length > 10 && top == 10) {
    reason = 'not_a_tomato_leaf';
  } else if (!(conf >= threshold)) {
    reason = 'low_confidence';
  }
  return AbstentionDecision(topIndex: top, confidence: conf, abstained: reason != null, reason: reason);
}

/// 3-tier confidence classification with ambiguity check between top-1 and top-2 classes.
ConfidenceTier confidenceTierOf({
  required double confidence,
  required bool abstained,
  required List<double> probabilities,
}) {
  if (abstained || confidence < 0.50) return ConfidenceTier.low;
  final sorted = [...probabilities]..sort((a, b) => b.compareTo(a));
  final margin = sorted.length >= 2 ? sorted[0] - sorted[1] : 1.0;
  if (confidence >= 0.75 && margin >= 0.15) return ConfidenceTier.high;
  return ConfidenceTier.medium;
}

/// Returns top-k (index, probability) pairs sorted descending.
List<(int, double)> topKPredictions(List<double> probabilities, {int k = 3}) {
  final indexed = <(int, double)>[
    for (var i = 0; i < probabilities.length; i++) (i, probabilities[i]),
  ]..sort((a, b) => b.$2.compareTo(a.$2));
  return indexed.take(k).toList();
}
