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

class _ResultBody extends ConsumerWidget {
  const _ResultBody({required this.scan, required this.ref});
  final ScanRecord scan;
  final WidgetRef ref;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final servicesAsync = ref.watch(servicesProvider as dynamic); // base labels
    final currentLabelsAsync = ref.watch(currentLabelsProvider); // crop-specific labels
    
    return currentLabelsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error loading labels: $e')),
      data: (labels) {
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
              // Image with overlay
              if (File(scan.imagePath).existsSync())
                Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: Image.file(File(scan.imagePath), height: 260, fit: BoxFit.cover),
                    ),
                    Positioned(
                      top: 12,
                      right: 12,
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.black.withAlpha(140),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        child: Row(
                          children: [
                            const Icon(Icons.check_circle, size: 16, color: Colors.green),
                            const SizedBox(width: 6),
                            Text('$confidencePercent% Confidence',
                                style: const TextStyle(
                                    color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 20),

              // Result card with status
              Card(
                color: statusColor.withAlpha(10),
                elevation: 2,
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: statusColor.withAlpha(30),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              scan.abstained
                                  ? Icons.help_outline
                                  : isHealthy
                                      ? Icons.check_circle
                                      : Icons.warning_amber,
                              color: statusColor,
                              size: 32,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(displayName,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleLarge
                                        ?.copyWith(fontWeight: FontWeight.w700, fontSize: 22)),
                                const SizedBox(height: 2),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: statusColor.withAlpha(25),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    isHealthy ? 'Healthy' : scan.abstained ? 'Needs Review' : 'Disease Detected',
                                    style: TextStyle(
                                        color: statusColor, fontSize: 11, fontWeight: FontWeight.w700),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      _ConfidenceBar(confidence: scan.confidence, color: statusColor),
                    ],
                  ),
                ),
              ),

              // Abstain reason - more prominent for no_leaf_detected
              if (scan.abstained && scan.abstainReason != null) ...[
                const SizedBox(height: 14),
                Card(
                  color: scan.abstainReason == 'no_leaf_detected'
                      ? AppColors.riskHigh.withAlpha(15)
                      : AppColors.riskModerate.withAlpha(15),
                  elevation: 1,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: scan.abstainReason == 'no_leaf_detected'
                                ? AppColors.riskHigh.withAlpha(30)
                                : AppColors.riskModerate.withAlpha(30),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Icon(
                            scan.abstainReason == 'no_leaf_detected'
                                ? Icons.block_flipped
                                : Icons.info_outline,
                            color: scan.abstainReason == 'no_leaf_detected'
                                ? AppColors.riskHigh
                                : AppColors.riskModerate,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (scan.abstainReason == 'no_leaf_detected')
                                Text('No Leaf Detected',
                                    style: TextStyle(
                                        color: AppColors.riskHigh,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700)),
                              if (scan.abstainReason == 'no_leaf_detected')
                                const SizedBox(height: 4),
                              Text(S.abstainReasons[scan.abstainReason!] ?? scan.abstainReason!,
                                  style: TextStyle(
                                      color: scan.abstainReason == 'no_leaf_detected'
                                          ? AppColors.riskHigh
                                          : AppColors.riskModerate,
                                      fontSize: 13,
                                      height: 1.4)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],

              // Quality flags
              if (scan.qualityFlags.isNotEmpty) ...[
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Image Quality Flags',
                            style:
                                Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: scan.qualityFlags
                              .map((f) => Chip(
                                    label: Text(S.qualityFlags[f] ?? f,
                                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
                                    avatar: const Icon(Icons.warning_amber, size: 16),
                                    visualDensity: VisualDensity.compact,
                                    backgroundColor: AppColors.riskModerate.withAlpha(20),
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
                const SizedBox(height: 14),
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
                              child: const Icon(Icons.medical_information,
                                  color: AppColors.green, size: 20),
                            ),
                            const SizedBox(width: 10),
                            Text('Disease Information',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w700)),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(g.summary, style: const TextStyle(fontSize: 14, height: 1.5)),
                        const SizedBox(height: 14),
                        Text('Recommended Actions',
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 10),
                        ...g.steps.map((s) => Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(4),
                                    decoration: BoxDecoration(
                                      color: AppColors.greenSoft,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: const Icon(Icons.check_circle_outline,
                                        size: 14, color: AppColors.green),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                      child: Text(s,
                                          style: const TextStyle(fontSize: 13, height: 1.4))),
                                ],
                              ),
                            )),
                        if (!g.reviewed) ...[
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: AppColors.riskModerate.withAlpha(20),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.info_outline,
                                    size: 14, color: AppColors.riskModerate),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                      'Guidance under review by agricultural experts',
                                      style: TextStyle(
                                          fontSize: 11,
                                          color: AppColors.riskModerate,
                                          fontWeight: FontWeight.w500)),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],

              // Probabilities
              if (scan.probabilities.isNotEmpty) ...[
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('All Probabilities',
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 12),
                        ...List.generate(scan.probabilities.length, (i) {
                          final code = i < labels.codes.length ? labels.codes[i] : 'class_$i';
                          final name = labels.displayNameOf(code);
                          final p = scan.probabilities[i];
                          final isTop = code == scan.predictedClass;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Row(
                              children: [
                                Expanded(
                                  flex: 3,
                                  child: Text(name,
                                      style: TextStyle(
                                          fontSize: 13,
                                          fontWeight:
                                              isTop ? FontWeight.w600 : FontWeight.w500)),
                                ),
                                Expanded(
                                  flex: 4,
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: LinearProgressIndicator(
                                      value: p.clamp(0, 1),
                                      backgroundColor: AppColors.greenSoft,
                                      color: isTop ? AppColors.green : AppColors.neutral,
                                      minHeight: 6,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                SizedBox(
                                  width: 48,
                                  child: Text('${(p * 100).toStringAsFixed(1)}%',
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                      textAlign: TextAlign.right),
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

              const SizedBox(height: 18),
              Text(S.disclaimer,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.neutral),
                  textAlign: TextAlign.center),
              const SizedBox(height: 18),

              // Actions
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => context.pushReplacement('/detect'),
                      icon: const Icon(Icons.camera_alt, size: 18),
                      label: const Text('Scan Again', style: TextStyle(fontWeight: FontWeight.w600)),
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => context.go('/'),
                      icon: const Icon(Icons.home, size: 18),
                      label: const Text('Home', style: TextStyle(fontWeight: FontWeight.w600)),
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],
          ),
        );
      },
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
