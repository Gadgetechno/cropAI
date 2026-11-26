import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../app/providers.dart';
import '../app/services.dart';
import '../core/guidance.dart';
import '../core/strings.dart';
import '../core/theme.dart';
import '../data/local_db.dart';

class ResultScreen extends ConsumerWidget {
  const ResultScreen({super.key, required this.scanId});
  final String scanId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scanAsync = ref.watch(scanProvider(scanId));

    return Scaffold(
      appBar: AppBar(title: const Text('Detection Result')),
      body: scanAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (scan) {
          if (scan == null) {
            return const Center(child: Text('Scan not found'));
          }
          return _ResultBody(scan: scan, ref: ref);
        },
      ),
    );
  }
}

class _ResultBody extends StatelessWidget {
  const _ResultBody({required this.scan, required this.ref});
  final ScanRecord scan;
  final WidgetRef ref;

  @override
  Widget build(BuildContext context) {
    final services = ref.watch(servicesProvider);
    final labels = services.labels;
    final isHealthy = labels.byCode(scan.predictedClass)?.isHealthy ?? false;
    final displayName = scan.abstained ? 'Uncertain' : labels.displayNameOf(scan.predictedClass);
    final g = guidance[scan.predictedClass];
    final confidencePercent = (scan.confidence * 100).toStringAsFixed(1);

    final statusColor = scan.abstained
        ? AppColors.neutral
        : isHealthy
            ? AppColors.riskLow
            : AppColors.riskHigh;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Image
          if (File(scan.imagePath).existsSync())
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Image.file(File(scan.imagePath), height: 240, fit: BoxFit.cover),
            ),
          const SizedBox(height: 16),

          // Result card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: statusColor.withAlpha(25),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          scan.abstained
                              ? Icons.help_outline
                              : isHealthy
                                  ? Icons.check_circle
                                  : Icons.warning,
                          color: statusColor,
                          size: 28,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(displayName,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleLarge
                                    ?.copyWith(fontWeight: FontWeight.bold)),
                            Text('$confidencePercent% confidence',
                                style: TextStyle(color: AppColors.neutral)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Confidence bar
                  _ConfidenceBar(confidence: scan.confidence, color: statusColor),
                ],
              ),
            ),
          ),

          // Abstain reason
          if (scan.abstained && scan.abstainReason != null) ...[
            const SizedBox(height: 8),
            Card(
              color: AppColors.riskModerate.withAlpha(15),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Icon(Icons.info_outline, color: AppColors.riskModerate, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(S.abstainReasons[scan.abstainReason!] ?? scan.abstainReason!,
                          style: TextStyle(color: AppColors.riskModerate)),
                    ),
                  ],
                ),
              ),
            ),
          ],

          // Quality flags
          if (scan.qualityFlags.isNotEmpty) ...[
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Image Quality',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: scan.qualityFlags
                          .map((f) => Chip(
                                label: Text(S.qualityFlags[f] ?? f, style: const TextStyle(fontSize: 12)),
                                avatar: const Icon(Icons.warning_amber, size: 16),
                                visualDensity: VisualDensity.compact,
                              ))
                          .toList(),
                    ),
                  ],
                ),
              ),
            ),
          ],

          // Disease info and guidance
          if (!scan.abstained && g != null) ...[
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.medical_information, color: AppColors.green, size: 20),
                        const SizedBox(width: 8),
                        Text('About This Condition',
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(fontWeight: FontWeight.w600)),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(g.summary, style: const TextStyle(fontSize: 14)),
                    const SizedBox(height: 12),
                    Text('What to do:',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    ...g.steps.map((s) => Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(Icons.check_circle_outline, size: 16, color: AppColors.green),
                              const SizedBox(width: 8),
                              Expanded(child: Text(s, style: const TextStyle(fontSize: 13))),
                            ],
                          ),
                        )),
                    if (!g.reviewed) ...[
                      const SizedBox(height: 8),
                      Text('⚠ This guidance has not yet been reviewed by a local agronomist.',
                          style: TextStyle(fontSize: 12, color: AppColors.riskModerate)),
                    ],
                  ],
                ),
              ),
            ),
          ],

          // Probabilities
          if (scan.probabilities.isNotEmpty) ...[
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('All Probabilities',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 10),
                    ...List.generate(scan.probabilities.length, (i) {
                      final code = i < labels.codes.length ? labels.codes[i] : 'class_$i';
                      final name = labels.displayNameOf(code);
                      final p = scan.probabilities[i];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          children: [
                            Expanded(flex: 3, child: Text(name, style: const TextStyle(fontSize: 12))),
                            Expanded(
                              flex: 4,
                              child: LinearProgressIndicator(
                                value: p.clamp(0, 1),
                                backgroundColor: AppColors.greenSoft,
                                color: code == scan.predictedClass ? AppColors.green : AppColors.neutral,
                              ),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              width: 42,
                              child: Text('${(p * 100).toStringAsFixed(1)}%',
                                  style: const TextStyle(fontSize: 11), textAlign: TextAlign.right),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),
          ],

          const SizedBox(height: 16),
          Text(S.disclaimer,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.neutral),
              textAlign: TextAlign.center),
          const SizedBox(height: 16),

          // Actions
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => context.pushReplacement('/detect'),
                  icon: const Icon(Icons.camera_alt),
                  label: const Text('Scan Again'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => context.go('/'),
                  icon: const Icon(Icons.home),
                  label: const Text('Home'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

class _ConfidenceBar extends StatelessWidget {
  const _ConfidenceBar({required this.confidence, required this.color});
  final double confidence;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Confidence', style: TextStyle(fontSize: 13)),
            Text('${(confidence * 100).toStringAsFixed(1)}%',
                style: TextStyle(fontWeight: FontWeight.w600, color: color)),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: confidence.clamp(0, 1),
            backgroundColor: AppColors.greenSoft,
            color: color,
            minHeight: 8,
          ),
        ),
      ],
    );
  }
}
