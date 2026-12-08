import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../app/providers.dart';
import '../app/session.dart';
import '../core/strings.dart';
import '../core/theme.dart';
import '../data/models.dart';

class WeatherScreen extends ConsumerWidget {
  const WeatherScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark ? const Color(0xFF94A3B8) : AppColors.neutral;

    if (!session.signedIn) {
      return Scaffold(
        appBar: AppBar(title: const Text('Weather & Disease Risk')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.cloud_outlined, size: 52, color: AppColors.cyan),
                    const SizedBox(height: 12),
                    const Text('Sign in for Live Field Risk',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    Text(
                      'Add farm plots to unlock weather-driven early warnings for late and early blight. Offline leaf scanning works anytime.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: muted, fontSize: 13.5),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(onPressed: () => context.go('/login'), child: const Text('Sign In')),
                    const SizedBox(height: 8),
                    OutlinedButton(onPressed: () => context.push('/detect'), child: const Text('Scan a Leaf Offline')),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    final farmsAsync = ref.watch(farmsProvider);
    final selectedId = ref.watch(selectedFarmIdProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Weather & Disease Risk'),
        actions: [
          IconButton(
            icon: const Icon(Icons.agriculture),
            tooltip: 'Manage farms',
            onPressed: () => context.push('/farms'),
          ),
        ],
      ),
      body: farmsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.cloud_off, size: 46, color: AppColors.riskHigh),
                const SizedBox(height: 10),
                Text('Could not load farms: $e', textAlign: TextAlign.center),
                const SizedBox(height: 12),
                OutlinedButton(onPressed: () => ref.invalidate(farmsProvider), child: const Text('Retry')),
              ],
            ),
          ),
        ),
        data: (cachedFarms) {
          final farms = cachedFarms.data;
          if (farms.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.add_location_alt_outlined, size: 52, color: AppColors.green),
                        const SizedBox(height: 12),
                        const Text('No Farm Plot Added', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 6),
                        Text(
                          'Add a farm location to view hourly forecasts and tomato disease risk.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: muted),
                        ),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: () => context.push('/farms'),
                          icon: const Icon(Icons.add),
                          label: const Text('Add Farm'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }

          final farm = farms.where((f) => f.id == selectedId).firstOrNull ?? farms.first;
          final weatherAsync = ref.watch(currentWeatherProvider(farm.id));
          final forecastAsync = ref.watch(forecastProvider(farm.id));
          final riskAsync = ref.watch(riskProvider(farm.id));

          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(currentWeatherProvider(farm.id));
              ref.invalidate(forecastProvider(farm.id));
              ref.invalidate(riskProvider(farm.id));
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              children: [
                // Horizontal farm selector pills
                SizedBox(
                  height: 42,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: farms.length + 1,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (_, i) {
                      if (i == farms.length) {
                        return ActionChip(
                          avatar: const Icon(Icons.tune, size: 16),
                          label: const Text('Manage'),
                          onPressed: () => context.push('/farms'),
                        );
                      }
                      final f = farms[i];
                      return ChoiceChip(
                        label: Text(f.name),
                        selected: f.id == farm.id,
                        onSelected: (_) => ref.read(selectedFarmIdProvider.notifier).select(f.id),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 14),

                // Split Gradient Weather Hero with 2x2 glass metrics
                weatherAsync.when(
                  loading: () => const Card(
                    child: Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
                  ),
                  error: (e, _) => _ErrorCard(
                    message: 'Weather unavailable: $e',
                    onRetry: () => ref.invalidate(currentWeatherProvider(farm.id)),
                  ),
                  data: (cached) => _WeatherHeroCard(farm: farm, cached: cached),
                ),
                const SizedBox(height: 16),

                // Disease Risk Breakdown
                const Text('Disease Risk Assessment', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                riskAsync.when(
                  loading: () => const Card(
                    child: Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator())),
                  ),
                  error: (e, _) => _ErrorCard(
                    message: 'Risk analysis unavailable: $e',
                    onRetry: () => ref.invalidate(riskProvider(farm.id)),
                  ),
                  data: (cached) => _RiskSection(cached: cached, muted: muted, isDark: isDark),
                ),
                const SizedBox(height: 16),

                // Horizontal 7-Day Forecast Strip
                const Text('Multi-Day Outlook', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                forecastAsync.when(
                  loading: () => const SizedBox(
                    height: 130,
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (e, _) => _ErrorCard(
                    message: 'Forecast unavailable: $e',
                    onRetry: () => ref.invalidate(forecastProvider(farm.id)),
                  ),
                  data: (cached) => _ForecastStrip(cached: cached, muted: muted),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _WeatherHeroCard extends StatelessWidget {
  const _WeatherHeroCard({required this.farm, required this.cached});
  final Farm farm;
  final Cached<CurrentWeather> cached;

  @override
  Widget build(BuildContext context) {
    final w = cached.data;
    final stale = w.isStale(DateTime.now());
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: AppGradients.heroNavy,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      farm.name,
                      style: const TextStyle(color: AppColors.white, fontSize: 18, fontWeight: FontWeight.w800),
                    ),
                    Text(
                      '${farm.coarseLocation ?? '${farm.latitude.toStringAsFixed(2)}, ${farm.longitude.toStringAsFixed(2)}'} • ${w.sourceLabel}',
                      style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 12),
                    ),
                  ],
                ),
              ),
              Text(
                '${w.temperatureC?.toStringAsFixed(1) ?? '--'}°C',
                style: const TextStyle(color: AppColors.neonLime, fontSize: 32, fontWeight: FontWeight.w800),
              ),
            ],
          ),
          if (w.isDemo || cached.fromCache || stale) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (w.isDemo) const _TagPill('Demo Weather', AppColors.riskModerate),
                if (cached.fromCache) const _TagPill('Offline Cache', AppColors.cyan),
                if (stale) const _TagPill('Stale Reading', AppColors.riskModerate),
              ],
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _GlassMetric(
                  icon: Icons.water_drop_outlined,
                  label: 'Humidity',
                  value: '${w.humidity?.toStringAsFixed(0) ?? '--'}%',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _GlassMetric(
                  icon: Icons.grain,
                  label: 'Precipitation',
                  value: '${w.precipitationMm?.toStringAsFixed(1) ?? '--'} mm',
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _GlassMetric(
                  icon: Icons.air,
                  label: 'Wind',
                  value: '${w.windKmh?.toStringAsFixed(1) ?? '--'} km/h',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _GlassMetric(
                  icon: Icons.schedule,
                  label: 'Observed',
                  value: _hhmm(w.observedAt.toLocal()),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _hhmm(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}

class _GlassMetric extends StatelessWidget {
  const _GlassMetric({required this.icon, required this.label, required this.value});
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(16),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withAlpha(22)),
      ),
      child: Row(
        children: [
          Icon(icon, color: AppColors.cyan, size: 18),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: const TextStyle(color: AppColors.white, fontWeight: FontWeight.w700, fontSize: 13.5)),
              Text(label, style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 11)),
            ],
          ),
        ],
      ),
    );
  }
}

