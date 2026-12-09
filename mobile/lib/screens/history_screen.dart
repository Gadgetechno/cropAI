import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../app/providers.dart';
import '../app/services.dart';
import '../app/session.dart';
import '../core/theme.dart';
import '../data/local_db.dart';
import '../ml/ai_vision.dart';

enum _HistoryFilter { all, diseased, healthy, uncertain }

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  final _searchCtrl = TextEditingController();
  _HistoryFilter _filter = _HistoryFilter.all;
  bool _syncing = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _syncNow() async {
    setState(() => _syncing = true);
    final res = await ref.read(servicesProvider).sync.syncNow();
    ref.read(scansVersionProvider.notifier).state++;
    if (mounted) {
      setState(() => _syncing = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res.describe())));
    }
  }

  Future<void> _deleteScan(ScanRecord scan) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete scan?'),
        content: const Text('This removes this local scan record from your device.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.riskHigh),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(servicesProvider).db.deleteScan(scan.clientId);
    ref.read(scansVersionProvider.notifier).state++;
  }

  @override
  Widget build(BuildContext context) {
    final scansAsync = ref.watch(scansProvider);
    final pendingCount = ref.watch(pendingSyncCountProvider).valueOrNull ?? 0;
    final services = ref.watch(servicesProvider);
    final session = ref.watch(sessionProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark ? const Color(0xFF94A3B8) : AppColors.neutral;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Diagnosis History'),
        actions: [
          if (session.signedIn)
            IconButton(
              onPressed: _syncing ? null : _syncNow,
              tooltip: 'Sync now ($pendingCount pending)',
              icon: _syncing
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : Badge(
                      isLabelVisible: pendingCount > 0,
                      label: Text('$pendingCount'),
                      child: const Icon(Icons.cloud_sync_outlined),
                    ),
            ),
        ],
      ),
      body: scansAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Could not read scan history: $e')),
        data: (allScans) {
          var healthyCount = 0;
          var uncertainCount = 0;
          var diseasedCount = 0;
          for (final s in allScans) {
            if (s.abstained) {
              uncertainCount++;
            } else if (services.labels.byCode(s.predictedClass)?.isHealthy == true) {
              healthyCount++;
            } else {
              diseasedCount++;
            }
          }

          final q = _searchCtrl.text.trim().toLowerCase();
          final filtered = allScans.where((s) {
            final isHealthy = !s.abstained && (services.labels.byCode(s.predictedClass)?.isHealthy ?? false);
            final matchesFilter = switch (_filter) {
              _HistoryFilter.all => true,
              _HistoryFilter.uncertain => s.abstained,
              _HistoryFilter.healthy => isHealthy,
              _HistoryFilter.diseased => !s.abstained && !isHealthy,
            };
            if (!matchesFilter) return false;
            if (q.isEmpty) return true;
            final name = services.labels.displayNameOf(s.predictedClass).toLowerCase();
            return name.contains(q) || (s.predictedClass?.toLowerCase().contains(q) ?? false);
          }).toList();

          return Column(
            children: [
              // Summary Bento Bar
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                child: Row(
                  children: [
                    _MiniStat('${allScans.length}', 'Total', AppColors.navy, isDark),
                    const SizedBox(width: 8),
                    _MiniStat('$diseasedCount', 'Diseased', AppColors.riskHigh, isDark),
                    const SizedBox(width: 8),
                    _MiniStat('$healthyCount', 'Healthy', AppColors.riskLow, isDark),
                    const SizedBox(width: 8),
                    _MiniStat('$uncertainCount', 'Uncertain', AppColors.riskModerate, isDark),
                  ],
                ),
              ),

              // Search & Filter Chips
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'Search scanned diseases...',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _searchCtrl.text.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () => setState(() => _searchCtrl.clear()),
                          ),
                    filled: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(vertical: 0),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 38,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    ChoiceChip(
                      label: const Text('All'),
                      selected: _filter == _HistoryFilter.all,
                      onSelected: (_) => setState(() => _filter = _HistoryFilter.all),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('Diseased'),
                      selected: _filter == _HistoryFilter.diseased,
                      onSelected: (_) => setState(() => _filter = _HistoryFilter.diseased),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('Healthy'),
                      selected: _filter == _HistoryFilter.healthy,
                      onSelected: (_) => setState(() => _filter = _HistoryFilter.healthy),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('Uncertain'),
                      selected: _filter == _HistoryFilter.uncertain,
                      onSelected: (_) => setState(() => _filter = _HistoryFilter.uncertain),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),

              // Scan Cards List
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.history_toggle_off, size: 48, color: muted),
                            const SizedBox(height: 10),
                            Text(
                              allScans.isEmpty ? 'No leaf scans recorded yet.' : 'No scans match your filter.',
                              style: TextStyle(color: muted),
                            ),
                            if (allScans.isEmpty) ...[
                              const SizedBox(height: 12),
                              FilledButton.icon(
                                onPressed: () => context.push('/detect'),
                                icon: const Icon(Icons.camera_alt_outlined),
                                label: const Text('Scan Leaf'),
                              ),
                            ],
                          ],
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                        itemCount: filtered.length,
                        itemBuilder: (_, i) {
                          final s = filtered[i];
                          final aiOp = AiOpinion.tryDecode(s.aiOpinionJson);
                          final hasAi = aiOp?.isOk == true && !aiOp!.isUnsure;
                          final isHealthy = hasAi
                              ? (aiOp.isHealthy ?? false)
                              : (!s.abstained && (services.labels.byCode(s.predictedClass)?.isHealthy ?? false));
                          final badgeColor = hasAi
                              ? (isHealthy ? AppColors.riskLow : AppColors.riskHigh)
                              : (s.abstained
                                  ? AppColors.riskModerate
                                  : (isHealthy ? AppColors.riskLow : AppColors.riskHigh));
                          final title = hasAi
                              ? '${aiOp.crop ?? 'Plant Leaf'} — ${aiOp.condition ?? 'Analyzed'}'
                              : (s.abstained
                                  ? 'Uncertain — Retake photo'
                                  : services.labels.displayNameOf(s.predictedClass));
                          final f = File(s.imagePath);

                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: InkWell(
                              onTap: () => context.push('/result/${s.clientId}'),
                              borderRadius: BorderRadius.circular(20),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Row(
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(14),
                                      child: f.existsSync()
                                          ? Image.file(f, width: 64, height: 64, fit: BoxFit.cover)
                                          : Container(
                                              width: 64,
                                              height: 64,
                                              color: AppColors.greenSoft,
                                              child: const Icon(Icons.eco, color: AppColors.green),
                                            ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            title,
                                            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
                                          ),
                                          const SizedBox(height: 4),
                                          Wrap(
                                            spacing: 6,
                                            runSpacing: 4,
                                            children: [
                                              _Pill('${(s.confidence * 100).toStringAsFixed(0)}%', badgeColor),
                                              _Pill(
                                                s.syncedAt != null
                                                    ? 'Synced'
                                                    : (s.syncError != null ? 'Sync issue' : 'Local'),
                                                s.syncedAt != null ? AppColors.green : AppColors.neutral,
                                              ),
                                              if (s.qualityFlags.isNotEmpty)
                                                _Pill('${s.qualityFlags.length} tip(s)', AppColors.riskModerate),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            '${s.capturedAt.toLocal().toString().substring(0, 16)} • ${s.modelVersion}',
                                            style: TextStyle(fontSize: 11, color: muted),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      icon: Icon(Icons.delete_outline, color: muted, size: 20),
                                      onPressed: () => _deleteScan(s),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat(this.value, this.label, this.color, this.isDark);
  final String value;
  final String label;
  final Color color;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final c = isDark && color == AppColors.navy ? AppColors.cyan : color;
    return Expanded(
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          child: Column(
            children: [
              Text(value, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: c)),
              Text(label, style: const TextStyle(fontSize: 11)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.text, this.color);
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: color.withAlpha(26), borderRadius: BorderRadius.circular(10)),
      child: Text(text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color)),
    );
  }
}
