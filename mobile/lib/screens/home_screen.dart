import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../app/providers.dart';
import '../app/services.dart';
import '../app/session.dart';
import '../core/config.dart';
import '../core/strings.dart';
import '../core/theme.dart';
import '../data/local_db.dart';
import '../domain/decision_engine.dart';
import '../ml/abstention.dart';
import '../ml/ai_vision.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final services = ref.watch(servicesProvider);
    final session = ref.watch(sessionProvider);
    final scans = ref.watch(scansProvider).valueOrNull ?? const <ScanRecord>[];
    final pendingCount = ref.watch(pendingSyncCountProvider).valueOrNull ?? 0;
    final farm = ref.watch(currentFarmProvider).valueOrNull;
    final riskState = ref.watch(currentRiskStateProvider);
    final unreadAlerts =
        ref.watch(alertsProvider).valueOrNull?.data.where((a) => !a.isRead).length ?? 0;

    final weatherAsync = farm == null ? null : ref.watch(currentWeatherProvider(farm.id));
    final latestScan = scans.firstOrNull;
    final hasRecent = latestScan != null &&
        DateTime.now().toUtc().difference(latestScan.capturedAt) <= AppConfig.recentScanWindow;
    final aiOp = AiOpinion.tryDecode(latestScan?.aiOpinionJson);
    final notConfirmed = hasRecent &&
        !evaluateConfirmation(
          scan: latestScan,
          mlTier: confidenceTierOf(
            confidence: latestScan.confidence,
            abstained: latestScan.abstained,
            probabilities: latestScan.probabilities,
          ),
          ai: aiOp,
        ).confirmed;
    final diagState = DecisionEngine.diagnosisState(
      hasScan: hasRecent,
      abstained: (latestScan?.abstained ?? false) || notConfirmed,
      predictedClass: latestScan?.predictedClass,
      labels: services.labels,
    );
    final rule = services.decisions.decide(diagState, riskState);

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark ? const Color(0xFF94A3B8) : AppColors.neutral;

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          // Curved Midnight Navy Agritech Hero Header
          SliverToBoxAdapter(
            child: Container(
              padding: const EdgeInsets.fromLTRB(20, 46, 20, 22),
              decoration: const BoxDecoration(
                gradient: AppGradients.heroNavy,
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
              ),
              child: SafeArea(
                bottom: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.green.withAlpha(45),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppColors.neonLime.withAlpha(80)),
                          ),
                          child: const Icon(Icons.eco, color: AppColors.neonLime, size: 24),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                S.appName,
                                style: TextStyle(
                                  color: AppColors.white,
                                  fontSize: 21,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.3,
                                ),
                              ),
                              Text(
                                'Offline Tomato Diagnostics & Field Risk',
                                style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        Stack(
                          children: [
                            IconButton(
                              onPressed: () => context.push(session.signedIn ? '/alerts' : '/login'),
                              icon: const Icon(Icons.notifications_outlined, color: AppColors.white),
                              tooltip: 'Alerts',
                            ),
                            if (unreadAlerts > 0)
                              Positioned(
                                right: 8,
                                top: 8,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: AppColors.riskHigh,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    '$unreadAlerts',
                                    style: const TextStyle(
                                      color: AppColors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Active farm selector pill
                    InkWell(
                      onTap: () => context.push(session.signedIn ? '/farms' : '/login'),
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: Colors.white.withAlpha(18),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.white.withAlpha(28)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.location_on_outlined, color: AppColors.cyan, size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                farm != null
                                    ? '${farm.name}${farm.coarseLocation != null ? ' • ${farm.coarseLocation}' : ''}'
                                    : (session.signedIn ? 'Select or add a farm plot' : 'Guest Mode • Offline Scanning Ready'),
                                style: const TextStyle(
                                  color: AppColors.white,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const Icon(Icons.chevron_right, color: Color(0xFF94A3B8), size: 18),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // 3 KPI glass pills
                    Row(
                      children: [
                        Expanded(
                          child: _HeroStat(
                            label: 'Scans',
                            value: '${scans.length}',
                            icon: Icons.document_scanner_outlined,
                            accent: AppColors.neonLime,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _HeroStat(
                            label: 'Weather Risk',
                            value: S.riskLevel(riskState).replaceAll(' risk', ''),
                            icon: Icons.shield_outlined,
                            accent: _riskColor(riskState),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _HeroStat(
                            label: 'Pending Sync',
                            value: session.signedIn ? '$pendingCount' : 'Local',
                            icon: Icons.cloud_done_outlined,
                            accent: AppColors.cyan,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),

          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                if (session.expired)
                  _SessionExpiredBanner(onSignIn: () => context.go('/login')),

                // 2x2 Quick Action Bento Grid
                const Text('Quick Actions', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _BentoTile(
                        title: 'Scan Leaf',
                        subtitle: 'On-device AI guide',
                        icon: Icons.center_focus_strong,
                        gradient: AppGradients.greenAccent,
                        featured: true,
                        onTap: () => context.push('/detect'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _BentoTile(
                        title: 'Weather & Risk',
                        subtitle: farm != null ? S.riskLevel(riskState) : 'Forecast & alerts',
                        icon: Icons.wb_sunny_outlined,
                        accentColor: const Color(0xFF0284C7),
                        onTap: () => context.go('/weather'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _BentoTile(
                        title: 'AI Agronomist',
                        subtitle: 'Grounded guidance',
                        icon: Icons.psychology_alt_outlined,
                        accentColor: AppColors.green,
                        onTap: () => context.go('/assistant'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _BentoTile(
                        title: session.signedIn ? 'My Farms' : 'Scan History',
                        subtitle: session.signedIn ? 'Plots & locations' : '${scans.length} saved scans',
                        icon: session.signedIn ? Icons.agriculture : Icons.history,
                        accentColor: AppColors.riskModerate,
                        onTap: () => session.signedIn ? context.push('/farms') : context.go('/history'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                // Combined Decision Advisory Card
                Card(
                  margin: EdgeInsets.zero,
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      border: Border(left: BorderSide(color: _riskColor(riskState), width: 4)),
                    ),
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: _riskColor(riskState).withAlpha(28),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                'Field Advisory',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: _riskColor(riskState),
                                ),
                              ),
                            ),
                            const Spacer(),
                            if (hasRecent)
                              Text(
                                (aiOp?.isOk == true && !aiOp!.isUnsure)
                                    ? '${aiOp.crop ?? 'Leaf'} — ${aiOp.condition ?? ''}'
                                    : (latestScan.abstained
                                        ? 'Scan: Uncertain'
                                        : services.labels.displayNameOf(latestScan.predictedClass)),
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: muted),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          S.advisory[rule.advisoryKey] ?? '',
                          style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, height: 1.4),
                        ),
                        if (rule.actions.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final key in rule.actions)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: isDark ? Colors.white.withAlpha(15) : AppColors.greenSoft,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    S.actions[key] ?? key,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: isDark ? AppColors.neonLime : AppColors.forest,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 10),
                        Text(S.disclaimer, style: TextStyle(fontSize: 11.5, color: muted)),
                      ],
                    ),
                  ),
                ),

                // Weather Snapshot Card
                if (farm != null && weatherAsync != null) ...[
                  const SizedBox(height: 16),
                  weatherAsync.when(
                    loading: () => const Card(
                      margin: EdgeInsets.zero,
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Row(
                          children: [
                            SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                            SizedBox(width: 12),
                            Text('Loading farm weather snapshot...'),
                          ],
                        ),
                      ),
                    ),
                    error: (_, __) => const SizedBox.shrink(),
                    data: (cached) {
                      final w = cached.data;
                      return Card(
                        margin: EdgeInsets.zero,
                        child: InkWell(
                          onTap: () => context.go('/weather'),
                          borderRadius: BorderRadius.circular(20),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: AppColors.cyan.withAlpha(30),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: const Icon(Icons.thermostat, color: Color(0xFF0284C7)),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${w.temperatureC?.toStringAsFixed(1) ?? '--'}°C  •  ${w.humidity?.toStringAsFixed(0) ?? '--'}% RH',
                                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${w.sourceLabel}${cached.fromCache ? ' (Cached offline)' : ''}',
                                        style: TextStyle(fontSize: 12, color: muted),
                                      ),
                                    ],
                                  ),
                                ),
                                const Icon(Icons.chevron_right),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ],

                // Recent Scans Timeline
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Recent Scans', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    if (scans.isNotEmpty)
                      TextButton(
                        onPressed: () => context.go('/history'),
                        child: const Text('See all'),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                if (scans.isEmpty)
                  Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(22),
                      child: Column(
                        children: [
                          Icon(Icons.eco_outlined, size: 42, color: muted),
                          const SizedBox(height: 10),
                          const Text('No leaf scans yet', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 4),
                          Text(
                            'Scan a single tomato leaf in good daylight for instant offline analysis.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 13, color: muted),
                          ),
                          const SizedBox(height: 14),
                          FilledButton.icon(
                            onPressed: () => context.push('/detect'),
                            icon: const Icon(Icons.camera_alt_outlined),
                            label: const Text('Start First Scan'),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  for (final scan in scans.take(3)) _RecentScanCard(scan: scan, services: services),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  static Color _riskColor(String level) => switch (level) {
        'low' => AppColors.riskLow,
        'moderate' => AppColors.riskModerate,
        'high' => AppColors.riskHigh,
        _ => AppColors.cyan,
      };
}

class _HeroStat extends StatelessWidget {
  const _HeroStat({
    required this.label,
    required this.value,
    required this.icon,
    required this.accent,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(15),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withAlpha(22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: accent),
          const SizedBox(height: 6),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: AppColors.white, fontSize: 14.5, fontWeight: FontWeight.w800),
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _BentoTile extends StatelessWidget {
  const _BentoTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
    this.gradient,
    this.accentColor,
    this.featured = false,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;
  final Gradient? gradient;
  final Color? accentColor;
  final bool featured;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark ? const Color(0xFF94A3B8) : AppColors.neutral;

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: featured && gradient != null ? BoxDecoration(gradient: gradient) : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: featured
                      ? Colors.white.withAlpha(40)
                      : (accentColor ?? AppColors.green).withAlpha(28),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  icon,
                  size: 22,
                  color: featured ? AppColors.white : (accentColor ?? AppColors.green),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                title,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: featured ? AppColors.white : null,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: featured ? const Color(0xFFE2E8F0) : muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecentScanCard extends StatelessWidget {
  const _RecentScanCard({required this.scan, required this.services});
  final ScanRecord scan;
  final AppServices services;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark ? const Color(0xFF94A3B8) : AppColors.neutral;
    final isHealthy = !scan.abstained && (services.labels.byCode(scan.predictedClass)?.isHealthy ?? false);
    final statusColor = scan.abstained
        ? AppColors.riskModerate
        : (isHealthy ? AppColors.riskLow : AppColors.riskHigh);
    final title = scan.abstained
        ? 'Uncertain — Retake photo'
        : services.labels.displayNameOf(scan.predictedClass);
    final imgFile = File(scan.imagePath);

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: () => context.push('/result/${scan.clientId}'),
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: imgFile.existsSync()
                    ? Image.file(imgFile, width: 58, height: 58, fit: BoxFit.cover)
                    : Container(
                        width: 58,
                        height: 58,
                        color: AppColors.greenSoft,
                        child: const Icon(Icons.eco, color: AppColors.green),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: statusColor.withAlpha(26),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '${(scan.confidence * 100).toStringAsFixed(0)}%',
                            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: statusColor),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(_shortTime(scan.capturedAt.toLocal()), style: TextStyle(fontSize: 12, color: muted)),
                      ],
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }

  static String _shortTime(DateTime t) =>
      '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')} '
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}

class _SessionExpiredBanner extends StatelessWidget {
  const _SessionExpiredBanner({required this.onSignIn});
  final VoidCallback onSignIn;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.riskModerate.withAlpha(26),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.riskModerate),
      ),
      child: Row(
        children: [
          const Icon(Icons.lock_clock, color: AppColors.riskModerate),
          const SizedBox(width: 10),
          const Expanded(
            child: Text('Your session expired. Sign in again to sync scans and receive farm alerts.',
                style: TextStyle(fontSize: 13)),
          ),
          TextButton(onPressed: onSignIn, child: const Text('Sign In')),
        ],
      ),
    );
  }
}