class _TagPill extends StatelessWidget {
  const _TagPill(this.text, this.color);
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: color.withAlpha(45),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color),
      ),
      child: Text(text, style: const TextStyle(color: AppColors.white, fontSize: 11, fontWeight: FontWeight.w600)),
    );
  }
}

class _RiskSection extends StatelessWidget {
  const _RiskSection({required this.cached, required this.muted, required this.isDark});
  final Cached<RiskResult> cached;
  final Color muted;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final r = cached.data;
    final overallColor = _levelColor(r.riskLevel);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                      decoration: BoxDecoration(
                        color: overallColor.withAlpha(28),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '${S.riskLevel(r.riskLevel)} (${r.horizonDays}d)',
                        style: TextStyle(color: overallColor, fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                    ),
                    const Spacer(),
                    if (cached.fromCache)
                      Text('Cached', style: TextStyle(color: muted, fontSize: 12)),
                  ],
                ),
                const SizedBox(height: 10),
                Text(r.disclaimer, style: TextStyle(fontSize: 12.5, color: muted, height: 1.35)),
                const SizedBox(height: 6),
                Text('Method: ${r.method} • ${r.modelVersion}', style: TextStyle(fontSize: 11, color: muted)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        for (final d in r.diseases)
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: Padding(
              padding: const EdgeInsets.all(15),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          S.diseaseNames[d.diseaseCode] ?? d.diseaseCode,
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(
                          color: _levelColor(d.riskLevel).withAlpha(28),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          S.riskLevel(d.riskLevel),
                          style: TextStyle(
                            color: _levelColor(d.riskLevel),
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Favourable days: ${d.favourableDays} • Longest streak: ${d.longestRun} window(s)',
                    style: TextStyle(fontSize: 12.5, color: muted),
                  ),
                  if (d.hoursPerWindow.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        for (final h in d.hoursPerWindow)
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 2),
                              child: Column(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: LinearProgressIndicator(
                                      value: (h / 24).clamp(0.0, 1.0),
                                      minHeight: 7,
                                      backgroundColor: isDark ? Colors.white12 : AppColors.greenSoft,
                                      color: h >= 12 ? AppColors.riskHigh : AppColors.green,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text('${h}h', style: TextStyle(fontSize: 10.5, color: muted)),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }

  static Color _levelColor(String level) => switch (level) {
        'low' => AppColors.riskLow,
        'moderate' => AppColors.riskModerate,
        'high' => AppColors.riskHigh,
        _ => AppColors.neutral,
      };
}

class _ForecastStrip extends StatelessWidget {
  const _ForecastStrip({required this.cached, required this.muted});
  final Cached<Forecast> cached;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    final days = cached.data.days;
    if (days.isEmpty) {
      return const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('No forecast days returned.')));
    }
    return SizedBox(
      height: 146,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: days.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (_, i) {
          final day = days[i];
          return SizedBox(
            width: 124,
            child: Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${day.date.month}/${day.date.day}',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                    ),
                    const Spacer(),
                    Text(
                      '${day.tMin?.toStringAsFixed(0) ?? '-'}° / ${day.tMax?.toStringAsFixed(0) ?? '-'}°',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    Text('Rain: ${day.precipitationMm?.toStringAsFixed(1) ?? '0'} mm',
                        style: TextStyle(fontSize: 11.5, color: muted)),
                    Text('RH: ${day.meanRh?.toStringAsFixed(0) ?? '-'}%',
                        style: TextStyle(fontSize: 11.5, color: muted)),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const Icon(Icons.error_outline, color: AppColors.riskHigh),
            const SizedBox(width: 10),
            Expanded(child: Text(message, style: const TextStyle(fontSize: 13))),
            TextButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}
