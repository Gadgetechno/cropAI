import 'dart:math' as math;

import 'package:image/image.dart' as img;

/// Provisional thresholds. They MUST be tuned on real phone photos (field test set) and reported;
/// they are heuristics, not validated detectors.
class QualityThresholds {
  static const minShortSide = 224;
  static const darkMean = 0.16; // mean luminance (0..1)
  static const brightMean = 0.90;
  static const blurLaplacianVar = 40.0; // on 0..255 grey at <=256 px
  static const lowLeafCoverage = 0.25;
  static const noLeafCoverage = 0.15; // stricter: at least 15% plant pixel coverage required
}

/// Flags that make the app abstain instead of showing a class.
const blockingQualityFlags = {'too_dark', 'too_bright', 'blurry', 'no_leaf_detected'};

class QualityReport {
  const QualityReport({
    required this.width,
    required this.height,
    required this.brightness,
    required this.sharpness,
    required this.leafCoverage,
    required this.flags,
  });

  final int width;
  final int height;
  final double brightness;
  final double sharpness;
  final double leafCoverage;
  final List<String> flags;

  bool get blocking => flags.any(blockingQualityFlags.contains);
}

img.Image _downscale(img.Image src, int maxSide) {
  final longest = math.max(src.width, src.height);
  if (longest <= maxSide) return src;
  final s = maxSide / longest;
  return img.copyResize(src,
      width: math.max(1, (src.width * s).round()),
      height: math.max(1, (src.height * s).round()),
      interpolation: img.Interpolation.average);
}

/// "Plant-like" pixel: yellow-to-green hue (incl. brown lesions), reasonably saturated and lit.
/// Stricter: require higher saturation to avoid false positives from random images.
bool _isPlantPixel(double r, double g, double b) {
  final maxC = math.max(r, math.max(g, b));
  final minC = math.min(r, math.min(g, b));
  final v = maxC;
  final delta = maxC - minC;
  if (v < 0.20 || maxC == 0) return false; // require reasonable brightness
  final s = delta / maxC;
  if (s < 0.35 || delta == 0) return false; // stricter saturation requirement (was 0.20)
  double h;
  if (maxC == r) {
    h = 60 * (((g - b) / delta) % 6);
  } else if (maxC == g) {
    h = 60 * (((b - r) / delta) + 2);
  } else {
    h = 60 * (((r - g) / delta) + 4);
  }
  if (h < 0) h += 360;
  return h >= 15 && h <= 170; // green-to-yellow hue range
}

QualityReport assessQuality(img.Image src) {
  final small = _downscale(src, 256);
  final w = small.width, h = small.height;
  final grey = List<double>.filled(w * h, 0);
  var lumSum = 0.0;
  var plant = 0;
  var i = 0;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final p = small.getPixel(x, y);
      final r = p.rNormalized.toDouble(), g = p.gNormalized.toDouble(), b = p.bNormalized.toDouble();
      final lum = 0.299 * r + 0.587 * g + 0.114 * b;
      grey[i++] = lum * 255;
      lumSum += lum;
      if (_isPlantPixel(r, g, b)) plant++;
    }
  }
  final n = w * h;
  final brightness = lumSum / n;
  final coverage = plant / n;

  // Variance of the 4-neighbour Laplacian (higher = sharper).
  var sum = 0.0, sumSq = 0.0, count = 0;
  for (var y = 1; y < h - 1; y++) {
    for (var x = 1; x < w - 1; x++) {
      final c = y * w + x;
      final lap = grey[c - 1] + grey[c + 1] + grey[c - w] + grey[c + w] - 4 * grey[c];
      sum += lap;
      sumSq += lap * lap;
      count++;
    }
  }
  final sharpness = count == 0 ? 0.0 : (sumSq / count) - math.pow(sum / count, 2);

  final flags = <String>[
    if (math.min(src.width, src.height) < QualityThresholds.minShortSide) 'low_resolution',
    if (brightness < QualityThresholds.darkMean) 'too_dark',
    if (brightness > QualityThresholds.brightMean) 'too_bright',
    if (sharpness < QualityThresholds.blurLaplacianVar) 'blurry',
    if (coverage < QualityThresholds.noLeafCoverage)
      'no_leaf_detected'
    else if (coverage < QualityThresholds.lowLeafCoverage)
      'low_leaf_coverage',
  ];
  return QualityReport(
    width: src.width,
    height: src.height,
    brightness: brightness,
    sharpness: sharpness.toDouble(),
    leafCoverage: coverage,
    flags: flags,
  );
}
