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

/// Mirrors the Python eval transform (ml/src/cropcare_ml/data.py):
/// resize shorter side -> center crop -> /255 -> (x - mean) / std, packed NHWC float32.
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
  // torchvision/PIL bilinear resize is antialiased when shrinking; plain bilinear is not. Large camera
  // photos are first box-averaged down to 2x the target, which approximates the antialias filter.
  var source = src;
  if (short > 2 * resizeShorterTo) {
    final s = 2 * resizeShorterTo / short;
    source = img.copyResize(src,
        width: (src.width * s).round(), height: (src.height * s).round(), interpolation: img.Interpolation.average);
  }
  final resized = img.copyResize(source, width: w, height: h, interpolation: img.Interpolation.linear);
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
