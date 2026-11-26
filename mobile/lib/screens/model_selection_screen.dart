import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/model_loader.dart';
import '../core/theme.dart';

class ModelSelectionScreen extends ConsumerWidget {
  const ModelSelectionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedModel = ref.watch(selectedModelProvider);
    final models = ref.watch(modelMetadataProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Select Detection Model', style: TextStyle(fontWeight: FontWeight.w700)),
        surfaceTintColor: Colors.transparent,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Choose which disease detection model to use:',
              style: TextStyle(fontSize: 14, color: AppColors.neutral),
            ),
            const SizedBox(height: 16),
            ...models.entries.map((entry) {
              final key = entry.key;
              final model = entry.value;
              final isSelected = selectedModel == key;

              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: GestureDetector(
                  onTap: () async {
                    await ref.read(selectedModelProvider.notifier).selectModel(key);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Selected: ${model.name}'),
                          duration: const Duration(seconds: 2),
                        ),
                      );
                    }
                  },
                  child: Card(
                    color: isSelected ? AppColors.greenSoft : Colors.white,
                    elevation: isSelected ? 3 : 1,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: isSelected ? AppColors.green : AppColors.neutral,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Icon(
                                  isSelected ? Icons.check_circle : Icons.radio_button_unchecked,
                                  color: Colors.white,
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      model.name,
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      model.description,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: AppColors.neutral,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              ...model.crops.map((crop) => Chip(
                                    label: Text(
                                      crop.toUpperCase(),
                                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
                                    ),
                                    avatar: const Icon(Icons.eco, size: 14),
                                    backgroundColor: AppColors.greenSoft,
                                  )),
                              Chip(
                                label: Text(
                                  model.size,
                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
                                ),
                                avatar: const Icon(Icons.storage, size: 14),
                                backgroundColor: AppColors.neutral.withAlpha(30),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.riskModerate.withAlpha(15),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.riskModerate.withAlpha(40)),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline, color: AppColors.riskModerate, size: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Models cache on first use. Switching models is instant.',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.riskModerate,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.check, size: 18),
              label: const Text('Done', style: TextStyle(fontWeight: FontWeight.w600)),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            ),
          ],
        ),
      ),
    );
  }
}
