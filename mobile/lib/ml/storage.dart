import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'preprocess.dart';

/// Re-encodes a scan photo for local history: EXIF orientation applied, all EXIF metadata (including any
/// GPS position) dropped, longest side <= 1024 px. Runs in a background isolate via `compute`.
Uint8List? privacySafeJpeg(Uint8List bytes) {
  final image = decodeOriented(bytes);
  if (image == null) return null;
  final longest = image.width > image.height ? image.width : image.height;
  final out = longest > 1024
      ? img.copyResize(image,
          width: image.width >= image.height ? 1024 : null,
          height: image.height > image.width ? 1024 : null,
          interpolation: img.Interpolation.average)
      : image;
  out.exif = img.ExifData();
  return img.encodeJpg(out, quality: 85);
}
