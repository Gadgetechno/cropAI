import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../app/providers.dart';
import '../app/services.dart';
import '../core/strings.dart';
import '../core/theme.dart';
import '../data/local_db.dart';
import '../domain/knowledge_base.dart';
import '../ml/abstention.dart';

class ResultScreen extends ConsumerWidget {
  const ResultScreen({super.key, required this.scanId});
  final String scanId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scanAsync = ref.watch(scanProvider(scanId));
    return Scaffold(
      appBar: AppBar(title: const Text('Detection Report')),
      body: scanAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (scan) => scan == null ? const Center(child: Text('Scan not found')) : _ResultBody(scan: scan, ref: ref),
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
    final tier = confidenceTierOf(
      confidence: scan.confidence,
      abstained: scan.abstained,
      probabilities: scan.probabilities,
    );
    final isHealthy = labels.byCode(scan.predictedClass)?.isHealthy ?? false;
    final diseaseName = labels.displayNameOf(scan.predictedClass);
    final info = tier == ConfidenceTier.low ? null : services.knowledgeBase.byCode(scan.predictedClass);
    final topK = topKPredictions(scan.probabilities, k: 3);

    final (headline, badgeText, statusColor) = switch (tier) {
      ConfidenceTier.low => ('Not sure — Retake photo', 'Low Confidence / Unsuitable', AppColors.riskHigh),
      ConfidenceTier.medium => ('Probable: $diseaseName', 'Moderate — Verify', AppColors.riskModerate),
      ConfidenceTier.high => (diseaseName, isHealthy ? 'Healthy — High Confidence' : 'High Confidence', isHealthy ? AppColors.green : AppColors.riskHigh),
    };

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (File(scan.imagePath).existsSync())
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Image.file(File(scan.imagePath), height: 220, fit: BoxFit.cover),
            ),
          const SizedBox(height: 14),

