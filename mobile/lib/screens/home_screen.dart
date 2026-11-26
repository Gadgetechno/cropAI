import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../app/providers.dart';
import '../app/services.dart';
import '../app/session.dart';
import '../core/guidance.dart';
import '../core/strings.dart';
import '../core/theme.dart';
import '../data/local_db.dart';
import '../domain/decision_engine.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final services = ref.watch(servicesProvider);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Icon(Icons.eco, size: 28),
            const SizedBox(width: 8),
            Text(S.appName, style: const TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
        actions: [
          if (session.signedIn) ...[
            _AlertBadge(ref: ref),
            IconButton(icon: const Icon(Icons.settings), onPressed: () => context.push('/settings')),
          ],
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(farmsProvider);
          ref.invalidate(alertsProvider);
          ref.invalidate(scansProvider);
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Model status banner
            if (!services.classifier.available)
              _Banner(
                icon: Icons.warning_amber,
                color: AppColors.riskModerate,
                text: services.classifier.unavailableReason ?? 'ML model not available',
              ),
            if (session.expired)
              _Banner(
                icon: Icons.lock_outline,
                color: AppColors.riskHigh,
                text: 'Your session expired. Sign in again to sync and check weather.',
              ),

            // Advisory card
            _AdvisoryCard(ref: ref),

            const SizedBox(height: 16),

            // Scan button
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: services.classifier.available ? () => context.push('/detect') : null,
                icon: const Icon(Icons.camera_alt),
                label: const Text('Scan a Leaf'),
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
              ),
            ),

            const SizedBox(height: 20),

            // Weather summary
            if (session.signedIn) _WeatherSummary(ref: ref),

            const SizedBox(height: 16),

            // Recent scans
            _RecentScans(ref: ref),

            const SizedBox(height: 16),
            Text(S.disclaimer,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.neutral),
                textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

class _AlertBadge extends StatelessWidget {
  const _AlertBadge({required this.ref});
  final WidgetRef ref;

  @override
  Widget build(BuildContext context) {
    final alerts = ref.watch(alertsProvider).valueOrNull?.data ?? [];
    final unread = alerts.where((a) => !a.isRead).length;
    return IconButton(
      icon: Badge(
        isLabelVisible: unread > 0,
        label: Text('$unread'),
        child: const Icon(Icons.notifications_outlined),
      ),
      onPressed: () => context.push('/alerts'),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.icon, required this.color, required this.text});
  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: color.withAlpha(20),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: TextStyle(color: color, fontSize: 13))),
          ],
        ),
      ),
    );
  }
}

class _AdvisoryCard extends StatelessWidget {
  const _AdvisoryCard({required this.ref});
  final WidgetRef ref;

