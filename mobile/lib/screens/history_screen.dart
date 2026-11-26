import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../app/providers.dart';
import '../app/services.dart';
import '../core/theme.dart';
import '../data/local_db.dart';
import '../ml/abstention.dart';

class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scansAsync = ref.watch(scansProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Detection History')),
      body: scansAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (scans) {
          if (scans.isEmpty) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.history, size: 64, color: AppColors.neutral.withAlpha(100)),
                  const SizedBox(height: 12),
                  const Text('No diagnoses yet', style: TextStyle(color: AppColors.neutral, fontSize: 16)),
                  const SizedBox(height: 8),
                  const Text('Your saved leaf scans will appear here.', style: TextStyle(color: AppColors.neutral, fontSize: 13)),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: () => context.push('/detect'),
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: const Text('Scan a Leaf'),
                  ),
                ],
              ),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.all(14),
            itemCount: scans.length,
            itemBuilder: (_, i) => _HistoryTile(scan: scans[i]),
          );
        },
      ),
    );
  }
}

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({required this.scan});
  final ScanRecord scan;

  @override
  Widget build(BuildContext context) {
    final services = ProviderScope.containerOf(context).read(servicesProvider);
    final labels = services.labels;
    final tier = confidenceTierOf(
      confidence: scan.confidence,
      abstained: scan.abstained,
      probabilities: scan.probabilities,
    );
    final displayName = tier == ConfidenceTier.low ? 'Unable to identify reliably' : labels.displayNameOf(scan.predictedClass);
    final statusColor = switch (tier) {
      ConfidenceTier.high => AppColors.green,
      ConfidenceTier.medium => AppColors.riskModerate,
      ConfidenceTier.low => AppColors.riskHigh,
    };

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => context.push('/result/${scan.clientId}'),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  width: 62,
                  height: 62,
                  child: File(scan.imagePath).existsSync()
                      ? Image.file(File(scan.imagePath), fit: BoxFit.cover)
                      : Container(color: AppColors.greenSoft, child: const Icon(Icons.image, color: AppColors.neutral)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(displayName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15), maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(color: statusColor.withAlpha(25), borderRadius: BorderRadius.circular(8)),
                          child: Text('${(scan.confidence * 100).toStringAsFixed(0)}%',
                              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: statusColor)),
                        ),
                        const SizedBox(width: 8),
                        if (scan.syncedAt != null)
                          const Icon(Icons.cloud_done, size: 15, color: AppColors.green)
                        else if (scan.pendingSync)
                          const Icon(Icons.cloud_upload_outlined, size: 15, color: AppColors.neutral),
                      ],
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(_formatDate(scan.capturedAt), style: const TextStyle(fontSize: 12, color: AppColors.neutral)),
                  Text(_formatTime(scan.capturedAt), style: const TextStyle(fontSize: 11, color: AppColors.neutral)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatDate(DateTime t) {
    final l = t.toLocal();
    return '${l.day}/${l.month}/${l.year}';
  }

  String _formatTime(DateTime t) {
    final l = t.toLocal();
    return '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
  }
}
