import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ml/classifier.dart';
import 'services.dart';

const prefSelectedModel = 'selected_model_type';
const defaultModel = 'demeter'; // demeter | convnext

class ModelSelection extends Notifier<String> {
  @override
  String build() {
    final prefs = ref.watch(servicesProvider).prefs;
    return prefs.getString(prefSelectedModel) ?? defaultModel;
  }

  Future<void> selectModel(String modelType) async {
    final prefs = ref.read(servicesProvider).prefs;
    await prefs.setString(prefSelectedModel, modelType);
    state = modelType;
    // Optionally reload classifier here if needed
  }
}

final selectedModelProvider = NotifierProvider<ModelSelection, String>(ModelSelection.new);

/// Available models metadata
final modelMetadataProvider = Provider<Map<String, ModelInfo>>((ref) {
  return {
    'demeter': ModelInfo(
      name: 'Demeter (Multi-Crop)',
      crops: ['apple', 'corn', 'grape', 'potato', 'tomato'],
      description: '10+ crops, 38 disease classes, 95%+ accuracy',
      modelFile: 'model_demeter.tflite',
      metaFile: 'model_meta_demeter.json',
      size: '25 MB',
    ),
    'convnext': ModelInfo(
      name: 'ConvNeXt (Premium)',
      crops: ['tomato', 'potato', 'apple', 'grape', 'corn'],
      description: '42 crops, 500+ classes, 99%+ accuracy (requires conversion)',
      modelFile: 'model_convnext.tflite',
      metaFile: 'model_meta_convnext.json',
      size: '100 MB',
    ),
  };
});

class ModelInfo {
  final String name;
  final List<String> crops;
  final String description;
  final String modelFile;
  final String metaFile;
  final String size;

  ModelInfo({
    required this.name,
    required this.crops,
    required this.description,
    required this.modelFile,
    required this.metaFile,
    required this.size,
  });
}
