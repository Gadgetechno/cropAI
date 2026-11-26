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
      appBar: AppBar(
        title: const Text('Leaf Scanner', style: TextStyle(fontWeight: FontWeight.w700)),
        surfaceTintColor: Colors.transparent,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // Image preview with frame
            Container(
              height: 320,
              width: double.infinity,
              decoration: BoxDecoration(
                color: AppColors.greenSoft,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.green.withAlpha(80), width: 2),
              ),
              child: _imageBytes != null
                  ? Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(18),
                          child: Image.memory(_imageBytes!, fit: BoxFit.cover),
                        ),
                        Positioned(
                          top: 10,
                          right: 10,
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.black.withAlpha(180),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            padding: const EdgeInsets.all(6),
                            child: GestureDetector(
                              onTap: () => setState(() => _imageBytes = null),
                              child: const Icon(Icons.close, color: Colors.white, size: 20),
                            ),
                          ),
                        ),
                      ],
                    )
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AppColors.green.withAlpha(20),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(Icons.photo_camera_outlined,
                              size: 56, color: AppColors.green.withAlpha(150)),
                        ),
                        const SizedBox(height: 16),
                        Text('Take or select a leaf photo',
                            style: const TextStyle(
                                color: AppColors.ink, fontSize: 16, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 6),
                        Text('Get the best results with good lighting and focus',
                            style: TextStyle(color: AppColors.neutral, fontSize: 13),
                            textAlign: TextAlign.center),
                      ],
                    ),
            ),

            const SizedBox(height: 24),

            // Capture buttons
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _scanning ? null : () => _pickImage(ImageSource.camera),
                    icon: const Icon(Icons.camera_alt, size: 20),
                    label: const Text('Camera', style: TextStyle(fontWeight: FontWeight.w600)),
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _scanning ? null : () => _pickImage(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library, size: 20),
                    label: const Text('Gallery', style: TextStyle(fontWeight: FontWeight.w600)),
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 18),

            // Analyze button
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _imageBytes != null && !_scanning ? _scan : null,
                icon: _scanning
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, valueColor: AlwaysStoppedAnimation(Colors.white70)))
                    : const Icon(Icons.search, size: 20),
                label: Text(_scanning ? 'Analyzing...' : 'Analyze Leaf',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
              ),
            ),

            if (_error != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.error.withAlpha(20),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: Theme.of(context).colorScheme.error.withAlpha(60),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(Icons.error_outline,
                        color: Theme.of(context).colorScheme.error, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(_error!,
                          style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 13)),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 28),

            // Framing tips card
            Card(
              color: Colors.white,
              elevation: 2,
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
                            color: AppColors.greenSoft,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(Icons.tips_and_updates, color: AppColors.green, size: 20),
                        ),
                        const SizedBox(width: 10),
                        Text('Photo Tips for Best Results',
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(fontWeight: FontWeight.w700)),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ...S.framingTips.take(4).map((t) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('✓ ',
                                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.green)),
                              Expanded(
                                  child: Text(t, style: const TextStyle(fontSize: 13, height: 1.4))),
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
