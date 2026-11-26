import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../app/providers.dart';
import '../app/services.dart';
import '../app/session.dart';
import '../core/strings.dart';
import '../core/theme.dart';
import '../data/local_db.dart';
import '../domain/decision_engine.dart';
import '../ml/abstention.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final services = ref.watch(servicesProvider);
    final profile = ref.watch(profileProvider).valueOrNull?.data;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: AppColors.greenSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.eco, size: 22, color: AppColors.green),
            ),
            const SizedBox(width: 10),
            const Text(S.appName, style: TextStyle(fontWeight: FontWeight.w800)),
          ],
        ),
        actions: [
          if (session.signedIn) _AlertBadge(ref: ref),
          IconButton(icon: const Icon(Icons.settings_outlined), onPressed: () => context.push('/settings')),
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
            // Premium Midnight Navy Hero Card
            _HeroDashboardCard(
              displayName: profile?.displayName,
              modelAvailable: services.classifier.available,
              onCameraTap: () => context.push('/detect'),
              onAssistantTap: () => context.go('/assistant'),
            ),

            if (!services.classifier.available) ...[
              const SizedBox(height: 12),
              _Banner(
                icon: Icons.warning_amber,
                color: AppColors.riskModerate,
                text: services.classifier.unavailableReason ?? 'ML model not available',
              ),
            ],
            if (session.expired) ...[
              const SizedBox(height: 12),
              _Banner(
                icon: Icons.lock_outline,
                color: AppColors.riskHigh,
                text: 'Your session expired. Sign in again to sync and check weather.',
              ),
            ],

            const SizedBox(height: 14),
            _AdvisoryCard(ref: ref),

            if (session.signedIn) ...[
              const SizedBox(height: 10),
              _WeatherSummary(ref: ref),
            ],

            const SizedBox(height: 14),
            _RecentScans(ref: ref),

            const SizedBox(height: 16),
            Text(
              S.disclaimer,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.neutral),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}

class _HeroDashboardCard extends StatelessWidget {
  const _HeroDashboardCard({
    required this.displayName,
    required this.modelAvailable,
    required this.onCameraTap,
    required this.onAssistantTap,
  });

  final String? displayName;
  final bool modelAvailable;
  final VoidCallback onCameraTap;
  final VoidCallback onAssistantTap;

  @override
  Widget build(BuildContext context) {
    final greeting = displayName != null && displayName!.isNotEmpty ? 'Welcome back, $displayName' : 'Welcome to CropCare AI';
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: AppGradients.heroNavy,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(color: AppColors.navy.withAlpha(45), blurRadius: 20, offset: const Offset(0, 8)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.neonLime.withAlpha(30),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.neonLime.withAlpha(120)),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.offline_bolt, size: 13, color: AppColors.neonLime),
                    SizedBox(width: 4),
                    Text('Offline AI Ready', style: TextStyle(color: AppColors.neonLime, fontSize: 11, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            greeting,
            style: const TextStyle(color: AppColors.white, fontSize: 21, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          const Text(
            'Scan a leaf for instant disease detection or ask the evidence-grounded AI agronomist.',
            style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 13.5, height: 1.35),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: modelAvailable ? onCameraTap : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.green,
                    foregroundColor: AppColors.white,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  icon: const Icon(Icons.camera_alt_outlined, size: 20),
                  label: const Text('Scan Leaf'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onAssistantTap,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.cyan,
                    side: BorderSide(color: AppColors.cyan.withAlpha(140)),
                    minimumSize: const Size.fromHeight(48),
                  ),
                  icon: const Icon(Icons.auto_awesome, size: 18),
                  label: const Text('Ask AI'),
                ),
              ),
            ],
          ),
        ],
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
      color: color.withAlpha(18),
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
    final isRecent = recentScan != null && DateTime.now().difference(recentScan.capturedAt) < const Duration(days: 7);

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
                const Icon(Icons.insights, color: AppColors.green, size: 20),
                const SizedBox(width: 8),
                Text('Agricultural Insight', style: Theme.of(context).textTheme.titleMedium),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: riskColor.withAlpha(25), borderRadius: BorderRadius.circular(12)),
                  child: Text(S.riskLevel(riskState), style: TextStyle(color: riskColor, fontSize: 12, fontWeight: FontWeight.w600)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(advisoryText, style: Theme.of(context).textTheme.bodyMedium),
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
          child: Row(
            children: [
              const Icon(Icons.add_location_alt, size: 28, color: AppColors.green),
              const SizedBox(width: 12),
              const Expanded(child: Text('Add a farm in Settings to enable weather-based disease alerts.')),
              TextButton(onPressed: () => context.push('/settings'), child: const Text('Add')),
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
                const Icon(Icons.cloud_outlined, size: 20, color: AppColors.green),
                const SizedBox(width: 8),
                Text('Weather — ${farm.name}', style: Theme.of(context).textTheme.titleMedium),
                const Spacer(),
                TextButton(onPressed: () => context.go('/weather'), child: const Text('Details')),
              ],
            ),
            if (w != null)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _WeatherChip(Icons.thermostat, '${w.temperatureC?.toStringAsFixed(1) ?? '-'}°C', 'Temp'),
                  _WeatherChip(Icons.water_drop, '${w.humidity?.toStringAsFixed(0) ?? '-'}%', 'Humidity'),
                  _WeatherChip(Icons.grain, '${w.precipitationMm?.toStringAsFixed(1) ?? '-'} mm', 'Rain'),
                  _WeatherChip(Icons.air, '${w.windKmh?.toStringAsFixed(0) ?? '-'} km/h', 'Wind'),
                ],
              )
            else
              const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator())),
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
        Text(value, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
        Text(label, style: const TextStyle(fontSize: 11, color: AppColors.neutral)),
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
            Text('Recent Diagnoses', style: Theme.of(context).textTheme.titleMedium),
            const Spacer(),
            if (scans.isNotEmpty) TextButton(onPressed: () => context.go('/history'), child: const Text('View All')),
          ],
        ),
        if (recent.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: Column(
                  children: [
                    Icon(Icons.camera_alt_outlined, size: 36, color: AppColors.neutral),
                    SizedBox(height: 8),
                    Text('No scans yet — tap Scan Leaf above to start.', style: TextStyle(color: AppColors.neutral)),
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
    final tier = confidenceTierOf(
      confidence: scan.confidence,
      abstained: scan.abstained,
      probabilities: scan.probabilities,
    );
    final label = tier == ConfidenceTier.low ? 'Unable to identify reliably' : services.labels.displayNameOf(scan.predictedClass);
    final color = switch (tier) {
      ConfidenceTier.high => AppColors.green,
      ConfidenceTier.medium => AppColors.riskModerate,
      ConfidenceTier.low => AppColors.neutral,
    };

    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withAlpha(25),
          child: Icon(tier == ConfidenceTier.low ? Icons.help_outline : Icons.local_florist, color: color),
        ),
        title: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text('${(scan.confidence * 100).toStringAsFixed(0)}% confidence'),
        trailing: const Icon(Icons.chevron_right, color: AppColors.neutral),
        onTap: () => context.push('/result/${scan.clientId}'),
      ),
    );
  }
}