          // Main Diagnosis Card
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: AppGradients.heroNavy,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withAlpha(45),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: statusColor.withAlpha(180)),
                  ),
                  child: Text(badgeText, style: const TextStyle(color: AppColors.white, fontSize: 11.5, fontWeight: FontWeight.w600)),
                ),
                const SizedBox(height: 12),
                Text(headline, style: const TextStyle(color: AppColors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Model Confidence', style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 13)),
                    Text('${(scan.confidence * 100).toStringAsFixed(1)}%',
                        style: const TextStyle(color: AppColors.neonLime, fontWeight: FontWeight.w700, fontSize: 16)),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: scan.confidence.clamp(0, 1),
                    backgroundColor: AppColors.white.withAlpha(30),
                    color: tier == ConfidenceTier.low ? AppColors.riskModerate : AppColors.neonLime,
                    minHeight: 8,
                  ),
                ),
              ],
            ),
          ),

          if (tier == ConfidenceTier.low) ...[
            const SizedBox(height: 10),
            Card(
              color: AppColors.riskModerate.withAlpha(18),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('Not sure — Please retake photo', style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.riskModerate)),
                    const SizedBox(height: 6),
                    Text(
                      S.abstainReasons[scan.abstainReason] ??
                          'Model confidence is below the reliability threshold. Do not rely on a guess — retake a clear, well-lit photo of a single leaf.',
                      style: const TextStyle(fontSize: 13.5),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: () => context.pushReplacement('/detect'),
                      icon: const Icon(Icons.camera_alt_outlined),
                      label: const Text('Retake Photo'),
                    ),
                  ],
                ),
              ),
            ),
          ],

          if (scan.qualityFlags.isNotEmpty) ...[
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Image Quality Flags', style: TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: scan.qualityFlags
                          .map((f) => Chip(
                                label: Text(S.qualityFlags[f] ?? f, style: const TextStyle(fontSize: 12)),
                                avatar: const Icon(Icons.warning_amber, size: 16),
                              ))
                          .toList(),
                    ),
                  ],
                ),
              ),
            ),
          ],

          // Alternative Predictions
          if (topK.isNotEmpty) ...[
            const SizedBox(height: 10),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tier == ConfidenceTier.medium ? 'Top Differential Predictions (Visually Similar)' : 'Top Model Predictions',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                    ),
                    const SizedBox(height: 10),
                    for (final (idx, prob) in topK)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          children: [
                            Expanded(
                              flex: 4,
                              child: Text(
                                idx < labels.codes.length
                                    ? labels.displayNameOf(labels.codes[idx])
                                    : (idx == 10 ? 'Not a tomato leaf' : 'Class $idx'),
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                              ),
                            ),
                            Expanded(
                              flex: 4,
                              child: LinearProgressIndicator(
                                value: prob.clamp(0, 1),
                                backgroundColor: AppColors.greenSoft,
                                color: idx == topK.first.$1 ? AppColors.green : AppColors.neutral,
                              ),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              width: 44,
                              child: Text('${(prob * 100).toStringAsFixed(1)}%',
                                  textAlign: TextAlign.right, style: const TextStyle(fontSize: 12)),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],

          // Evidence-Grounded A-E Breakdown
          if (info != null) ...[
            const SizedBox(height: 10),
            _SectionCard(title: 'A. Symptoms & Overview', icon: Icons.visibility_outlined, children: [
              Text(info.overview, style: const TextStyle(fontSize: 13.5, height: 1.4)),
              const SizedBox(height: 8),
              for (final s in info.symptoms) _Bullet(s),
            ]),
            _SectionCard(title: 'B. Causes & Spread', icon: Icons.biotech_outlined, children: [
              _Bullet('Causal Agent: ${info.causalAgent} (${info.causalType})'),
              _Bullet('Conditions: ${info.environmentalConditions}'),
              _Bullet('Spread: ${info.spread}'),
            ]),
            _SectionCard(title: 'C. Treatment & Management', icon: Icons.healing_outlined, children: [
              for (final x in [...info.cropManagement, ...info.biologicalOrCultural]) _Bullet(x),
              _Bullet('Precautions: ${info.precautions}'),
            ]),
            _SectionCard(title: 'D. Prevention', icon: Icons.shield_outlined, children: [
              _Bullet('Crop Rotation: ${info.cropRotation}'),
              _Bullet('Sanitation: ${info.sanitation}'),
              _Bullet('Irrigation: ${info.irrigation}'),
              _Bullet('Resistant Varieties: ${info.resistantVarieties}'),
            ]),
            _SectionCard(title: 'E. Recommended Next Steps', icon: Icons.assignment_turned_in_outlined, children: [
              _Bullet('Immediate: ${info.immediateAction}'),
              _Bullet('Long-term: ${info.longTermAction}'),
              _Bullet('Consult Expert: ${info.expertTrigger}'),
            ]),
            _SourcesCard(sources: info.sources),
          ],

          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: () => context.go('/assistant?scanId=${scan.clientId}'),
            icon: const Icon(Icons.auto_awesome),
            label: const Text('Ask AI Agronomist About This Scan'),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => context.pushReplacement('/detect'),
                  icon: const Icon(Icons.camera_alt_outlined),
                  label: const Text('Scan Again'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => context.go('/'),
                  icon: const Icon(Icons.home_outlined),
                  label: const Text('Home'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Text(S.disclaimer, style: TextStyle(fontSize: 12, color: AppColors.neutral), textAlign: TextAlign.center),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.icon, required this.children});
  final String title;
  final IconData icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: AppColors.green, size: 20),
                const SizedBox(width: 8),
                Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
              ],
            ),
            const SizedBox(height: 10),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _Bullet extends StatelessWidget {
  const _Bullet(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('• ', style: TextStyle(color: AppColors.green, fontWeight: FontWeight.bold)),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13.5, height: 1.35))),
        ],
      ),
    );
  }
}

class _SourcesCard extends StatelessWidget {
  const _SourcesCard({required this.sources});
  final List<SourceRef> sources;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.menu_book_outlined, color: AppColors.forest, size: 20),
                SizedBox(width: 8),
                Text('Verified Extension Sources', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
              ],
            ),
            const SizedBox(height: 10),
            for (final s in sources)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text('${s.org} — ${s.title} (${s.url})', style: const TextStyle(fontSize: 12.5, color: AppColors.neutral)),
              ),
          ],
        ),
      ),
    );
  }
}
