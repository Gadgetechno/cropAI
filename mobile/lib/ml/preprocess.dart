import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Decode and apply EXIF orientation (camera photos are often rotated).
img.Image? decodeOriented(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return null;
  return img.bakeOrientation(decoded);
}

/// Python's round(): halves go to the nearest even integer (torchvision CenterCrop uses it).
int roundHalfEven(double v) {
  final f = v.floor();
  final diff = v - f;
  if (diff > 0.5) return f + 1;
  if (diff < 0.5) return f;
  return f.isEven ? f : f + 1;
}

/// Separable antialiased bilinear (tent-filter) resize matching PIL/torchvision `Resize(..., BILINEAR)`.
img.Image _antialiasedBilinearResize(img.Image src, int dstW, int dstH) {
  if (src.width == dstW && src.height == dstH) return src;
  final sw = src.width, sh = src.height;

  // Horizontal pass into float64 RGB buffer [sh * dstW * 3]
  final horiz = Float64List(sh * dstW * 3);
  final scaleX = sw / dstW;
  final supportX = scaleX > 1.0 ? scaleX : 1.0;

  for (var dx = 0; dx < dstW; dx++) {
    final center = (dx + 0.5) * scaleX - 0.5;
    final start = math.max(0, (center - supportX).ceil());
    final end = math.min(sw - 1, (center + supportX).floor());
    final weights = Float64List(end - start + 1);
    var wSum = 0.0;
    for (var sx = start; sx <= end; sx++) {
      final w = math.max(0.0, 1.0 - (sx - center).abs() / supportX);
      weights[sx - start] = w;
      wSum += w;
    }
    for (var sy = 0; sy < sh; sy++) {
      var r = 0.0, g = 0.0, b = 0.0;
      for (var sx = start; sx <= end; sx++) {
        final w = weights[sx - start] / wSum;
        final p = src.getPixel(sx, sy);
        r += p.rNormalized * w;
        g += p.gNormalized * w;
        b += p.bNormalized * w;
      }
      final idx = (sy * dstW + dx) * 3;
      horiz[idx] = r;
      horiz[idx + 1] = g;
      horiz[idx + 2] = b;
    }
  }

  // Vertical pass into uint8 Image
  final out = img.Image(width: dstW, height: dstH);
  final scaleY = sh / dstH;
  final supportY = scaleY > 1.0 ? scaleY : 1.0;

  for (var dy = 0; dy < dstH; dy++) {
    final center = (dy + 0.5) * scaleY - 0.5;
    final start = math.max(0, (center - supportY).ceil());
    final end = math.min(sh - 1, (center + supportY).floor());
    final weights = Float64List(end - start + 1);
    var wSum = 0.0;
    for (var sy = start; sy <= end; sy++) {
      final w = math.max(0.0, 1.0 - (sy - center).abs() / supportY);
      weights[sy - start] = w;
      wSum += w;
    }
    for (var dx = 0; dx < dstW; dx++) {
      var r = 0.0, g = 0.0, b = 0.0;
      for (var sy = start; sy <= end; sy++) {
        final w = weights[sy - start] / wSum;
        final idx = (sy * dstW + dx) * 3;
        r += horiz[idx] * w;
        g += horiz[idx + 1] * w;
        b += horiz[idx + 2] * w;
      }
      out.setPixelRgb(
        dx,
        dy,
        (r * 255.0).round().clamp(0, 255),
        (g * 255.0).round().clamp(0, 255),
        (b * 255.0).round().clamp(0, 255),
      );
    }
  }
  return out;
}

/// Mirrors the Python eval transform (ml/src/cropcare_ml/data.py):
/// resize shorter side (antialiased bilinear) -> center crop -> /255 -> (x - mean) / std, packed NHWC float32.
Float32List toModelInput(
  img.Image src, {
  required int size,
  required int resizeShorterTo,
  required List<double> mean,
  required List<double> std,
}) {
  final portrait = src.width <= src.height;
  final short = portrait ? src.width : src.height;
  final long = portrait ? src.height : src.width;
  final newLong = (resizeShorterTo * long / short).floor(); // torchvision truncates
  final w = portrait ? resizeShorterTo : newLong;
  final h = portrait ? newLong : resizeShorterTo;

  final resized = _antialiasedBilinearResize(src, w, h);
  assert(resizeShorterTo >= size, 'resize_shorter_to must be >= crop size');
  final left = roundHalfEven((w - size) / 2);
  final top = roundHalfEven((h - size) / 2);
  final crop = img.copyCrop(resized, x: left, y: top, width: size, height: size);

  final out = Float32List(size * size * 3);
  var i = 0;
  for (var y = 0; y < size; y++) {
    for (var x = 0; x < size; x++) {
      final p = crop.getPixel(x, y);
      out[i++] = (p.rNormalized - mean[0]) / std[0];
      out[i++] = (p.gNormalized - mean[1]) / std[1];
      out[i++] = (p.bNormalized - mean[2]) / std[2];
    }
  }
  return out;
}
