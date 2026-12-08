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
import '../ml/image_quality.dart';

class DetectionScreen extends ConsumerStatefulWidget {
  const DetectionScreen({super.key});

  @override
  ConsumerState<DetectionScreen> createState() => _DetectionScreenState();
}

class _DetectionScreenState extends ConsumerState<DetectionScreen> with SingleTickerProviderStateMixin {
  Uint8List? _imageBytes;
  QualityReport? _quality;
  bool _scanning = false;
  String? _error;
  late final AnimationController _scanCtrl;

  @override
  void initState() {
    super.initState();
    _scanCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));
  }

  @override
  void dispose() {
    _scanCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final file = await picker.pickImage(source: source, maxWidth: 2048, maxHeight: 2048, imageQuality: 90);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      setState(() {
        _imageBytes = bytes;
        _quality = null;
        _error = null;
      });
      final q = await ref.read(servicesProvider).classifier.checkQuality(bytes);
      if (mounted) setState(() => _quality = q);
    } catch (e) {
      setState(() => _error = 'Could not capture image: $e');
    }
  }

  Future<void> _scan() async {
    if (_imageBytes == null || _scanning) return;
    setState(() {
      _scanning = true;
      _error = null;
    });
    _scanCtrl.repeat(reverse: true);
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
      _scanCtrl.stop();
      if (mounted) setState(() => _scanning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Leaf Disease Detection')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Image preview + animated scan beam
            Container(
              height: 310,
              decoration: BoxDecoration(
                gradient: _imageBytes == null ? AppGradients.heroNavy : null,
                color: _imageBytes != null ? AppColors.navy : null,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: AppColors.green.withAlpha(90), width: 1.5),
                boxShadow: [
                  BoxShadow(color: AppColors.navy.withAlpha(30), blurRadius: 16, offset: const Offset(0, 6)),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (_imageBytes != null)
                      Image.memory(_imageBytes!, fit: BoxFit.cover)
                    else
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(18),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppColors.neonLime.withAlpha(25),
                            ),
                            child: const Icon(Icons.document_scanner_outlined, size: 48, color: AppColors.neonLime),
                          ),
                          const SizedBox(height: 14),
                          const Text(
                            'Upload or Capture a Leaf Photo',
                            style: TextStyle(color: AppColors.white, fontSize: 16, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Center one leaf inside the framing guide',
                            style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12.5),
                          ),
                        ],
                      ),
                    // Leaf Framing Guide Overlay
                    IgnorePointer(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: (_quality != null && _quality!.blocking)
                                  ? AppColors.riskModerate.withAlpha(200)
                                  : AppColors.neonLime.withAlpha(110),
                              width: 1.5,
                            ),
                          ),
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                decoration: BoxDecoration(
                                  color: AppColors.navy.withAlpha(180),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  _quality == null
                                      ? 'Leaf Guide: fill frame, good daylight'
                                      : _quality!.flags.isEmpty
                                          ? 'Quality OK (${(_quality!.leafCoverage * 100).toStringAsFixed(0)}% leaf)'
                                          : _quality!.flags.map((f) => S.qualityFlags[f] ?? f).join(' • '),
                                  style: TextStyle(
                                    color: (_quality != null && _quality!.flags.isNotEmpty)
                                        ? AppColors.neonLime
                                        : AppColors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w500,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (_scanning)
                      AnimatedBuilder(
                        animation: _scanCtrl,
                        builder: (_, __) => Stack(
                          children: [
                            Container(color: AppColors.navy.withAlpha(80)),
                            Positioned(
                              top: _scanCtrl.value * 280,
                              left: 0,
                              right: 0,
                              child: Container(
                                height: 4,
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [Colors.transparent, AppColors.neonLime, AppColors.cyan, Colors.transparent],
                                  ),
                                  boxShadow: [
                                    BoxShadow(color: AppColors.neonLime.withAlpha(180), blurRadius: 14, spreadRadius: 2),
                                  ],
                                ),
                              ),
                            ),
                            const Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  CircularProgressIndicator(color: AppColors.neonLime),
                                  SizedBox(height: 12),
                                  Text(
                                    'Analyzing leaf & image quality...',
                                    style: TextStyle(color: AppColors.white, fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 18),

            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _scanning ? null : () => _pickImage(ImageSource.camera),
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: const Text('Camera'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _scanning ? null : () => _pickImage(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Gallery'),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 14),

            FilledButton.icon(
              onPressed: _imageBytes != null && !_scanning ? _scan : null,
              icon: _scanning
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.white),
                    )
                  : const Icon(Icons.biotech_outlined),
              label: Text(_scanning ? 'Running ML Inference...' : 'Analyze Leaf'),
            ),

            if (_error != null) ...[
              const SizedBox(height: 12),
              Card(
                color: AppColors.riskHigh.withAlpha(20),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(_error!, style: const TextStyle(color: AppColors.riskHigh, fontSize: 13)),
                ),
              ),
            ],

            const SizedBox(height: 20),

            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.tips_and_updates_outlined, color: AppColors.green, size: 20),
                        SizedBox(width: 8),
                        Text('Tips for Accurate Detection', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                      ],
                    ),
                    const SizedBox(height: 10),
                    for (final tip in S.framingTips)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.check_circle_outline, size: 15, color: AppColors.green),
                            const SizedBox(width: 8),
                            Expanded(child: Text(tip, style: const TextStyle(fontSize: 13))),
                          ],
                        ),
                      ),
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
