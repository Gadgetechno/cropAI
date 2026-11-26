import 'image_quality.dart';

class AbstentionDecision {
  const AbstentionDecision({required this.topIndex, required this.confidence, required this.abstained, this.reason});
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
  } else if (!(conf >= threshold)) {
    reason = 'low_confidence';
  }
  return AbstentionDecision(topIndex: top, confidence: conf, abstained: reason != null, reason: reason);
}
