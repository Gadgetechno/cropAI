import 'dart:convert';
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
import '../ml/ai_vision.dart';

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
        data: (scan) => scan == null ? const Center(child: Text('Scan not found')) : _ResultBody(scan: scan),
      ),
    );
  }
}

class _ResultBody extends ConsumerStatefulWidget {
  const _ResultBody({required this.scan});
  final ScanRecord scan;

  @override
  ConsumerState<_ResultBody> createState() => _ResultBodyState();
}

class _ResultBodyState extends ConsumerState<_ResultBody> {
  AiOpinion? _aiOpinion;
  bool _aiLoading = false;

  @override
  void initState() {
    super.initState();
    _aiOpinion = AiOpinion.tryDecode(widget.scan.aiOpinionJson);
    if (_aiOpinion == null) {
      Future.microtask(_runAiCheck);
    }
  }

  @override
  void didUpdateWidget(covariant _ResultBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scan.aiOpinionJson != widget.scan.aiOpinionJson && widget.scan.aiOpinionJson != null) {
      _aiOpinion = AiOpinion.tryDecode(widget.scan.aiOpinionJson);
    }
  }

  Future<void> _runAiCheck() async {
    final services = ref.read(servicesProvider);
    if (!services.aiVision.isConfigured || _aiLoading) return;
    final imgFile = File(widget.scan.imagePath);
    if (!imgFile.existsSync()) return;

    setState(() => _aiLoading = true);
    try {
      final bytes = await imgFile.readAsBytes();
      final opinion = await services.aiVision.analyzeLeaf(
        imageBytes: bytes,
        scan: widget.scan,
        labels: services.labels,
      );
      if (opinion.isOk) {
        await services.db.saveAiOpinion(widget.scan.clientId, jsonEncode(opinion.toJson()));
        ref.read(scansVersionProvider.notifier).state++;
      }
      if (mounted) {
        setState(() {
          _aiOpinion = opinion;
          _aiLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _aiOpinion = const AiOpinion(status: 'error', error: 'AI scan unavailable offline.');
          _aiLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final services = ref.watch(servicesProvider);
    final scan = widget.scan;
    final labels = services.labels;
    final tier = confidenceTierOf(
      confidence: scan.confidence,
      abstained: scan.abstained,
      probabilities: scan.probabilities,
    );
    final aiOk = _aiOpinion?.isOk == true;
    final ai = aiOk ? _aiOpinion! : null;
    final hasAiPrimary = ai != null && !ai.isUnsure && ai.isPlantLeaf != false;
    final isHealthy = labels.byCode(scan.predictedClass)?.isHealthy ?? false;
    final diseaseName = labels.displayNameOf(scan.predictedClass);
    final confirmation = evaluateConfirmation(scan: scan, mlTier: tier, ai: _aiOpinion);
    final kbCode = ai?.matchedClassCode ?? (confirmation.confirmed ? scan.predictedClass : null);
    final kbInfo = confirmation.confirmed ? services.knowledgeBase.byCode(kbCode) : null;
    final topK = topKPredictions(scan.probabilities, k: 3);

    final (mlHeadline, mlBadge, mlColor) = switch (tier) {
      ConfidenceTier.low => ('Not sure — Retake photo', 'Low Confidence / Unsuitable', AppColors.riskHigh),
      ConfidenceTier.medium => ('Probable: $diseaseName', 'Moderate — Verify', AppColors.riskModerate),
      ConfidenceTier.high => (
          diseaseName,
          isHealthy ? 'Healthy — High Confidence' : 'High Confidence',
          isHealthy ? AppColors.green : AppColors.riskHigh,
        ),
    };

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark ? const Color(0xFF94A3B8) : AppColors.neutral;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (File(scan.imagePath).existsSync())
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Image.file(File(scan.imagePath), height: 210, fit: BoxFit.cover),
            ),
          const SizedBox(height: 14),

          if (_aiLoading) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                        SizedBox(width: 10),
                        Text('AI Leaf Analysis in Progress...', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Inspecting leaf species, visual symptoms, and safe care steps (metadata stripped).',
                      style: TextStyle(color: muted, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
          ] else if (hasAiPrimary) ...[
            // PRIMARY HERO: Direct AI Leaf Analysis (works for any plant leaf!)
            _AiHeroCard(ai: ai),
            const SizedBox(height: 10),
            if (ai.observations.isNotEmpty)
              _SectionCard(
                title: 'A. Observed Leaf Symptoms',
                icon: Icons.visibility_outlined,
                children: [for (final o in ai.observations) _Bullet(o)],
              ),
            if (ai.causes.isNotEmpty)
              _SectionCard(
                title: 'B. Likely Causes & Conditions',
                icon: Icons.biotech_outlined,
                children: [for (final c in ai.causes) _Bullet(c)],
              ),
            if (ai.careSteps.isNotEmpty)
              _SectionCard(
                title: 'C. Care & Safe Management',
                icon: Icons.healing_outlined,
                children: [for (final step in ai.careSteps) _Bullet(step)],
              ),
            if (ai.preventionTips.isNotEmpty)
              _SectionCard(
                title: 'D. Prevention & Field Hygiene',
                icon: Icons.shield_outlined,
                children: [for (final tip in ai.preventionTips) _Bullet(tip)],
              ),
          ] else if (ai != null) ...[
            // AI saw the image cleanly but says blurry / not a leaf
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.riskModerate.withAlpha(22),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.riskModerate, width: 1.5),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.center_focus_weak, color: AppColors.riskModerate, size: 24),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          confirmation.headline,
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.riskModerate),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(confirmation.reason, style: const TextStyle(fontSize: 13.5, height: 1.35)),
                  if (ai.observations.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    for (final obs in ai.observations) _Bullet(obs),
                  ],
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () => context.pushReplacement('/detect'),
                          icon: const Icon(Icons.camera_alt_outlined),
                          label: const Text('Retake Clear Leaf Photo'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ] else ...[
            // Offline / HTTP 521 / AI error — non-blocking banner with Retry + Settings while offline ML displays
            Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(
                  children: [
                    const Icon(Icons.cloud_off_outlined, color: AppColors.riskModerate, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _aiOpinion?.error ?? 'AI cloud check unavailable offline — showing on-device model below.',
                        style: TextStyle(color: muted, fontSize: 12.5),
                      ),
                    ),
                    if (services.aiVision.isConfigured)
                      TextButton(onPressed: _runAiCheck, child: const Text('Retry')),
                    TextButton(onPressed: () => context.push('/settings'), child: const Text('Settings')),
                  ],
                ),
              ),
            ),
            if (!confirmation.confirmed)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.riskHigh.withAlpha(24),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppColors.riskHigh, width: 1.5),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.warning_amber_rounded, color: AppColors.riskHigh, size: 26),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            confirmation.headline,
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.riskHigh),
                          ),
                          const SizedBox(height: 3),
                          Text(confirmation.reason, style: const TextStyle(fontSize: 13.5, height: 1.35)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],

          // When AI is unavailable, ON-DEVICE RESULT is the Hero card; when AI succeeded, show it cleanly as reference below KB
          if (!hasAiPrimary) ...[
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: AppGradients.heroNavy,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Text(
                        'ON-DEVICE RESULT',
                        style: TextStyle(color: AppColors.cyan, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.7),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(
                          color: mlColor.withAlpha(45),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: mlColor.withAlpha(180)),
                        ),
                        child: Text(mlBadge, style: const TextStyle(color: AppColors.white, fontSize: 11, fontWeight: FontWeight.w600)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(mlHeadline, style: const TextStyle(color: AppColors.white, fontSize: 21, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('TFLite Confidence', style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 13)),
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
            if (tier == ConfidenceTier.low && ai == null) ...[
              const SizedBox(height: 8),
              Card(
                color: AppColors.riskModerate.withAlpha(18),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text('Retake Recommended', style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.riskModerate)),
                      const SizedBox(height: 6),
                      Text(
                        S.abstainReasons[scan.abstainReason] ??
                            'Model confidence is below the reliability threshold. Retake a clear, well-lit photo of a single leaf.',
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
                    const SizedBox(height: 6),
                    for (final f in scan.qualityFlags)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Text('• ${S.qualityFlags[f] ?? f}', style: const TextStyle(fontSize: 13)),
                      ),
                  ],
                ),
              ),
            ),
          ],

          // Verified Extension KnowledgeBase (when a known PlantDoc class is confirmed)
          if (confirmation.confirmed && kbInfo != null) ...[
            const SizedBox(height: 8),
            _SectionCard(
              title: hasAiPrimary ? 'Verified Extension Reference (ICAR / KVK)' : 'A. Symptoms & Overview',
              icon: Icons.verified_outlined,
              children: [
                Text(kbInfo.overview, style: const TextStyle(fontSize: 13.5, height: 1.4)),
                if (!hasAiPrimary) ...[
                  const SizedBox(height: 8),
                  for (final s in kbInfo.symptoms) _Bullet(s),
                ],
              ],
            ),
            if (!hasAiPrimary) ...[
              _SectionCard(title: 'B. Causes & Spread', icon: Icons.biotech_outlined, children: [
                _Bullet('Causal Agent: ${kbInfo.causalAgent} (${kbInfo.causalType})'),
                _Bullet('Conditions: ${kbInfo.environmentalConditions}'),
                _Bullet('Spread: ${kbInfo.spread}'),
              ]),
              _SectionCard(title: 'C. Treatment & Management', icon: Icons.healing_outlined, children: [
                for (final x in [...kbInfo.cropManagement, ...kbInfo.biologicalOrCultural]) _Bullet(x),
                _Bullet('Precautions: ${kbInfo.precautions}'),
              ]),
              _SectionCard(title: 'D. Prevention', icon: Icons.shield_outlined, children: [
                _Bullet('Crop Rotation: ${kbInfo.cropRotation}'),
                _Bullet('Sanitation: ${kbInfo.sanitation}'),
                _Bullet('Irrigation: ${kbInfo.irrigation}'),
                _Bullet('Resistant Varieties: ${kbInfo.resistantVarieties}'),
              ]),
              _SectionCard(title: 'E. Recommended Next Steps', icon: Icons.assignment_turned_in_outlined, children: [
                _Bullet('Immediate: ${kbInfo.immediateAction}'),
                _Bullet('Long-term: ${kbInfo.longTermAction}'),
                _Bullet('Consult Expert: ${kbInfo.expertTrigger}'),
              ]),
            ],
            _SourcesCard(sources: kbInfo.sources),
          ] else if (!hasAiPrimary && confirmation.confirmed && isHealthy && kbInfo == null && !scan.abstained) ...[
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.check_circle_outline, color: AppColors.green),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Healthy Foliage — Routine Care',
                            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'No disease signs were recognized on this $diseaseName sample. Continue regular scouting, '
                      'morning root-zone irrigation, and clean tool hygiene.',
                      style: TextStyle(fontSize: 13, height: 1.4, color: muted),
                    ),
                  ],
                ),
              ),
            ),
          ],

          // Top-3 On-Device Reference (shown compactly below when AI led, or inline when offline)
          if (topK.isNotEmpty) ...[
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hasAiPrimary ? 'On-Device Screening Reference (25 PlantDoc Classes)' : 'Top 3 On-Device Classes',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                    ),
                    if (hasAiPrimary) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Local model guess: $mlHeadline (${(scan.confidence * 100).toStringAsFixed(1)}%). '
                        'Other crops outside the 25 trained classes are analyzed by AI above.',
                        style: TextStyle(fontSize: 12, color: muted),
                      ),
                    ],
                    const SizedBox(height: 10),
                    for (final (idx, prob) in topK)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          children: [
                            Expanded(
                              flex: 4,
                              child: Text(
                                idx < labels.codes.length ? labels.displayNameOf(labels.codes[idx]) : 'Class $idx',
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                              ),
                            ),
                            Expanded(
                              flex: 4,
                              child: LinearProgressIndicator(
                                value: prob.clamp(0, 1),
                                backgroundColor: isDark ? Colors.white12 : AppColors.greenSoft,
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

class _AiHeroCard extends StatelessWidget {
  const _AiHeroCard({required this.ai});
  final AiOpinion ai;

  @override
  Widget build(BuildContext context) {
    final badge = ai.resolvedHealthBadge;
    final badgeColor = switch (badge.toLowerCase()) {
      'healthy' => AppColors.green,
      'stressed' => AppColors.riskModerate,
      _ => AppColors.riskHigh,
    };
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: AppGradients.heroNavy,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.auto_awesome, color: AppColors.cyan, size: 16),
              const SizedBox(width: 6),
              const Text(
                'AI LEAF ANALYSIS',
                style: TextStyle(color: AppColors.cyan, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.7),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeColor.withAlpha(45),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: badgeColor.withAlpha(190)),
                ),
                child: Text(
                  '$badge • ${ai.confidence.toUpperCase()}',
                  style: const TextStyle(color: AppColors.white, fontSize: 11, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '${ai.crop ?? 'Plant Leaf'} — ${ai.condition ?? 'Analyzed'}',
            style: const TextStyle(color: AppColors.white, fontSize: 21, fontWeight: FontWeight.w800),
          ),
          if (ai.summary != null && ai.summary!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              ai.summary!,
              style: const TextStyle(color: Color(0xFFE2E8F0), fontSize: 13.5, height: 1.45),
            ),
          ],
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
