import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../app/providers.dart';
import '../app/scan_pipeline.dart';
import '../app/services.dart';
import '../core/strings.dart';
import '../core/theme.dart';

class DetectionScreen extends ConsumerStatefulWidget {
  const DetectionScreen({super.key});

  @override
  ConsumerState<DetectionScreen> createState() => _DetectionScreenState();
}

class _DetectionScreenState extends ConsumerState<DetectionScreen> {
  Uint8List? _imageBytes;
  bool _scanning = false;
  String? _error;

  Future<void> _pickImage(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final file = await picker.pickImage(source: source, maxWidth: 2048, maxHeight: 2048, imageQuality: 90);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      setState(() { _imageBytes = bytes; _error = null; });
    } catch (e) {
      setState(() => _error = 'Could not capture image: $e');
    }
  }

  Future<void> _scan() async {
    if (_imageBytes == null) return;
    setState(() { _scanning = true; _error = null; });
    try {
      final services = ref.read(servicesProvider);
      final farm = await ref.read(currentFarmProvider.future);
      final record = await runScanPipeline(
        imageBytes: _imageBytes!,
        classifier: services.classifier,
        db: services.db,
        cropCode: services.labels.cropCode,
        farmId: farm?.id,
      );
      ref.read(scansVersionProvider.notifier).state++;
      if (mounted) context.pushReplacement('/result/${record.clientId}');
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scan a Leaf')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // Image preview
            Container(
              height: 300,
              width: double.infinity,
              decoration: BoxDecoration(
                color: AppColors.greenSoft,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.green.withAlpha(60)),
              ),
              child: _imageBytes != null
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: Image.memory(_imageBytes!, fit: BoxFit.cover),
                    )
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.photo_camera_outlined, size: 56, color: AppColors.green.withAlpha(100)),
                        const SizedBox(height: 12),
                        Text('Take or select a leaf photo',
                            style: TextStyle(color: AppColors.neutral, fontSize: 15)),
                      ],
                    ),
            ),

            const SizedBox(height: 20),

            // Capture buttons
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _scanning ? null : () => _pickImage(ImageSource.camera),
                    icon: const Icon(Icons.camera_alt),
                    label: const Text('Camera'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _scanning ? null : () => _pickImage(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library),
                    label: const Text('Gallery'),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 20),

            // Scan button
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _imageBytes != null && !_scanning ? _scan : null,
                icon: _scanning
                    ? const SizedBox(
                        width: 20, height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white70))
                    : const Icon(Icons.search),
                label: Text(_scanning ? 'Analyzing...' : 'Analyze Leaf'),
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              ),
            ),

            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],

            const SizedBox(height: 24),

            // Framing tips
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.tips_and_updates, color: AppColors.green, size: 20),
                        const SizedBox(width: 8),
                        Text('Photo Tips',
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(fontWeight: FontWeight.w600)),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ...S.framingTips.map((t) => Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('• ', style: TextStyle(fontSize: 14)),
                              Expanded(child: Text(t, style: const TextStyle(fontSize: 13))),
                            ],
                          ),
                        )),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
