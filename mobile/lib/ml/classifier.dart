import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

import 'abstention.dart';
import 'image_quality.dart';
import 'preprocess.dart';

class ModelMeta {
  ModelMeta({
    required this.modelVersion,
    required this.cropCode,
    required this.labels,
    required this.size,
    required this.resizeShorterTo,
    required this.mean,
    required this.std,
    required this.abstainThreshold,
    required this.isPlaceholder,
  });

  factory ModelMeta.fromJson(Map<String, dynamic> j) {
    final input = j['input'] as Map<String, dynamic>;
    return ModelMeta(
      modelVersion: j['model_version'] as String,
      cropCode: j['crop_code'] as String,
      labels: (j['labels'] as List).cast<String>(),
      size: input['size'] as int,
      resizeShorterTo: input['resize_shorter_to'] as int,
      mean: [for (final v in input['mean'] as List) (v as num).toDouble()],
      std: [for (final v in input['std'] as List) (v as num).toDouble()],
      abstainThreshold: (j['abstain_threshold'] as num).toDouble(),
      isPlaceholder: j['is_placeholder'] as bool? ?? false,
    );
  }

  final String modelVersion;
  final String cropCode;
  final List<String> labels;
  final int size;
  final int resizeShorterTo;
  final List<double> mean;
  final List<double> std;
  final double abstainThreshold;
  final bool isPlaceholder;
}

class ClassifierException implements Exception {
  ClassifierException(this.message);
  final String message;
  @override
  String toString() => message;
}

class ScanResult {
  const ScanResult({
    required this.probabilities,
    required this.topClass,
    required this.confidence,
    required this.abstained,
    required this.abstainReason,
    required this.quality,
    required this.modelVersion,
  });
  final List<double> probabilities;
  final String topClass;
  final double confidence;
  final bool abstained;
  final String? abstainReason;
  final QualityReport quality;
  final String modelVersion;
}

class _AnalyzeRequest {
  const _AnalyzeRequest(this.bytes, this.size, this.resizeTo, this.mean, this.std, this.withInput);
  final Uint8List bytes;
  final int size;
  final int resizeTo;
  final List<double> mean;
  final List<double> std;
  final bool withInput;
}

class _AnalyzeResult {
  const _AnalyzeResult(this.quality, this.input);
  final QualityReport? quality;
  final Float32List? input;
}

// Top-level so it can run in a background isolate.
_AnalyzeResult _analyze(_AnalyzeRequest r) {
  final image = decodeOriented(r.bytes);
  if (image == null) return const _AnalyzeResult(null, null);
  final quality = assessQuality(image);
  final input = r.withInput
      ? toModelInput(image, size: r.size, resizeShorterTo: r.resizeTo, mean: r.mean, std: r.std)
      : null;
  return _AnalyzeResult(quality, input);
}

class Classifier {
  Classifier._(this.meta, this._interpreter, this._isolate, this.unavailableReason);

  /// Used when a model loads but must not be used (e.g. its labels disagree with the shared label map).
  factory Classifier.disabled(Classifier loaded, String reason) {
    loaded.dispose();
    return Classifier._(loaded.meta, null, null, reason);
  }

  final ModelMeta meta;
  final Interpreter? _interpreter;
  final IsolateInterpreter? _isolate;
  final String? unavailableReason;

  bool get available => _isolate != null && !meta.isPlaceholder;

  static Future<Classifier> load() async {
    final meta = ModelMeta.fromJson(
        jsonDecode(await rootBundle.loadString('assets/models/model_meta.json')) as Map<String, dynamic>);
    if (meta.isPlaceholder) {
      return Classifier._(meta, null, null, 'No validated model is installed in this build.');
    }
    try {
      final interpreter = await Interpreter.fromAsset('assets/models/model.tflite',
          options: InterpreterOptions()..threads = 4);
      final inShape = interpreter.getInputTensor(0).shape;
      final outShape = interpreter.getOutputTensor(0).shape;
      if (inShape.join(',') != '1,${meta.size},${meta.size},3' || outShape.last != meta.labels.length) {
        interpreter.close();
        return Classifier._(meta, null, null, 'Model shape $inShape -> $outShape does not match its metadata.');
      }
      final isolate = await IsolateInterpreter.create(address: interpreter.address);
      return Classifier._(meta, interpreter, isolate, null);
    } catch (e) {
      return Classifier._(meta, null, null, 'Model failed to load ($e).');
    }
  }

  Future<QualityReport?> checkQuality(Uint8List bytes) async {
    final r = await compute(_analyze, _AnalyzeRequest(bytes, meta.size, meta.resizeShorterTo, meta.mean, meta.std, false));
    return r.quality;
  }

  Future<(QualityReport, List<double>)> _probabilities(Uint8List bytes) async {
    if (!available) throw ClassifierException(unavailableReason ?? 'Model unavailable.');
    final r = await compute(_analyze, _AnalyzeRequest(bytes, meta.size, meta.resizeShorterTo, meta.mean, meta.std, true));
    if (r.quality == null || r.input == null) throw ClassifierException('This image could not be read.');
    final n = meta.labels.length;
    final output = List<double>.filled(n, 0).reshape([1, n]);
    await _isolate!.run(r.input!.reshape([1, meta.size, meta.size, 3]), output);
    final probs = List<double>.from((output[0] as List).map((v) => (v as num).toDouble()));
    // The threshold is only meaningful for calibrated probabilities; refuse raw logits.
    final sum = probs.fold<double>(0, (a, b) => a + b);
    if (probs.any((p) => p.isNaN || p < -1e-4 || p > 1 + 1e-4) || (sum - 1).abs() > 1e-2) {
      throw ClassifierException('Model output is not a probability distribution; this model is not usable.');
    }
    return (r.quality!, probs);
  }

  /// Raw calibrated probabilities (used by the on-device parity check).
  Future<List<double>> rawProbabilities(Uint8List bytes) async => (await _probabilities(bytes)).$2;

  Future<ScanResult> classify(Uint8List bytes) async {
    final (quality, probs) = await _probabilities(bytes);
    final d = decideAbstention(probs, meta.abstainThreshold, quality);
    return ScanResult(
      probabilities: probs,
      topClass: meta.labels[d.topIndex],
      confidence: d.confidence,
      abstained: d.abstained,
      abstainReason: d.reason,
      quality: quality,
      modelVersion: meta.modelVersion,
    );
  }

  void dispose() {
    _isolate?.close();
    _interpreter?.close();
  }
}