  @override
  Widget build(BuildContext context) {
    final services = ref.watch(servicesProvider);
    final riskState = ref.watch(currentRiskStateProvider);
    final scans = ref.watch(scansProvider).valueOrNull ?? [];

    final recentScan = scans.isEmpty ? null : scans.first;
    final isRecent = recentScan != null &&
        DateTime.now().difference(recentScan.capturedAt) < const Duration(days: 7);

    final diagState = DecisionEngine.diagnosisState(
      hasScan: isRecent,
      abstained: recentScan?.abstained ?? false,
      predictedClass: isRecent ? recentScan.predictedClass : null,
      labels: services.labels,
    );

    final rule = services.decisions.decide(diagState, riskState);
    final advisoryText = S.advisory[rule.advisoryKey] ?? '';

    final riskColor = switch (riskState) {
      'low' => AppColors.riskLow,
      'moderate' => AppColors.riskModerate,
      'high' => AppColors.riskHigh,
      _ => AppColors.neutral,
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.eco, color: AppColors.green, size: 20),
                const SizedBox(width: 8),
                Text('Advisory',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: riskColor.withAlpha(25),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(S.riskLevel(riskState),
                      style: TextStyle(color: riskColor, fontSize: 12, fontWeight: FontWeight.w600)),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(advisoryText, style: Theme.of(context).textTheme.bodyMedium),
            if (rule.showsDiagnosis && isRecent) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(recentScan.abstained ? Icons.help_outline : Icons.local_florist,
                      size: 16, color: AppColors.green),
                  const SizedBox(width: 6),
                  Text(
                    recentScan.abstained
                        ? 'Uncertain'
                        : services.labels.displayNameOf(recentScan.predictedClass),
                    style: const TextStyle(fontWeight: FontWeight.w500),
                  ),
                  const SizedBox(width: 8),
                  Text('${(recentScan.confidence * 100).toStringAsFixed(0)}%',
                      style: TextStyle(color: AppColors.neutral, fontSize: 13)),
                ],
              ),
            ],
            if (rule.actions.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final a in rule.actions.take(3))
                    ActionChip(
                      label: Text(S.actions[a] ?? a, style: const TextStyle(fontSize: 12)),
                      avatar: const Icon(Icons.arrow_forward, size: 14),
                      onPressed: a == 'scan_a_leaf' ? () => context.push('/detect') : null,
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _WeatherSummary extends StatelessWidget {
  const _WeatherSummary({required this.ref});
  final WidgetRef ref;

  @override
  Widget build(BuildContext context) {
    final farm = ref.watch(currentFarmProvider).valueOrNull;
    if (farm == null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              const Icon(Icons.add_location_alt, size: 32, color: AppColors.neutral),
              const SizedBox(height: 8),
              const Text('Add a farm to see weather data', textAlign: TextAlign.center),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () => context.push('/settings'),
                child: const Text('Go to Settings'),
              ),
            ],
          ),
        ),
      );
    }
    final weather = ref.watch(currentWeatherProvider(farm.id)).valueOrNull;
    final w = weather?.data;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.cloud, size: 20, color: AppColors.green),
                const SizedBox(width: 8),
                Text('Weather — ${farm.name}',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
              ],
            ),
            const SizedBox(height: 12),
            if (w != null) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _WeatherChip(Icons.thermostat, '${w.temperatureC?.toStringAsFixed(1) ?? '-'}°C', 'Temp'),
                  _WeatherChip(Icons.water_drop, '${w.humidity?.toStringAsFixed(0) ?? '-'}%', 'Humidity'),
                  _WeatherChip(Icons.grain, '${w.precipitationMm?.toStringAsFixed(1) ?? '-'} mm', 'Rain'),
                  _WeatherChip(Icons.air, '${w.windKmh?.toStringAsFixed(0) ?? '-'} km/h', 'Wind'),
                ],
              ),
              if (weather!.fromCache) ...[
                const SizedBox(height: 8),
                Text('⚠ Cached data — connect to refresh',
                    style: TextStyle(fontSize: 12, color: AppColors.riskModerate)),
              ],
              if (w.isDemo) ...[
                const SizedBox(height: 8),
                Text('Demo data — not real weather',
                    style: TextStyle(fontSize: 12, color: AppColors.riskModerate)),
              ],
            ] else
              const Center(child: CircularProgressIndicator()),
          ],
        ),
      ),
    );
  }
}

class _WeatherChip extends StatelessWidget {
  const _WeatherChip(this.icon, this.value, this.label);
  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, size: 22, color: AppColors.green),
        const SizedBox(height: 4),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
        Text(label, style: TextStyle(fontSize: 11, color: AppColors.neutral)),
      ],
    );
  }
}

class _RecentScans extends StatelessWidget {
  const _RecentScans({required this.ref});
  final WidgetRef ref;

  @override
  Widget build(BuildContext context) {
    final scans = ref.watch(scansProvider).valueOrNull ?? [];
    final recent = scans.take(3).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('Recent Scans',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
            const Spacer(),
            if (scans.isNotEmpty)
              TextButton(onPressed: () => context.go('/history'), child: const Text('View All')),
          ],
        ),
        if (recent.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Column(
                  children: [
                    Icon(Icons.camera_alt_outlined, size: 40, color: AppColors.neutral),
                    const SizedBox(height: 8),
                    Text('No scans yet', style: TextStyle(color: AppColors.neutral)),
                  ],
                ),
              ),
            ),
          )
        else
          ...recent.map((s) => _ScanTile(scan: s)),
      ],
    );
  }
}

class _ScanTile extends StatelessWidget {
  const _ScanTile({required this.scan});
  final ScanRecord scan;

  @override
  Widget build(BuildContext context) {
    final services = ProviderScope.containerOf(context).read(servicesProvider);
    final label = scan.abstained ? 'Uncertain' : services.labels.displayNameOf(scan.predictedClass);
    final g = guidance[scan.predictedClass];

    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: scan.abstained ? AppColors.neutral.withAlpha(30) : AppColors.greenSoft,
          child: Icon(
            scan.abstained ? Icons.help_outline : Icons.local_florist,
            color: scan.abstained ? AppColors.neutral : AppColors.green,
          ),
        ),
        title: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          g?.summary ?? '${(scan.confidence * 100).toStringAsFixed(0)}% confidence',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: Text(_timeAgo(scan.capturedAt), style: TextStyle(fontSize: 12, color: AppColors.neutral)),
        onTap: () => context.push('/result/${scan.clientId}'),
      ),
    );
  }

  String _timeAgo(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 60) return '${d.inMinutes}m ago';
    if (d.inHours < 24) return '${d.inHours}h ago';
    return '${d.inDays}d ago';
  }
}
